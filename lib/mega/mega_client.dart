import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'mega_crypto.dart';
import 'mega_models.dart';
import 'session_store.dart';

class MegaClient {
  MegaClient({
    SessionStore? sessionStore,
    HttpClient? httpClient,
    this.userAgent = 'Hotline/0.1',
  })  : _sessionStore = sessionStore ?? SecureSessionStore(),
        _http = httpClient ?? HttpClient();

  static const _apiRoot = 'https://g.api.mega.co.nz/cs';
  static const issuesPath = '/Hotline/issues/2027';

  final SessionStore _sessionStore;
  final HttpClient _http;
  final String userAgent;

  int _sequence = DateTime.now().millisecondsSinceEpoch & 0xffffffff;
  String? _sid;
  Uint8List? _masterKey;
  List<MegaNode> _nodes = const [];

  bool get isLoggedIn => _sid != null && _masterKey != null;

  Future<bool> resumeSession() async {
    final saved = await _sessionStore.read();
    if (saved == null) {
      return false;
    }
    _sid = saved.sid;
    _masterKey = megaBase64Decode(saved.masterKey);
    try {
      await refreshNodes();
      return true;
    } on MegaException catch (error) {
      if (error.code == -15) {
        await _sessionStore.clear();
        _sid = null;
        _masterKey = null;
        return false;
      }
      rethrow;
    }
  }

  Future<void> login({
    required String email,
    required String password,
    String? twoFactorCode,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    if (normalizedEmail.isEmpty || password.isEmpty) {
      throw MegaException('Enter your MEGA email and password.');
    }

    final prelogin = await _api({'a': 'us0', 'user': normalizedEmail});
    if (prelogin is! Map) {
      throw MegaException('Unexpected MEGA login response.');
    }

    late final Uint8List passwordAes;
    late final String userHash;
    final version = prelogin['v'];
    if (version == 2) {
      final salt = megaBase64Decode(prelogin['s'] as String);
      final derived = prepareKeyV2(Uint8List.fromList(utf8.encode(password)), salt);
      passwordAes = Uint8List.fromList(derived.sublist(0, 16));
      userHash = megaBase64Encode(derived.sublist(16));
    } else if (version == 1) {
      passwordAes = prepareKeyV1(Uint8List.fromList(utf8.encode(password)));
      userHash = megaBase64Encode(
        stringHash(Uint8List.fromList(utf8.encode(normalizedEmail)), passwordAes),
      );
    } else {
      throw MegaException('This MEGA account version is not supported.');
    }

    final request = <String, dynamic>{
      'a': 'us',
      'user': normalizedEmail,
      'uh': userHash,
    };
    if (twoFactorCode != null && twoFactorCode.trim().isNotEmpty) {
      request['mfa'] = twoFactorCode.trim();
    }

    final loginResponse = await _api(request);
    if (loginResponse is! Map) {
      throw MegaException('Unexpected MEGA login response.');
    }

    final masterKey = aesEcbDecrypt(
      passwordAes,
      megaBase64Decode(loginResponse['k'] as String),
    );
    _masterKey = masterKey;

    if (loginResponse['tsid'] is String) {
      _sid = loginResponse['tsid'] as String;
    } else if (loginResponse['csid'] is String && loginResponse['privk'] is String) {
      final encryptedPrivk = megaBase64Decode(loginResponse['privk'] as String);
      final paddedLength =
          encryptedPrivk.length + ((16 - encryptedPrivk.length % 16) % 16);
      final padded = Uint8List(paddedLength);
      padded.setRange(0, encryptedPrivk.length, encryptedPrivk);
      final privk = aesEcbDecrypt(masterKey, padded);
      final rsa = decodePrivateKey(privk);
      if (rsa == null) {
        throw MegaException('Could not decrypt the MEGA session.');
      }
      final sidBytes = rsaDecryptSession(
        megaBase64Decode(loginResponse['csid'] as String),
        rsa,
      );
      _sid = megaBase64Encode(sidBytes.sublist(0, sidBytes.length < 43 ? sidBytes.length : 43));
    } else {
      throw MegaException('MEGA did not return a session.');
    }

    await refreshNodes();
    await _sessionStore.write(
      MegaSession(sid: _sid!, masterKey: megaBase64Encode(masterKey)),
    );
  }

  Future<void> logout() async {
    try {
      if (_sid != null) {
        await _api({'a': 'sml'});
      }
    } catch (_) {
      // Local sign-out still proceeds if MEGA cannot be reached.
    }
    _sid = null;
    _masterKey = null;
    _nodes = const [];
    await _sessionStore.clear();
  }

  Future<void> refreshNodes() async {
    _ensureLoggedIn();
    final response = await _api({'a': 'f', 'c': 1});
    if (response is! Map || response['f'] is! List) {
      throw MegaException('Could not load the MEGA file tree.');
    }
    final parsed = <MegaNode>[];
    for (final raw in response['f'] as List) {
      if (raw is! Map) {
        continue;
      }
      final node = _parseNode(raw.map((key, value) => MapEntry(key.toString(), value)));
      if (node != null) {
        parsed.add(node);
      }
    }
    _nodes = parsed;
  }

  Future<List<MegaNode>> listFolder(String path) async {
    if (_nodes.isEmpty) {
      await refreshNodes();
    }
    final folder = resolvePath(path);
    if (folder == null || !folder.isFolder) {
      throw MegaException('Folder $path was not found in this MEGA account.');
    }
    return _nodes.where((node) => node.parentHandle == folder.handle).toList();
  }

  MegaNode? resolvePath(String path) {
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    MegaNode? current;
    for (final node in _nodes) {
      if (node.kind == MegaNodeKind.root) {
        current = node;
        break;
      }
    }
    if (current == null) {
      return null;
    }
    for (final segment in segments) {
      MegaNode? next;
      for (final node in _nodes) {
        if (node.parentHandle == current!.handle && node.name == segment) {
          next = node;
          break;
        }
      }
      if (next == null) {
        return null;
      }
      current = next;
    }
    return current;
  }

  MegaNode? nodeByHandle(String handle) {
    for (final node in _nodes) {
      if (node.handle == handle) {
        return node;
      }
    }
    return null;
  }

  Future<void> downloadToFile({
    required MegaNode node,
    required File destination,
    void Function(MegaDownloadProgress progress)? onProgress,
  }) async {
    _ensureLoggedIn();
    if (!node.isFile || node.fileKey == null) {
      throw MegaException('This MEGA node cannot be downloaded.');
    }

    final info = await _api({'a': 'g', 'g': 1, 'n': node.handle});
    if (info is! Map || info['g'] is! String) {
      throw MegaException('MEGA did not return a download URL.');
    }
    final url = info['g'] as String;
    final size = (info['s'] as num?)?.toInt() ?? node.size;
    final key = unpackFileKey(Uint8List.fromList(node.fileKey!));

    final request = await _http.getUrl(Uri.parse(url));
    request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    final response = await request.close();
    if (response.statusCode == 509) {
      throw MegaException('MEGA transfer quota reached. Try again later.');
    }
    if (response.statusCode != 200) {
      throw MegaException('MEGA download failed (${response.statusCode}).');
    }

    await destination.parent.create(recursive: true);
    final sink = destination.openWrite();
    final mac = MegaMac(key.aesKey, key.nonce);
    final pending = BytesBuilder(copy: false);
    var received = 0;
    var offset = 0;

    try {
      await for (final chunk in response) {
        pending.add(chunk);
        final buffered = pending.takeBytes();
        final complete = buffered.length - (buffered.length % 16);
        if (complete > 0) {
          final slice = Uint8List.fromList(buffered.sublist(0, complete));
          final plain = ctrCrypt(key.aesKey, key.nonce, slice, start: offset);
          mac.update(plain);
          sink.add(plain);
          offset += complete;
          received += complete;
          onProgress?.call(MegaDownloadProgress(received, size));
        }
        if (complete < buffered.length) {
          pending.add(buffered.sublist(complete));
        }
      }

      final tail = pending.takeBytes();
      if (tail.isNotEmpty) {
        final plain = ctrCrypt(key.aesKey, key.nonce, Uint8List.fromList(tail), start: offset);
        mac.update(plain);
        sink.add(plain);
        received += tail.length;
        onProgress?.call(MegaDownloadProgress(received, size));
      }
      await sink.flush();
    } finally {
      await sink.close();
    }

    if (received != size) {
      await destination.delete();
      throw MegaException('Downloaded size did not match the MEGA file.');
    }
    if (!constantTimeEquals(mac.finish(), key.metaMac)) {
      await destination.delete();
      throw MegaException('MEGA file integrity check failed.');
    }
  }

  MegaNode? _parseNode(Map<String, dynamic> raw) {
    final handle = raw['h'] as String?;
    final type = raw['t'] as int?;
    if (handle == null || type == null) {
      return null;
    }
    final kind = switch (type) {
      0 => MegaNodeKind.file,
      1 => MegaNodeKind.folder,
      2 => MegaNodeKind.root,
      3 => MegaNodeKind.inbox,
      4 => MegaNodeKind.trash,
      _ => null,
    };
    if (kind == null) {
      return null;
    }

    var name = switch (kind) {
      MegaNodeKind.root => 'Cloud Drive',
      MegaNodeKind.inbox => 'Inbox',
      MegaNodeKind.trash => 'Rubbish Bin',
      _ => '',
    };
    Uint8List? fileKey;
    Uint8List? folderKey;

    if ((kind == MegaNodeKind.file || kind == MegaNodeKind.folder) &&
        raw['k'] is String &&
        _masterKey != null) {
      final decrypted = _decryptNodeKey(raw['k'] as String, kind == MegaNodeKind.file);
      if (decrypted != null) {
        if (kind == MegaNodeKind.file) {
          fileKey = decrypted;
        } else {
          folderKey = decrypted;
        }
        if (raw['a'] is String) {
          final attrs = unpackAttributes(
            decryptAttributes(
              megaBase64Decode(raw['a'] as String),
              kind == MegaNodeKind.file
                  ? unpackFileKey(decrypted).aesKey
                  : decrypted,
            ),
          );
          final decodedName = attrs?['n'];
          if (decodedName is String) {
            name = decodedName;
          }
        }
      }
    }

    final timestamp = (raw['ts'] as num?)?.toInt() ?? 0;
    return MegaNode(
      handle: handle,
      parentHandle: raw['p'] as String?,
      kind: kind,
      name: name,
      size: (raw['s'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(timestamp * 1000, isUtc: true),
      fileKey: fileKey,
      folderKey: folderKey,
    );
  }

  Uint8List? _decryptNodeKey(String encoded, bool isFile) {
    final masterKey = _masterKey;
    if (masterKey == null) {
      return null;
    }
    final alternatives = encoded.split('/');
    for (final part in alternatives) {
      final pieces = part.split(':');
      final keyPart = pieces.last;
      try {
        final encrypted = megaBase64Decode(keyPart);
        if (encrypted.length <= 32 && encrypted.length % 16 == 0) {
          final decrypted = aesEcbDecrypt(masterKey, encrypted);
          if (isFile && decrypted.length >= 32) {
            return Uint8List.fromList(decrypted.sublist(0, 32));
          }
          if (!isFile && decrypted.length >= 16) {
            return Uint8List.fromList(decrypted.sublist(0, 16));
          }
        }
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Future<dynamic> _api(Map<String, dynamic> command, {int retries = 0}) async {
    final id = _sequence++;
    return _sendApi(command, id: id, retries: retries);
  }

  Future<dynamic> _sendApi(
    Map<String, dynamic> command, {
    required int id,
    required int retries,
    String? hashcash,
  }) async {
    final query = <String, String>{'id': '$id'};
    if (_sid != null) {
      query['sid'] = _sid!;
    }
    final uri = Uri.parse(_apiRoot).replace(queryParameters: query);
    final request = await _http.postUrl(uri);
    request.headers.contentType = ContentType.json;
    request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    if (hashcash != null) {
      request.headers.set('X-Hashcash', hashcash);
    }
    request.add(utf8.encode(jsonEncode([command])));
    final response = await request.close();
    final challenge = response.headers.value('x-hashcash');
    final body = await utf8.decodeStream(response);

    if (challenge != null && challenge.isNotEmpty) {
      if (retries >= 3) {
        throw MegaException('MEGA proof-of-work challenge failed.');
      }
      final token = await solveHashcash(challenge);
      return _sendApi(command, id: id, retries: retries + 1, hashcash: token);
    }

    if (response.statusCode >= 500) {
      if (retries < 4) {
        await Future<void>.delayed(Duration(seconds: 1 << retries));
        return _sendApi(command, id: id, retries: retries + 1);
      }
      throw MegaException('MEGA is temporarily unavailable.', retryable: true);
    }

    return _decodeApiBody(body, command, id, retries);
  }

  Future<dynamic> _decodeApiBody(
    String body,
    Map<String, dynamic> command,
    int id,
    int retries,
  ) async {
    final decoded = jsonDecode(body);
    dynamic payload = decoded;
    if (decoded is List && decoded.isNotEmpty) {
      payload = decoded.first;
    }
    if (payload is int && payload < 0) {
      if (payload == -3 && retries < 4) {
        await Future<void>.delayed(Duration(seconds: 1 << retries));
        return _sendApi(command, id: id, retries: retries + 1);
      }
      throw _errorForCode(payload);
    }
    return payload;
  }

  MegaException _errorForCode(int code) {
    switch (code) {
      case -9:
        return MegaException('Email or password is incorrect.', code: code);
      case -15:
        return MegaException('The MEGA session expired. Sign in again.', code: code);
      case -16:
        return MegaException('This MEGA account is blocked.', code: code);
      case -26:
        return MegaTwoFactorRequired();
      default:
        return MegaException('MEGA request failed ($code).', code: code);
    }
  }

  void _ensureLoggedIn() {
    if (!isLoggedIn) {
      throw MegaException('Sign in to MEGA first.');
    }
  }
}

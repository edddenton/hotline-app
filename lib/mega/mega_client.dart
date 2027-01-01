import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:wakelock_plus/wakelock_plus.dart';

import 'mega_crypto.dart';
import 'mega_diagnostics.dart';
import 'mega_models.dart';
import 'mega_tree_cache.dart';
import 'session_store.dart';

typedef MegaApiCall = Future<dynamic> Function(Map<String, dynamic> command);

/// Builds the MEGA prelogin command. The password is never part of this request.
Map<String, dynamic> buildPreloginRequest(String email) {
  return {'a': 'us0', 'user': email.trim().toLowerCase()};
}

/// Builds the MEGA fetch-nodes command used by the official SDK and web client.
Map<String, dynamic> buildFetchNodesRequest() {
  return {'a': 'f', 'c': 1, 'r': 1};
}

/// Unwraps a MEGA `/cs` response.
///
/// The body is a one-element array, one entry per command. With the `v=3`
/// query parameter, a command that returns a sequence tag uses
/// `["tag", result]`. A put-nodes success is then `[["tag", 0]]`, which is
/// 16 bytes when the tag is 8 characters. The `v=3` flag stays; the pair is
/// unwrapped here.
dynamic unwrapMegaCsResponse(dynamic decoded) {
  var payload = decoded;
  if (payload is List && payload.length == 1) {
    payload = payload.first;
  }
  if (payload is List &&
      payload.length == 2 &&
      payload.first is String &&
      (payload[1] is int ||
          payload[1] is Map ||
          payload[1] is List ||
          payload[1] == null)) {
    payload = payload[1];
  }
  return payload;
}

/// A put-nodes reply is success unless MEGA returned a negative error code.
/// With `v=3` the unwrapped success is often `[]` or `0`, not `{f:[node]}`.
bool putNodesSucceeded(dynamic payload) {
  if (payload is int) {
    return payload >= 0;
  }
  return payload is List || payload is Map;
}

/// Builds the MEGA login command.
///
/// Official clients send a random 16-byte `sek` with `us`. Version 2 accounts
/// reject a login that omits it with EARGS (-2).
Map<String, dynamic> buildLoginRequest({
  required String email,
  required String userHash,
  required String sessionKey,
  String? twoFactorCode,
}) {
  final request = <String, dynamic>{
    'a': 'us',
    'user': email.trim().toLowerCase(),
    'uh': userHash,
    'sek': sessionKey,
  };
  if (twoFactorCode != null && twoFactorCode.trim().isNotEmpty) {
    request['mfa'] = twoFactorCode.trim();
  }
  return request;
}

class MegaClient {
  MegaClient({
    SessionStore? sessionStore,
    HttpClient? httpClient,
    MegaApiCall? apiCall,
    this.treeCache,
    this.userAgent = 'Hotline/0.1',
  }) : _sessionStore = sessionStore ?? SecureSessionStore(),
       _http = httpClient ?? (HttpClient()..connectionTimeout = const Duration(seconds: 4)),
       // ignore: prefer_initializing_formals
       _apiCall = apiCall;

  static const _apiRoot = 'https://g.api.mega.co.nz/cs';
  static const issuesRoot = '/Hotline/issues';
  static const issuesPath = '/Hotline/issues/2027';

  final SessionStore _sessionStore;
  final HttpClient _http;
  final MegaApiCall? _apiCall;
  MegaTreeCache? treeCache;
  final String userAgent;
  final MegaDiagnostics diagnostics = MegaDiagnostics();

  int _sequence = DateTime.now().millisecondsSinceEpoch & 0xffffffff;
  String? _sid;
  Uint8List? _masterKey;
  List<MegaNode> _nodes = const [];
  DateTime? _nodesFetchedAt;
  bool _sessionChecked = false;
  Future<void>? _refreshing;
  String? _sn;
  bool _loadedTreeCache = false;
  int _wakeHolds = 0;

  bool get isLoggedIn => _sid != null && _masterKey != null;

  String get diagnosticsText => diagnostics.dump();

  void attachTreeCache(MegaTreeCache cache) {
    treeCache = cache;
  }

  Future<bool> hasSavedSession() async {
    return await _sessionStore.read() != null;
  }

  Future<void> discardSession() => _discardSession();

  /// Restores a saved session.
  ///
  /// A definitive MEGA auth rejection clears the session. Network failures keep
  /// it so the cached library can open offline.
  /// Quick check that MEGA answers. A network failure returns false.
  /// EAGAIN means MEGA is reachable but busy, so that counts as online.
  Future<bool> canReachMega() async {
    if (!isLoggedIn) {
      final saved = await _sessionStore.read();
      if (saved == null || !saved.isCurrent) {
        return false;
      }
      try {
        _sid = saved.sid;
        _masterKey = megaBase64Decode(saved.masterKey);
      } catch (_) {
        return false;
      }
    }
    try {
      await _api({'a': 'ug'}, step: 'reachability').timeout(
        const Duration(seconds: 3),
      );
      _sessionChecked = true;
      return true;
    } on MegaException catch (error) {
      if (error.code == -3) {
        return true;
      }
      if (isDefinitiveAuthRejection(error)) {
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> resumeSession() async {
    final saved = await _sessionStore.read();
    if (saved == null || !saved.isCurrent) {
      if (saved != null) {
        await _sessionStore.clear();
      }
      return false;
    }
    try {
      _sid = saved.sid;
      _masterKey = megaBase64Decode(saved.masterKey);
    } catch (_) {
      await _discardSession();
      return false;
    }
    try {
      await refreshNodes();
      return true;
    } catch (error) {
      if (isDefinitiveAuthRejection(error)) {
        await _discardSession();
        return false;
      }
      return true;
    }
  }

  Future<void> _discardSession() async {
    _sid = null;
    _masterKey = null;
    _nodes = const [];
    _nodesFetchedAt = null;
    _sessionChecked = false;
    _sn = null;
    _loadedTreeCache = false;
    await treeCache?.clear();
    await _sessionStore.clear();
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

    final prelogin = await _api(
      buildPreloginRequest(normalizedEmail),
      step: 'prelogin',
    );
    if (prelogin is! Map) {
      throw MegaException(
        'MEGA prelogin returned an unexpected response.',
        step: 'prelogin',
      );
    }

    late final Uint8List passwordAes;
    late final String userHash;
    final version = prelogin['v'];
    final versionNumber = version is num
        ? version.toInt()
        : int.tryParse('$version');
    if (versionNumber == 2) {
      final saltValue = prelogin['s'];
      if (saltValue is! String || saltValue.isEmpty) {
        throw MegaException(
          'MEGA prelogin did not return an account salt.',
          step: 'prelogin',
        );
      }
      final salt = megaBase64Decode(saltValue);
      final derived = prepareKeyV2(
        Uint8List.fromList(utf8.encode(password)),
        salt,
      );
      passwordAes = Uint8List.fromList(derived.sublist(0, 16));
      userHash = megaBase64Encode(derived.sublist(16));
    } else if (versionNumber == 1) {
      passwordAes = prepareKeyV1(Uint8List.fromList(utf8.encode(password)));
      userHash = megaBase64Encode(
        stringHash(
          Uint8List.fromList(utf8.encode(normalizedEmail)),
          passwordAes,
        ),
      );
    } else {
      throw MegaException(
        'This MEGA account version is not supported.',
        step: 'prelogin',
      );
    }

    final request = buildLoginRequest(
      email: normalizedEmail,
      userHash: userHash,
      sessionKey: megaBase64Encode(randomBytes(16)),
      twoFactorCode: twoFactorCode,
    );

    final loginResponse = await _api(request, step: 'login');
    if (loginResponse is! Map) {
      throw MegaException(
        'MEGA login returned an unexpected response.',
        step: 'login',
      );
    }

    diagnostics.add('login response ${summarizeMegaPayload(loginResponse)}');
    final masterKey = aesEcbDecrypt(
      passwordAes,
      megaBase64Decode(loginResponse['k'] as String),
    );
    _masterKey = masterKey;
    if (loginResponse['tsid'] is String) {
      _sid = loginResponse['tsid'] as String;
      diagnostics.add('session source=tsid sidLen=${_sid!.length}');
    } else if (loginResponse['csid'] is String &&
        loginResponse['privk'] is String) {
      final encryptedPrivk = megaBase64Decode(loginResponse['privk'] as String);
      final paddedLength =
          encryptedPrivk.length + ((16 - encryptedPrivk.length % 16) % 16);
      final padded = Uint8List(paddedLength);
      padded.setRange(0, encryptedPrivk.length, encryptedPrivk);
      final privk = aesEcbDecrypt(masterKey, padded);
      final rsa = decodePrivateKey(privk);
      if (rsa == null) {
        throw MegaException(
          'Could not decrypt the MEGA session.',
          step: 'login',
        );
      }
      final sidBytes = rsaDecryptSession(
        megaBase64Decode(loginResponse['csid'] as String),
        rsa,
      );
      final userHandle = loginResponse['u'];
      final handleMatches =
          userHandle is String &&
          userHandle.length == 11 &&
          sidBytes.length >= 27 &&
          utf8.decode(sidBytes.sublist(16, 27), allowMalformed: true) ==
              userHandle;
      diagnostics.add(
        'session source=csid sidBytes=${sidBytes.length} handleCheck=${handleMatches ? 'passed' : 'failed'}',
      );
      if (!handleMatches) {
        throw MegaException(
          'Could not decrypt the MEGA session.',
          step: 'login',
        );
      }
      _sid = megaBase64Encode(sidBytes);
    } else {
      diagnostics.add(
        'session source=missing loginKeys=${sortedKeys(loginResponse).join(',')}',
      );
      throw MegaException('MEGA did not return a session.', step: 'login');
    }

    diagnostics.add('session ready sidLen=${_sid!.length}');
    await refreshNodes();
    await _sessionStore.write(
      MegaSession(sid: _sid!, masterKey: megaBase64Encode(masterKey)),
    );
  }

  Future<void> logout() async {
    try {
      if (_sid != null) {
        await _api({'a': 'sml'}, step: 'logout');
      }
    } catch (_) {
      // Local sign-out still proceeds if MEGA cannot be reached.
    }
    _sid = null;
    _masterKey = null;
    _nodes = const [];
    _nodesFetchedAt = null;
    _sessionChecked = false;
    _sn = null;
    _loadedTreeCache = false;
    await treeCache?.clear();
    await _sessionStore.clear();
  }

  Future<void> refreshNodes({bool force = false}) {
    if (!force &&
        _nodes.isNotEmpty &&
        _nodesFetchedAt != null &&
        DateTime.now().difference(_nodesFetchedAt!) <
            const Duration(seconds: 15)) {
      diagnostics.add('fetch nodes reused cached tree nodes=${_nodes.length}');
      return Future<void>.value();
    }
    final inflight = _refreshing;
    if (inflight != null) {
      return inflight;
    }
    final future = _refreshNodesNow();
    _refreshing = future;
    return future.whenComplete(() {
      if (identical(_refreshing, future)) {
        _refreshing = null;
      }
    });
  }

  Future<void> _refreshNodesNow() async {
    _ensureLoggedIn();
    // Official clients load user data before fetch-nodes. A successful ug call
    // also shows whether MEGA accepted the session id. Later refreshes reuse
    // that check so launch does not download the full tree twice.
    if (!_sessionChecked) {
      await _api({'a': 'ug'}, step: 'user data');
      _sessionChecked = true;
    }
    if (!_loadedTreeCache && _nodes.isEmpty) {
      _loadedTreeCache = true;
      final cached = await treeCache?.load();
      if (cached != null) {
        _nodes = cached.nodes;
        _sn = cached.sn;
        diagnostics.add('fetch nodes loaded cache nodes=${_nodes.length}');
      }
    }
    if (_nodes.isNotEmpty && _sn != null && _sn!.isNotEmpty) {
      final updated = await _applyScDelta();
      if (updated) {
        return;
      }
      diagnostics.add('fetch nodes delta failed, falling back to full tree');
    }
    await _fetchFullTree();
  }

  Future<void> _fetchFullTree() async {
    Object? lastError;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _fetchFullTreeOnce();
        return;
      } catch (error) {
        lastError = error;
        if (!isTransientNetworkError(error) || attempt == 2) {
          rethrow;
        }
        diagnostics.add(
          'fetch nodes retry=${attempt + 1} error=${redactMegaSecrets(error.toString())}',
        );
        await Future<void>.delayed(Duration(milliseconds: 400 * (1 << attempt)));
      }
    }
    throw lastError!;
  }

  Future<void> _fetchFullTreeOnce() async {
    final response = await _api(buildFetchNodesRequest(), step: 'fetch nodes');
    if (response is! Map || response['f'] is! List) {
      throw MegaException(
        'Could not load the MEGA file tree.',
        step: 'fetch nodes',
      );
    }
    final parsed = <MegaNode>[];
    for (final raw in response['f'] as List) {
      if (raw is! Map) {
        continue;
      }
      final node = _parseNode(
        raw.map((key, value) => MapEntry(key.toString(), value)),
      );
      if (node != null) {
        parsed.add(node);
      }
    }
    _nodes = parsed;
    _nodesFetchedAt = DateTime.now();
    final sn = response['sn'];
    if (sn is String && sn.isNotEmpty) {
      _sn = sn;
      await treeCache?.save(sn, parsed);
    }
    final trash = parsed
        .where((node) => node.kind == MegaNodeKind.trash)
        .length;
    diagnostics.add('fetch nodes parsed=${parsed.length} rubbishNodes=$trash');
  }

  Future<bool> _applyScDelta() async {
    final sn = _sn;
    if (sn == null || sn.isEmpty) {
      return false;
    }
    try {
      for (var round = 0; round < 8; round++) {
        final response = await _sc(sn: _sn!);
        if (response is int || response is! Map) {
          return false;
        }
        if (response['w'] is String) {
          _nodesFetchedAt = DateTime.now();
          diagnostics.add('fetch nodes delta current nodes=${_nodes.length}');
          return true;
        }
        final packets = response['a'];
        if (packets is List && packets.isNotEmpty) {
          _nodes = applyMegaActionPackets(
            _nodes,
            packets,
            _parseNode,
            _updateNodeFromPacket,
          );
        }
        final next = response['sn'];
        if (next is String && next.isNotEmpty) {
          _sn = next;
        }
        await treeCache?.save(_sn ?? sn, _nodes);
        if (response['ir'] != 1) {
          _nodesFetchedAt = DateTime.now();
          diagnostics.add(
            'fetch nodes delta packets=${packets is List ? packets.length : 0} nodes=${_nodes.length}',
          );
          return _sn != null;
        }
      }
      return false;
    } catch (error) {
      diagnostics.add(
        'fetch nodes delta error=${redactMegaSecrets(error.toString())}',
      );
      return false;
    }
  }

  Future<dynamic> _sc({required String sn}) async {
    if (_apiCall != null) {
      return _api({'a': 'sc', 'sn': sn}, step: 'action packets');
    }
    final query = <String, String>{'sn': sn};
    if (_sid != null) {
      query['sid'] = _sid!;
    }
    final uri = Uri.https('g.api.mega.co.nz', '/sc', query);
    final request = await _http.postUrl(uri);
    request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    final response = await request.close();
    final body = await utf8.decodeStream(response);
    diagnostics.add(
      'action packets query=${sortedKeys(query).join(',')} sidLen=${_sid?.length ?? 0} http=${response.statusCode} responseBytes=${body.length}',
    );
    if (body.trim().isEmpty) {
      throw MegaException('MEGA action packets returned an empty response.');
    }
    final decoded = jsonDecode(body);
    if (decoded is int && decoded < 0) {
      throw _errorForCode(decoded, 'action packets');
    }
    return decoded;
  }

  MegaNode _updateNodeFromPacket(MegaNode current, Map<dynamic, dynamic> packet) {
    var name = current.name;
    final attrs = packet['at'];
    final key = current.fileKey ?? current.folderKey;
    if (attrs is String && key != null) {
      try {
        final keyBytes = Uint8List.fromList(key);
        final unpacked = current.isFile ? unpackFileKey(keyBytes).aesKey : keyBytes;
        final decoded = unpackAttributes(
          decryptAttributes(megaBase64Decode(attrs), unpacked),
        );
        final decodedName = decoded?['n'];
        if (decodedName is String && decodedName.isNotEmpty) {
          name = decodedName;
        }
      } catch (_) {}
    }
    return MegaNode(
      handle: current.handle,
      parentHandle: packet['p']?.toString() ?? current.parentHandle,
      kind: current.kind,
      name: name,
      size: (packet['s'] as num?)?.toInt() ?? current.size,
      createdAt: packet['ts'] is num
          ? DateTime.fromMillisecondsSinceEpoch(
              (packet['ts'] as num).toInt() * 1000,
              isUtc: true,
            )
          : current.createdAt,
      fileKey: current.fileKey,
      folderKey: current.folderKey,
    );
  }

  Future<void> holdWakeLock() async {
    _wakeHolds++;
    if (_wakeHolds == 1) {
      try {
        await WakelockPlus.enable();
      } catch (_) {}
    }
  }

  Future<void> releaseWakeLock() async {
    if (_wakeHolds == 0) {
      return;
    }
    _wakeHolds--;
    if (_wakeHolds == 0) {
      try {
        await WakelockPlus.disable();
      } catch (_) {}
    }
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
          // Prefer a folder when MEGA has same-name siblings.
          if (next == null || (!next.isFolder && node.isFolder)) {
            next = node;
          }
          if (node.isFolder) {
            break;
          }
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

    final info = await _api({
      'a': 'g',
      'g': 1,
      'n': node.handle,
    }, step: 'download');
    if (info is! Map || info['g'] is! String) {
      throw MegaException(
        'MEGA did not return a download URL.',
        step: 'download',
      );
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
        final plain = ctrCrypt(
          key.aesKey,
          key.nonce,
          Uint8List.fromList(tail),
          start: offset,
        );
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
    final handleValue = raw['h'];
    final handle = handleValue is String
        ? handleValue
        : handleValue?.toString();
    final typeValue = raw['t'];
    final type = typeValue is num
        ? typeValue.toInt()
        : int.tryParse('$typeValue');
    if (handle == null || handle.isEmpty || type == null) {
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
      final decrypted = _decryptNodeKey(
        raw['k'] as String,
        kind == MegaNodeKind.file,
      );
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
      parentHandle: raw['p']?.toString(),
      kind: kind,
      name: name,
      size: (raw['s'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        timestamp * 1000,
        isUtc: true,
      ),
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

  Future<dynamic> _api(
    Map<String, dynamic> command, {
    required String step,
    int retries = 0,
  }) async {
    try {
      if (_apiCall != null) {
        final result = await _apiCall(command);
        diagnostics.add(
          '$step mock request=${command['a']} keys=${sortedKeys(command).join(',')} result=${summarizeMegaPayload(result)} sidLen=${_sid?.length ?? 0}',
        );
        if (result is int && result < 0) {
          throw _errorForCode(result, step);
        }
        return result;
      }
      final id = _sequence++;
      return await _sendApi(command, id: id, retries: retries, step: step);
    } catch (error) {
      if (error is MegaException) {
        rethrow;
      }
      if (isTransientNetworkError(error) && retries < 2) {
        diagnostics.add(
          '$step network retry=${retries + 1} error=${redactMegaSecrets(error.toString())}',
        );
        await Future<void>.delayed(Duration(milliseconds: 400 * (1 << retries)));
        return _api(command, step: step, retries: retries + 1);
      }
      throw MegaException(
        redactMegaSecrets(error.toString()),
        step: step,
        retryable: isTransientNetworkError(error),
      );
    }
  }

  Future<dynamic> _sendApi(
    Map<String, dynamic> command, {
    required int id,
    required int retries,
    required String step,
    String? hashcash,
  }) async {
    final query = <String, String>{'id': '$id', 'v': '3'};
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
    final bodyBytes = utf8.encode(jsonEncode([command]));
    request.contentLength = bodyBytes.length;
    request.add(bodyBytes);
    final response = await request.close();
    final challenge = response.headers.value('x-hashcash');
    final body = await utf8.decodeStream(response);
    diagnostics.add(
      '$step request=${command['a']} keys=${sortedKeys(command).join(',')} query=${sortedKeys(query).join(',')} sidLen=${_sid?.length ?? 0} bodyBytes=${bodyBytes.length} http=${response.statusCode} hashcash=${challenge != null && challenge.isNotEmpty} responseBytes=${body.length}',
    );

    if (challenge != null && challenge.isNotEmpty) {
      if (retries >= 3) {
        throw MegaException(
          'MEGA $step failed: proof-of-work challenge was rejected.',
          step: step,
        );
      }
      final token = await solveHashcash(challenge);
      return _sendApi(
        command,
        id: id,
        retries: retries + 1,
        step: step,
        hashcash: token,
      );
    }

    if (response.statusCode >= 500) {
      if (retries < 4) {
        await Future<void>.delayed(Duration(seconds: 1 << retries));
        return _sendApi(command, id: id, retries: retries + 1, step: step);
      }
      throw MegaException(
        'MEGA is temporarily unavailable.',
        step: step,
        retryable: true,
      );
    }

    if (body.trim().isEmpty) {
      throw MegaException(
        'MEGA $step failed with an empty response (HTTP ${response.statusCode}).',
        step: step,
      );
    }

    return _decodeApiBody(body, command, id, retries, step);
  }

  Future<dynamic> _decodeApiBody(
    String body,
    Map<String, dynamic> command,
    int id,
    int retries,
    String step,
  ) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(body);
    } catch (_) {
      diagnostics.add('$step response decode=failed bytes=${body.length}');
      rethrow;
    }
    diagnostics.add('$step response ${summarizeMegaResponse(decoded)}');
    if (command['a'] == 'p' && body.length <= 200) {
      diagnostics.add('put raw=$body');
    }
    final payload = unwrapMegaCsResponse(decoded);
    if (payload is int && payload < 0) {
      if (payload == -3 && retries < 4) {
        await Future<void>.delayed(Duration(seconds: 1 << retries));
        return _sendApi(command, id: id, retries: retries + 1, step: step);
      }
      throw _errorForCode(payload, step);
    }
    return payload;
  }

  MegaException _errorForCode(int code, String step) {
    switch (code) {
      case -2:
        return MegaException('MEGA $step failed (-2).', code: code, step: step);
      case -9:
        return MegaException(
          step == 'login' || step == 'prelogin'
              ? 'Email or password is incorrect.'
              : 'MEGA $step failed (-9).',
          code: code,
          step: step,
        );
      case -15:
        return MegaException(
          'The MEGA session expired. Sign in again.',
          code: code,
          step: step,
        );
      case -16:
        return MegaException(
          'This MEGA account is blocked.',
          code: code,
          step: step,
        );
      case -26:
        return MegaTwoFactorRequired();
      default:
        return MegaException(
          'MEGA $step failed ($code).',
          code: code,
          step: step,
        );
    }
  }

  /// Creates folders only under `/Hotline/likes` and `/Hotline/app`.
  Future<MegaNode> ensureWritableFolder(String path) async {
    _ensureLoggedIn();
    _assertWritableFolder(path);
    final existing = resolvePath(path);
    if (existing != null) {
      if (!existing.isFolder) {
        throw MegaException('MEGA path $path is not a folder.');
      }
      return existing;
    }
    final segments = path.split('/').where((part) => part.isNotEmpty).toList();
    var currentPath = '';
    MegaNode? parent;
    for (final segment in segments) {
      currentPath = '$currentPath/$segment';
      final found = resolvePath(currentPath);
      if (found != null) {
        parent = found;
        continue;
      }
      if (parent == null) {
        throw MegaException('MEGA folder $currentPath cannot be created.');
      }
      _assertWritableFolder(currentPath);
      parent = await _createFolder(parent, segment);
    }
    return parent!;
  }

  /// Every file with this name in the folder. MEGA allows same-name siblings.
  Future<List<MegaNode>> filesNamed(String folderPath, String name) async {
    if (_nodes.isEmpty) {
      await refreshNodes();
    }
    final folder = resolvePath(folderPath);
    if (folder == null || !folder.isFolder) {
      return const [];
    }
    return _nodes
        .where(
          (node) =>
              node.parentHandle == folder.handle &&
              node.isFile &&
              node.name == name,
        )
        .toList();
  }

  /// Moves one Hotline-owned likes or settings file to the MEGA Rubbish Bin.
  /// This is not a permanent delete.
  Future<void> moveOwnedFileToRubbish(MegaNode node) async {
    _ensureLoggedIn();
    if (!node.isFile) {
      throw MegaException('Hotline will not move that MEGA node.');
    }
    final parent = node.parentHandle == null
        ? null
        : nodeByHandle(node.parentHandle!);
    if (parent == null) {
      throw MegaException('Hotline will not move that MEGA node.');
    }
    final path = '${_pathOf(parent)}/${node.name}';
    diagnostics.add('rubbish path=$path');
    _assertWritableFile(path);
    final rubbish = await _rubbishBin();
    diagnostics.add(
      'rubbish move name=${node.name} node=${node.handle} target=${rubbish.handle}',
    );
    // Official clients move to the rubbish node handle. `i` is the move
    // idempotence token the MEGA SDK sends on every move.
    try {
      await _api({
        'a': 'm',
        'n': node.handle,
        't': rubbish.handle,
        'i': megaBase64Encode(randomBytes(8)),
      }, step: 'rubbish');
      diagnostics.add('rubbish move ok n=1 name=${node.name}');
    } on MegaException catch (error) {
      diagnostics.add(
        'rubbish move failed code=${error.code ?? 'none'} name=${node.name}',
      );
      rethrow;
    } catch (error) {
      diagnostics.add(
        'rubbish move failed code=none name=${node.name} error=${redactMegaSecrets(error.toString())}',
      );
      rethrow;
    }
  }

  Future<MegaNode> _rubbishBin() async {
    MegaNode? find() {
      for (final candidate in _nodes) {
        if (candidate.kind == MegaNodeKind.trash) {
          return candidate;
        }
      }
      return null;
    }

    var rubbish = find();
    if (rubbish == null) {
      await refreshNodes(force: true);
      rubbish = find();
    }
    if (rubbish == null) {
      throw MegaException('MEGA Rubbish Bin was not found.', step: 'rubbish');
    }
    return rubbish;
  }

  /// Keeps one same-name file and moves every other copy to the Rubbish Bin.
  Future<void> dedupeNamedFiles({
    required String folderPath,
    required String name,
    String? keepHandle,
    bool refresh = true,
    bool verify = true,
  }) async {
    if (refresh) {
      await refreshNodes(force: true);
    }
    final copies = await filesNamed(folderPath, name);
    diagnostics.add('dedupe $name copies=${copies.length}');
    if (copies.length < 2) {
      return;
    }
    MegaNode? kept;
    if (keepHandle != null) {
      for (final copy in copies) {
        if (copy.handle == keepHandle) {
          kept = copy;
          break;
        }
      }
    }
    kept ??=
        (copies.toList()..sort(
              (left, right) => right.createdAt.compareTo(left.createdAt),
            ))
            .first;
    final failures = <String>[];
    var moved = 0;
    for (final copy in copies) {
      if (copy.handle == kept.handle) {
        continue;
      }
      try {
        await moveOwnedFileToRubbish(copy);
        moved++;
      } catch (error) {
        failures.add('${copy.handle}: ${redactMegaSecrets(error.toString())}');
        diagnostics.add(
          'rubbish move failed code=${error is MegaException ? error.code ?? 'none' : 'none'} name=${copy.name}',
        );
      }
    }
    diagnostics.add('rubbish move ok n=$moved name=$name');
    if (!verify) {
      if (failures.isNotEmpty) {
        throw MegaException(
          'MEGA could not move every extra copy of $name. ${failures.join('; ')}',
          step: 'rubbish',
        );
      }
      return;
    }
    await refreshNodes(force: true);
    final left = await filesNamed(folderPath, name);
    if (left.length != 1 || failures.isNotEmpty) {
      throw MegaException(
        'MEGA still has ${left.length} copies of $name after cleanup.'
        '${failures.isEmpty ? '' : ' ${failures.join('; ')}'}',
        step: 'rubbish',
      );
    }
  }

  /// Uploads a new file, then moves older same-name copies to the Rubbish Bin.
  /// Only likes files and the Hotline app files named in [_assertWritableFile]
  /// may be written.
  Future<void> uploadTextFile({
    required String folderPath,
    required String name,
    required String contents,
    bool dedupe = true,
  }) async {
    await holdWakeLock();
    try {
      await _uploadTextFile(
        folderPath: folderPath,
        name: name,
        contents: contents,
        dedupe: dedupe,
      );
    } finally {
      await releaseWakeLock();
    }
  }

  Future<void> _uploadTextFile({
    required String folderPath,
    required String name,
    required String contents,
    required bool dedupe,
  }) async {
    _ensureLoggedIn();
    final target = '$folderPath/$name';
    _assertWritableFile(target);
    final folder = await ensureWritableFolder(folderPath);
    final beforeHandles = (await filesNamed(folderPath, name))
        .map((node) => node.handle)
        .toSet();
    final plain = Uint8List.fromList(utf8.encode(contents));
    final aesKey = randomBytes(16);
    final nonce = randomBytes(8);
    final mac = MegaMac(aesKey, nonce);
    final encrypted = ctrCrypt(aesKey, nonce, plain);
    mac.update(plain);
    final fileKey = packFileKey(aesKey, nonce, mac.finish());

    final uploadInfo = await _api({
      'a': 'u',
      's': encrypted.length,
    }, step: 'upload');
    if (uploadInfo is! Map || uploadInfo['p'] is! String) {
      throw MegaException('MEGA did not return an upload URL.', step: 'upload');
    }
    final request = await _http.postUrl(Uri.parse(uploadInfo['p'] as String));
    request.headers.set(HttpHeaders.userAgentHeader, userAgent);
    request.contentLength = encrypted.length;
    request.add(encrypted);
    final response = await request.close();
    final completion = (await utf8.decodeStream(response)).trim();
    if (response.statusCode != 200 ||
        completion.isEmpty ||
        completion.startsWith('-')) {
      throw MegaException('MEGA upload failed.', step: 'upload');
    }

    final masterKey = _masterKey!;
    final attrs = encryptAttributes({'n': name}, aesKey);
    final put = await _api({
      'a': 'p',
      't': folder.handle,
      'n': [
        {
          'h': completion,
          't': 0,
          'a': megaBase64Encode(attrs),
          'k': megaBase64Encode(aesEcbEncrypt(masterKey, fileKey)),
        },
      ],
    }, step: 'upload');
    if (!putNodesSucceeded(put)) {
      throw MegaException(
        'MEGA did not store the uploaded file.',
        step: 'upload',
      );
    }
    diagnostics.add(
      'upload put accepted result=${put is int ? put : put is List ? 'list${put.length}' : 'map'}',
    );
    if (dedupe) {
      try {
        await confirmAndDedupe(
          folderPath: folderPath,
          name: name,
          beforeHandles: beforeHandles,
        );
      } catch (error) {
        diagnostics.add(
          'upload dedupe failed $name error=${redactMegaSecrets(error.toString())}',
        );
      }
    }
  }

  /// Fresh tree, then keep the newest same-name file and rubbish the rest.
  /// A missing new node is logged. It does not fail the save.
  Future<void> confirmAndDedupe({
    required String folderPath,
    required String name,
    Set<String>? beforeHandles,
    bool refresh = true,
    bool verify = true,
  }) async {
    await holdWakeLock();
    try {
      await _confirmAndDedupeLocked(
        folderPath: folderPath,
        name: name,
        beforeHandles: beforeHandles,
        refresh: refresh,
        verify: verify,
      );
    } finally {
      await releaseWakeLock();
    }
  }

  Future<void> _confirmAndDedupeLocked({
    required String folderPath,
    required String name,
    Set<String>? beforeHandles,
    required bool refresh,
    required bool verify,
  }) async {
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        await _confirmAndDedupeOnce(
          folderPath: folderPath,
          name: name,
          beforeHandles: beforeHandles,
          refresh: refresh || attempt > 0,
          verify: verify,
        );
        return;
      } catch (error) {
        if (!isTransientNetworkError(error) || attempt == 2) {
          rethrow;
        }
        diagnostics.add(
          'upload confirm retry=${attempt + 1} $name error=${redactMegaSecrets(error.toString())}',
        );
        await Future<void>.delayed(Duration(milliseconds: 400 * (1 << attempt)));
      }
    }
  }

  Future<void> _confirmAndDedupeOnce({
    required String folderPath,
    required String name,
    Set<String>? beforeHandles,
    required bool refresh,
    required bool verify,
  }) async {
    if (refresh) {
      await refreshNodes(force: true);
    }
    final copies = await filesNamed(folderPath, name);
    final added = beforeHandles == null
        ? copies
        : copies.where((node) => !beforeHandles.contains(node.handle)).toList();
    diagnostics.add(
      'upload confirm $name copies=${copies.length} added=${added.length}',
    );
    if (added.isEmpty) {
      diagnostics.add('upload confirm $name did not see a new handle');
    }
    if (copies.length < 2) {
      return;
    }
    final keep = added.isNotEmpty
        ? (added.toList()..sort(
                (left, right) => right.createdAt.compareTo(left.createdAt),
              ))
              .first
              .handle
        : null;
    await dedupeNamedFiles(
      folderPath: folderPath,
      name: name,
      keepHandle: keep,
      refresh: false,
      verify: verify,
    );
  }

  Future<String> downloadTextFile(MegaNode node) async {
    final temp = File(
      '${Directory.systemTemp.path}/hotline-${node.handle}-${DateTime.now().microsecondsSinceEpoch}.txt',
    );
    try {
      await downloadToFile(node: node, destination: temp);
      return await temp.readAsString();
    } finally {
      if (await temp.exists()) {
        await temp.delete();
      }
    }
  }

  Future<MegaNode> _createFolder(MegaNode parent, String name) async {
    final folderKey = randomBytes(16);
    final attrs = encryptAttributes({'n': name}, folderKey);
    final created = await _api({
      'a': 'p',
      't': parent.handle,
      'n': [
        {
          'h': 'xxxxxxxx',
          't': 1,
          'a': megaBase64Encode(attrs),
          'k': megaBase64Encode(aesEcbEncrypt(_masterKey!, folderKey)),
        },
      ],
    }, step: 'create folder');
    if (!putNodesSucceeded(created)) {
      throw MegaException(
        'MEGA did not create the folder.',
        step: 'create folder',
      );
    }
    await refreshNodes(force: true);
    final folder = resolvePath('${_pathOf(parent)}/$name');
    if (folder == null) {
      throw MegaException(
        'MEGA folder $name was not found after it was created.',
      );
    }
    return folder;
  }

  String _pathOf(MegaNode node) {
    final names = <String>[];
    MegaNode? current = node;
    while (current != null && current.kind != MegaNodeKind.root) {
      names.add(current.name);
      final parentHandle = current.parentHandle;
      current = parentHandle == null ? null : nodeByHandle(parentHandle);
    }
    return '/${names.reversed.join('/')}';
  }

  void _assertWritableFolder(String path) {
    final ok =
        path == '/Hotline/likes' ||
        path == '/Hotline/app' ||
        RegExp(r'^/Hotline/likes/[^/]+$').hasMatch(path);
    if (!ok) {
      throw MegaException('Hotline will not create $path.');
    }
  }

  void _assertWritableFile(String path) {
    final likes = RegExp(r'^/Hotline/likes/[^/]+/[^/]+\.likes\.json$');
    const appFiles = {
      '/Hotline/app/settings.json',
      '/Hotline/app/tags.json',
      '/Hotline/app/taste-profile.json',
      '/Hotline/app/taste-profile.md',
    };
    if (!appFiles.contains(path) && !likes.hasMatch(path)) {
      throw MegaException('Hotline will not write $path.');
    }
  }

  void _ensureLoggedIn() {
    if (!isLoggedIn) {
      throw MegaException('Sign in to MEGA first.');
    }
  }
}

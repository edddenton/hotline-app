import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_controller.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/splash/splash_store.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';

void main() {
  late FakeMega mega;
  late MegaClient client;
  late Directory temp;

  setUp(() async {
    mega = FakeMega();
    await mega.start();
    temp = await Directory.systemTemp.createTemp('hotline-dedupe');
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(mega.masterKey),
      ),
    );
    client = MegaClient(
      sessionStore: store,
      apiCall: mega.handle,
    );
    expect(await client.resumeSession(), isTrue);
  });

  tearDown(() async {
    await mega.stop();
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('filesNamed finds every same-name likes copy', () async {
    mega.addLikesCopy(
      year: '2027',
      name: 'Biawhite - Morning Photo Shoot.likes.json',
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10),
      },
    );
    mega.addLikesCopy(
      year: '2027',
      name: 'Biawhite - Morning Photo Shoot.likes.json',
      likes: {
        'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 11),
      },
    );
    await client.refreshNodes(force: true);

    final copies = await client.filesNamed(
      '/Hotline/likes/2027',
      'Biawhite - Morning Photo Shoot.likes.json',
    );
    expect(copies, hasLength(2));
  });

  test('dedupe moves every extra copy to the Rubbish Bin', () async {
    const name = 'Biawhite - Morning Photo Shoot.likes.json';
    mega.addLikesCopy(
      year: '2027',
      name: name,
      likes: {'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10)},
    );
    mega.addLikesCopy(
      year: '2027',
      name: name,
      likes: {'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 11)},
    );
    mega.addLikesCopy(
      year: '2027',
      name: name,
      likes: {'Studio/Model/Set/03': const PhotoLike(liked: true, ts: 12)},
    );
    await client.refreshNodes(force: true);
    final before = await client.filesNamed('/Hotline/likes/2027', name);
    expect(before, hasLength(3));

    await client.dedupeNamedFiles(
      folderPath: '/Hotline/likes/2027',
      name: name,
      keepHandle: before.first.handle,
    );

    final left = await client.filesNamed('/Hotline/likes/2027', name);
    expect(left, hasLength(1));
    expect(left.single.handle, before.first.handle);
    expect(mega.rubbishNames(), contains(name));
    expect(mega.rubbishNames().where((item) => item == name), hasLength(2));
    expect(mega.deletedHandles, isEmpty);
  });

  test('a failed rubbish move is reported and leaves the copies in place', () async {
    const name = 'Issue.likes.json';
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.failMoves = true;
    await client.refreshNodes(force: true);

    await expectLater(
      client.dedupeNamedFiles(folderPath: '/Hotline/likes/2027', name: name),
      throwsA(isA<MegaException>()),
    );
    expect(await client.filesNamed('/Hotline/likes/2027', name), hasLength(2));
    expect(mega.rubbishNames(), isEmpty);
  });

  test('opening an issue restores the union of duplicate likes and leaves one file', () async {
    const issue = 'Biawhite - Morning Photo Shoot';
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10)},
    );
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 11)},
    );
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: const {},
    );
    final likes = LikesController(
      client: client,
      directory: Directory('${temp.path}/likes'),
    );

    final loaded = await likes.load(
      year: '2027',
      issue: issue,
      shown: const ['Studio/Model/Set/01', 'Studio/Model/Set/02'],
    );

    expect(loaded.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(loaded.likes['Studio/Model/Set/02']!.liked, isTrue);
    final left = await client.filesNamed(
      '/Hotline/likes/2027',
      '$issue.likes.json',
    );
    expect(left, hasLength(1));
    final saved = LikesFile.fromJson(
      jsonMap(jsonDecode(await client.downloadTextFile(left.single)))!,
    );
    expect(saved.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(saved.likes['Studio/Model/Set/02']!.liked, isTrue);
  });

  test('heal collapses existing duplicates without dropping a like', () async {
    const issue = 'Alexdelaflor - Honey on the Hills';
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Honey/01': const PhotoLike(liked: true, ts: 4)},
    );
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Honey/02': const PhotoLike(liked: true, ts: 5)},
    );
    mega.addSettings({'title': 'Hotline', 'ts': 1});
    mega.addSettings({
      'title': 'Hotline',
      'ts': 2,
      'splash': {'year': '2027', 'issue': issue, 'photoId': 'Honey/01'},
    });
    final likes = LikesController(
      client: client,
      directory: Directory('${temp.path}/likes'),
    );

    await likes.healDuplicates();

    final left = await client.filesNamed(
      '/Hotline/likes/2027',
      '$issue.likes.json',
    );
    expect(left, hasLength(1));
    final saved = LikesFile.fromJson(
      jsonMap(jsonDecode(await client.downloadTextFile(left.single)))!,
    );
    expect(saved.likes['Honey/01']!.liked, isTrue);
    expect(saved.likes['Honey/02']!.liked, isTrue);

    final splash = SplashStore(
      client: client,
      directory: Directory('${temp.path}/splash'),
    );
    await splash.refreshFromMega();
    expect(await client.filesNamed('/Hotline/app', 'settings.json'), hasLength(1));
    final settings = jsonMap(
      jsonDecode(
        await client.downloadTextFile(
          (await client.filesNamed('/Hotline/app', 'settings.json')).single,
        ),
      ),
    );
    expect(settings?['splash'], isA<Map>());
  });

  test('the owner empty-list put reply still dedupes the older copies', () async {
    const name = 'Biawhite - Morning Photo Shoot.likes.json';
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.putReturnsEmptyList = true;
    await client.refreshNodes(force: true);

    await client.uploadTextFile(
      folderPath: '/Hotline/likes/2027',
      name: name,
      contents: '{"issue":"Biawhite - Morning Photo Shoot","year":"2027","shown":[],"likes":{}}',
    );

    expect(await client.filesNamed('/Hotline/likes/2027', name), hasLength(1));
    expect(mega.rubbishNames().where((item) => item == name), hasLength(2));
  });

  test('a put-nodes success code still dedupes the older copies', () async {
    const name = 'Issue.likes.json';
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.putReturnsSuccessCode = true;
    await client.refreshNodes(force: true);

    await client.uploadTextFile(
      folderPath: '/Hotline/likes/2027',
      name: name,
      contents: '{"issue":"Issue","year":"2027","shown":[],"likes":{}}',
    );

    expect(await client.filesNamed('/Hotline/likes/2027', name), hasLength(1));
    expect(mega.rubbishNames(), contains(name));
  });

  test('heal leaves one likes file per issue after empty-list puts', () async {
    for (final issue in const ['One', 'Two', 'Three', 'Four']) {
      mega.addLikesCopy(year: '2027', name: '$issue.likes.json', likes: const {});
      mega.addLikesCopy(year: '2027', name: '$issue.likes.json', likes: const {});
    }
    mega.putReturnsEmptyList = true;
    var fetches = 0;
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(mega.masterKey),
      ),
    );
    final counting = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'f') {
          fetches++;
        }
        return mega.handle(command);
      },
    );
    expect(await counting.resumeSession(), isTrue);
    fetches = 0;
    final likes = LikesController(
      client: counting,
      directory: Directory('${temp.path}/likes'),
    );
    await likes.healDuplicates();
    expect(fetches, 0);
    for (final issue in const ['One', 'Two', 'Three', 'Four']) {
      expect(
        await counting.filesNamed('/Hotline/likes/2027', '$issue.likes.json'),
        hasLength(1),
      );
    }
  });

  test('a second node refresh reuses the cached tree', () async {
    var fetches = 0;
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(mega.masterKey),
      ),
    );
    final counting = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'f') {
          fetches++;
        }
        return mega.handle(command);
      },
    );
    expect(await counting.resumeSession(), isTrue);
    await counting.refreshNodes();
    expect(fetches, 1);
  });

  test('a confirm abort is retried and then dedupes without another upload', () async {
    const name = 'Issue.likes.json';
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.addLikesCopy(year: '2027', name: name, likes: const {});
    mega.putReturnsEmptyList = true;
    mega.failFetchOnceAfterPut = true;
    await client.refreshNodes(force: true);
    final uploadsBefore = mega.uploadCount;

    await client.uploadTextFile(
      folderPath: '/Hotline/likes/2027',
      name: name,
      contents: '{"issue":"Issue","year":"2027","shown":[],"likes":{}}',
    );

    expect(mega.uploadCount, uploadsBefore + 1);
    expect(await client.filesNamed('/Hotline/likes/2027', name), hasLength(1));
    expect(mega.rubbishNames().where((item) => item == name), hasLength(2));
    expect(
      client.diagnosticsText.contains('rubbish move ok'),
      isTrue,
    );
  });

  test('heal skips a new upload when the newest copy already has the merged likes', () async {
    const issue = 'Issue';
    const likes = {'Studio/Model/Set/01': PhotoLike(liked: true, ts: 10)};
    mega.addLikesCopy(year: '2027', name: '$issue.likes.json', likes: likes);
    mega.addLikesCopy(year: '2027', name: '$issue.likes.json', likes: likes);
    mega.addLikesCopy(year: '2027', name: '$issue.likes.json', likes: likes);
    final controller = LikesController(
      client: client,
      directory: Directory('${temp.path}/likes'),
    );
    final uploadsBefore = mega.uploadCount;

    await controller.healDuplicates();

    expect(mega.uploadCount, uploadsBefore);
    expect(
      await client.filesNamed('/Hotline/likes/2027', '$issue.likes.json'),
      hasLength(1),
    );
    expect(mega.rubbishNames().where((item) => item == '$issue.likes.json'), hasLength(2));
  });

  test('a later refresh uses action packets instead of another full tree', () async {
    await client.refreshNodes(force: true);
    final fetches = mega.fullFetches;
    mega.addLikesCopy(
      year: '2027',
      name: 'Delta.likes.json',
      likes: const {},
    );

    await client.refreshNodes(force: true);

    expect(mega.fullFetches, fetches);
    expect(
      await client.filesNamed('/Hotline/likes/2027', 'Delta.likes.json'),
      hasLength(1),
    );
  });

  test('likes downloads are reused when the handle and size are unchanged', () async {
    const issue = 'Cached';
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 3)},
    );
    var downloads = 0;
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(mega.masterKey),
      ),
    );
    final counting = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'g') {
          downloads++;
        }
        return mega.handle(command);
      },
    );
    expect(await counting.resumeSession(), isTrue);
    final likes = LikesController(
      client: counting,
      directory: Directory('${temp.path}/likes-cache'),
    );
    await likes.load(year: '2027', issue: issue, shown: const []);
    final first = downloads;
    await likes.load(year: '2027', issue: issue, shown: const []);
    expect(first, 1);
    expect(downloads, 1);
  });

  test('a new like uploads the union of the server likes and the new like', () async {
    const issue = 'Lavish - Paisley';
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'A': const PhotoLike(liked: true, ts: 1)},
    );
    final likes = LikesController(
      client: client,
      directory: Directory('${temp.path}/likes-upload'),
    );
    final loaded = await likes.load(
      year: '2027',
      issue: issue,
      shown: const ['A', 'B'],
    );
    expect(loaded.likes['A']!.liked, isTrue);

    await likes.setLiked(
      current: loaded,
      photoId: 'B',
      liked: true,
      ts: 2,
    );
    await likes.flushPendingUploads();

    final copies = await client.filesNamed(
      '/Hotline/likes/2027',
      '$issue.likes.json',
    );
    expect(copies, hasLength(1));
    final saved = LikesFile.fromJson(
      jsonMap(jsonDecode(await client.downloadTextFile(copies.single)))!,
    );
    expect(saved.likes['A']!.liked, isTrue);
    expect(saved.likes['B']!.liked, isTrue);
  });

  test('an unreadable server copy is not replaced by an empty likes file', () async {
    const issue = 'Issue';
    mega.addLikesCopy(
      year: '2027',
      name: '$issue.likes.json',
      likes: {'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10)},
    );
    mega.corruptDownloads = true;
    final likes = LikesController(
      client: client,
      directory: Directory('${temp.path}/likes'),
    );

    final loaded = await likes.load(
      year: '2027',
      issue: issue,
      shown: const ['Studio/Model/Set/01'],
    );

    expect(loaded.likes, isEmpty);
    expect(
      await client.filesNamed('/Hotline/likes/2027', '$issue.likes.json'),
      hasLength(1),
    );
    expect(mega.uploadCount, 0);
  });
}

class FakeMega {
  final masterKey = Uint8List.fromList(List<int>.filled(16, 7));
  final nodes = <_FakeNode>[];
  final deletedHandles = <String>[];
  var failMoves = false;
  var corruptDownloads = false;
  var putReturnsSuccessCode = false;
  var putReturnsEmptyList = false;
  var failFetchOnceAfterPut = false;
  var failFetchesAfterPut = 0;
  var uploadCount = 0;
  var fullFetches = 0;
  var sn = 'sn0';
  var snIndex = 0;
  final packets = <_Packet>[];
  var _next = 1;
  HttpServer? _server;
  final _uploads = <String, Uint8List>{};

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server!.listen(_serve);
    final root = _add(type: 2, name: 'Cloud Drive', parent: null);
    _add(type: 3, name: 'Inbox', parent: null);
    _add(type: 4, name: 'Rubbish Bin', parent: '!', handle: 'trashbin');
    final hotline = _add(type: 1, name: 'Hotline', parent: root.handle);
    final likes = _add(type: 1, name: 'likes', parent: hotline.handle);
    _add(type: 1, name: '2027', parent: likes.handle);
    _add(type: 1, name: 'app', parent: hotline.handle);
  }

  Future<void> stop() async {
    await _server?.close(force: true);
  }

  List<String> rubbishNames() {
    return nodes
        .where((node) => node.parent == 'trashbin' && node.type == 0)
        .map((node) => node.name)
        .toList();
  }

  void addLikesCopy({
    required String year,
    required String name,
    required Map<String, PhotoLike> likes,
  }) {
    final folder = nodes.firstWhere(
      (node) => node.type == 1 && node.name == year,
    );
    final payload = LikesFile(
      issue: name.replaceAll('.likes.json', ''),
      year: year,
      shown: likes.keys.toList(),
      likes: likes,
    );
    _addFile(folder.handle, name, utf8.encode(jsonEncode(payload.toJson())));
  }

  void addSettings(Map<String, Object?> settings) {
    final folder = nodes.firstWhere(
      (node) => node.type == 1 && node.name == 'app',
    );
    _addFile(folder.handle, 'settings.json', utf8.encode(jsonEncode(settings)));
  }

  Future<dynamic> handle(Map<String, dynamic> command) async {
    switch (command['a']) {
      case 'ug':
        return {'u': 'abcdefghijk'};
      case 'f':
        fullFetches++;
        if (failFetchesAfterPut > 0) {
          failFetchesAfterPut--;
          throw const HttpException(
            'Software caused connection abort',
          );
        }
        return {'f': nodes.map(_encodeNode).toList(), 'sn': sn};
      case 'sc':
        final since = command['sn'];
        final start = _snIndex(since is String ? since : sn);
        final fresh = packets.where((packet) => packet.index > start).toList();
        if (fresh.isEmpty) {
          return {'w': 'https://example.invalid/wait', 'sn': sn};
        }
        return {
          'a': [for (final packet in fresh) packet.body],
          'sn': sn,
        };
      case 'u':
        uploadCount++;
        final token = 'up${_next++}';
        return {'p': 'http://127.0.0.1:${_server!.port}/upload/$token'};
      case 'p':
        final parent = command['t'] as String;
        final items = command['n'] as List;
        final created = <Map<String, Object?>>[];
        for (final item in items) {
          final map = item as Map;
          final token = map['h'] as String;
          final bytes = _uploads[token];
          if (bytes == null) {
            return -9;
          }
          final fileKey = aesEcbDecrypt(
            masterKey,
            megaBase64Decode(map['k'] as String),
          );
          final unpacked = unpackFileKey(fileKey);
          final attrs = unpackAttributes(
            decryptAttributes(
              megaBase64Decode(map['a'] as String),
              unpacked.aesKey,
            ),
          );
          final node = _FakeNode(
            handle: 'f${(_next++).toString().padLeft(7, '0')}',
            parent: parent,
            type: 0,
            name: attrs?['n'] as String? ?? 'file',
            ts: 1000 + _next,
            key: fileKey,
            bytes: bytes,
          );
          nodes.add(node);
          created.add({'h': node.handle});
          _record({
            'a': 't',
            't': {
              'f': [_encodeNode(node)],
            },
          });
        }
        if (failFetchOnceAfterPut) {
          failFetchesAfterPut = 1;
          failFetchOnceAfterPut = false;
        }
        if (putReturnsEmptyList) {
          return <Object>[];
        }
        if (putReturnsSuccessCode) {
          return 0;
        }
        return {'f': created};
      case 'g':
        final node = nodes.firstWhere((item) => item.handle == command['n']);
        return {
          'g': 'http://127.0.0.1:${_server!.port}/download/${node.handle}',
          's': node.bytes!.length,
        };
      case 'm':
        if (failMoves) {
          return -9;
        }
        final node = nodes.firstWhere((item) => item.handle == command['n']);
        node.parent = command['t'] as String;
        _record({'a': 'd', 'n': node.handle, 'm': 1});
        _record({
          'a': 't',
          't': {
            'f': [_encodeNode(node)],
          },
        });
        return 0;
      case 'd':
        deletedHandles.add(command['n'] as String);
        return -9;
      default:
        return -2;
    }
  }

  Future<void> _serve(HttpRequest request) async {
    final parts = request.uri.pathSegments;
    if (parts.length == 2 && parts.first == 'upload') {
      final bytes = await request.fold<List<int>>(<int>[], (all, chunk) {
        all.addAll(chunk);
        return all;
      });
      _uploads[parts[1]] = Uint8List.fromList(bytes);
      request.response.write(parts[1]);
      await request.response.close();
      return;
    }
    if (parts.length == 2 && parts.first == 'download') {
      final node = nodes.firstWhere((item) => item.handle == parts[1]);
      final bytes = corruptDownloads
          ? Uint8List.fromList(List<int>.filled(node.bytes!.length, 1))
          : node.bytes!;
      request.response.add(bytes);
      await request.response.close();
      return;
    }
    request.response.statusCode = 404;
    await request.response.close();
  }

  _FakeNode _add({
    required int type,
    required String name,
    required String? parent,
    String? handle,
  }) {
    final node = _FakeNode(
      handle: handle ?? 'h${(_next++).toString().padLeft(7, '0')}',
      parent: parent,
      type: type,
      name: name,
      ts: _next,
    );
    if (type == 1) {
      node.key = Uint8List.fromList(List<int>.generate(16, (i) => i + _next));
    }
    nodes.add(node);
    return node;
  }

  _FakeNode _addFile(
    String parent,
    String name,
    List<int> plain, {
    Uint8List? fileKey,
  }) {
    final aesKey = fileKey == null
        ? Uint8List.fromList(List<int>.generate(16, (i) => (i + _next) % 255))
        : unpackFileKey(fileKey).aesKey;
    final nonce = fileKey == null
        ? Uint8List.fromList(List<int>.generate(8, (i) => (i + 3 + _next) % 255))
        : unpackFileKey(fileKey).nonce;
    final mac = MegaMac(aesKey, nonce)..update(plain);
    final packed = fileKey ?? packFileKey(aesKey, nonce, mac.finish());
    final node = _FakeNode(
      handle: 'f${(_next++).toString().padLeft(7, '0')}',
      parent: parent,
      type: 0,
      name: name,
      ts: 1000 + _next,
      key: packed,
      bytes: ctrCrypt(aesKey, nonce, Uint8List.fromList(plain)),
    );
    nodes.add(node);
    _record({
      'a': 't',
      't': {
        'f': [_encodeNode(node)],
      },
    });
    return node;
  }

  int _snIndex(String value) {
    if (value == 'sn0') {
      return 0;
    }
    return int.tryParse(value.replaceFirst('sn', '')) ?? snIndex;
  }

  void _record(Map<String, Object?> body) {
    snIndex++;
    sn = 'sn$snIndex';
    packets.add(_Packet(index: snIndex, sn: sn, body: body));
  }

  Map<String, Object?> _encodeNode(_FakeNode node) {
    final encoded = <String, Object?>{
      'h': node.handle,
      'p': node.parent,
      't': node.type,
      'ts': node.ts,
    };
    if (node.type == 1) {
      encoded['k'] = 'abcdefghijk:${megaBase64Encode(aesEcbEncrypt(masterKey, node.key!))}';
      encoded['a'] = megaBase64Encode(encryptAttributes({'n': node.name}, node.key!));
    } else if (node.type == 0) {
      final unpacked = unpackFileKey(node.key!);
      encoded['k'] = 'abcdefghijk:${megaBase64Encode(aesEcbEncrypt(masterKey, node.key!))}';
      encoded['a'] = megaBase64Encode(
        encryptAttributes({'n': node.name}, unpacked.aesKey),
      );
      encoded['s'] = node.bytes!.length;
    }
    return encoded;
  }
}

class _Packet {
  _Packet({required this.index, required this.sn, required this.body});

  final int index;
  final String sn;
  final Map<String, Object?> body;
}

class _FakeNode {
  _FakeNode({
    required this.handle,
    required this.parent,
    required this.type,
    required this.name,
    required this.ts,
    this.key,
    this.bytes,
  });

  final String handle;
  String? parent;
  final int type;
  final String name;
  final int ts;
  Uint8List? key;
  Uint8List? bytes;
}

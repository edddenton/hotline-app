import 'dart:convert';
import 'dart:io';

import '../mega/mega_client.dart';
import '../mega/mega_models.dart';
import 'likes_file.dart';

class LikesController {
  LikesController({required this.client, required this.directory});

  final MegaClient client;
  final Directory directory;

  File _localFile(String year, String issue) =>
      File('${directory.path}/$year/$issue.likes.json');

  Future<LikesFile> load({
    required String year,
    required String issue,
    required List<String> shown,
  }) async {
    var local = await _readLocal(year, issue) ??
        LikesFile(issue: issue, year: year, shown: shown, likes: {});
    if (client.isLoggedIn) {
      try {
        final remote = await _readRemote(year, issue);
        if (remote != null) {
          local = mergeLikes(local, remote);
        }
        await _writeLocal(local);
        await _upload(local);
      } catch (_) {
        // Keep the local copy when MEGA cannot be reached.
      }
    }
    return local;
  }

  Future<LikesFile> setLiked({
    required LikesFile current,
    required String photoId,
    required bool liked,
    required int ts,
  }) async {
    final next = LikesFile(
      issue: current.issue,
      year: current.year,
      shown: current.shown,
      likes: {
        ...current.likes,
        photoId: PhotoLike(liked: liked, ts: ts),
      },
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      try {
        final remote = await _readRemote(next.year, next.issue);
        final merged = remote == null ? next : mergeLikes(remote, next);
        await _writeLocal(merged);
        await _upload(merged);
        return merged;
      } catch (_) {}
    }
    return next;
  }

  Future<LikesFile?> _readLocal(String year, String issue) async {
    final file = _localFile(year, issue);
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return LikesFile.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<void> _writeLocal(LikesFile likes) async {
    final file = _localFile(likes.year, likes.issue);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(likes.toJson()), flush: true);
  }

  Future<LikesFile?> _readRemote(String year, String issue) async {
    await client.refreshNodes();
    final folder = client.resolvePath('/Hotline/likes/$year');
    if (folder == null) {
      return null;
    }
    final name = '$issue.likes.json';
    MegaNode? newest;
    for (final node in await client.listFolder('/Hotline/likes/$year')) {
      if (node.isFile && node.name == name) {
        if (newest == null || node.createdAt.isAfter(newest.createdAt)) {
          newest = node;
        }
      }
    }
    if (newest == null) {
      return null;
    }
    final decoded = jsonDecode(await client.downloadTextFile(newest));
    if (decoded is Map<String, dynamic>) {
      return LikesFile.fromJson(decoded);
    }
    return null;
  }

  Future<void> _upload(LikesFile likes) {
    return client.uploadTextFile(
      folderPath: '/Hotline/likes/${likes.year}',
      name: '${likes.issue}.likes.json',
      contents: jsonEncode(likes.toJson()),
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../mega/mega_client.dart';
import 'likes_file.dart';

class LikesController {
  LikesController({required this.client, required this.directory});

  final MegaClient client;
  final Directory directory;

  Future<void> _chain = Future<void>.value();

  File _localFile(String year, String issue) =>
      File('${directory.path}/$year/$issue.likes.json');

  Future<T> _serialized<T>(Future<T> Function() action) {
    final previous = _chain;
    final gate = Completer<void>();
    _chain = gate.future;
    return previous.catchError((_) {}).then((_) => action()).whenComplete(() {
      if (!gate.isCompleted) {
        gate.complete();
      }
    });
  }

  Future<LikesFile?> readLocal(String year, String issue) =>
      _readLocal(year, issue);

  Future<LikesFile> load({
    required String year,
    required String issue,
    required List<String> shown,
  }) {
    return _serialized(() => _load(year: year, issue: issue, shown: shown));
  }

  Future<LikesFile> _load({
    required String year,
    required String issue,
    required List<String> shown,
  }) async {
    var local =
        await _readLocal(year, issue) ??
        LikesFile(issue: issue, year: year, shown: shown, likes: {});
    if (!client.isLoggedIn) {
      return local;
    }
    try {
      final remote = await _readRemote(year, issue);
      if (remote.merged != null) {
        local = mergeLikes(local, remote.merged!);
      }
      if (remote.complete) {
        await _writeLocal(local);
        await _uploadIfNeeded(local, remote);
      } else {
        debugPrint(
          'Hotline likes: kept local copy for $issue because ${remote.unread} MEGA copies could not be read.',
        );
        client.diagnostics.add(
          'likes read incomplete issue=$issue unread=${remote.unread}',
        );
      }
    } catch (error) {
      debugPrint('Hotline likes: MEGA sync failed for $issue: $error');
      client.diagnostics.add('likes sync failed issue=$issue error=$error');
    }
    return local;
  }

  Future<LikesFile> setLiked({
    required LikesFile current,
    required String photoId,
    required bool liked,
    required int ts,
  }) {
    return _serialized(() async {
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
      if (!client.isLoggedIn) {
        return next;
      }
      try {
        final remote = await _readRemote(next.year, next.issue);
        if (!remote.complete) {
          debugPrint(
            'Hotline likes: saved $photoId locally; MEGA copies were not all readable.',
          );
          return next;
        }
        final merged = remote.merged == null
            ? next
            : mergeLikes(remote.merged!, next);
        await _writeLocal(merged);
        await _uploadIfNeeded(merged, remote, force: true);
        return merged;
      } catch (error) {
        debugPrint('Hotline likes: could not sync $photoId: $error');
        client.diagnostics.add('likes save failed id=$photoId error=$error');
        return next;
      }
    });
  }

  /// Collapses every duplicate likes file on MEGA into one unioned copy.
  Future<void> healDuplicates() async {
    if (!client.isLoggedIn) {
      return;
    }
    await client.refreshNodes(force: true);
    final root = client.resolvePath('/Hotline/likes');
    if (root == null || !root.isFolder) {
      return;
    }
    final uploaded = <({String folder, String name, Set<String> before})>[];
    for (final yearNode in await client.listFolder('/Hotline/likes')) {
      if (!yearNode.isFolder || yearNode.name.isEmpty) {
        continue;
      }
      final names = <String>{};
      for (final node in await client.listFolder(
        '/Hotline/likes/${yearNode.name}',
      )) {
        if (node.isFile && node.name.endsWith('.likes.json')) {
          names.add(node.name);
        }
      }
      for (final name in names) {
        final issue = name.substring(0, name.length - '.likes.json'.length);
        try {
          final folder = '/Hotline/likes/${yearNode.name}';
          final before = (await client.filesNamed(folder, name))
              .map((node) => node.handle)
              .toSet();
          if (await _healIssue(yearNode.name, issue)) {
            uploaded.add((folder: folder, name: name, before: before));
          }
        } catch (error) {
          debugPrint('Hotline likes heal failed for $issue: $error');
          client.diagnostics.add('likes heal failed issue=$issue error=$error');
        }
      }
    }
    if (uploaded.isEmpty) {
      return;
    }
    await client.refreshNodes(force: true);
    for (final entry in uploaded) {
      try {
        await client.confirmAndDedupe(
          folderPath: entry.folder,
          name: entry.name,
          beforeHandles: entry.before,
          refresh: false,
          verify: false,
        );
      } catch (error) {
        debugPrint('Hotline likes dedupe failed for ${entry.name}: $error');
        client.diagnostics.add(
          'likes dedupe failed name=${entry.name} error=$error',
        );
      }
    }
    await client.refreshNodes(force: true);
    for (final entry in uploaded) {
      final left = await client.filesNamed(entry.folder, entry.name);
      client.diagnostics.add(
        'likes dedupe ${entry.name} copies=${left.length}',
      );
    }
  }

  Future<bool> _healIssue(String year, String issue) async {
    final remote = await _readRemote(year, issue, force: false);
    if (!remote.complete || remote.merged == null) {
      if (remote.copies > 0) {
        throw StateError(
          'Could not read every MEGA copy of $issue.likes.json.',
        );
      }
      return false;
    }
    final local = await _readLocal(year, issue);
    final merged = local == null
        ? remote.merged!
        : mergeLikes(local, remote.merged!);
    await _writeLocal(merged);
    if (remote.copies == 1 && _sameLikes(merged, remote.merged!)) {
      return false;
    }
    if (!remote.alreadyStored || !_sameLikes(merged, remote.merged!)) {
      await client.uploadTextFile(
        folderPath: '/Hotline/likes/$year',
        name: '$issue.likes.json',
        contents: jsonEncode(merged.toJson()),
        dedupe: false,
      );
    }
    return remote.copies != 1;
  }

  Future<LikesFile?> _readLocal(String year, String issue) async {
    final file = _localFile(year, issue);
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      final map = jsonMap(decoded);
      if (map != null) {
        return LikesFile.fromJson(map);
      }
    } catch (error) {
      debugPrint(
        'Hotline likes: local file for $issue could not be read: $error',
      );
    }
    return null;
  }

  Future<void> _writeLocal(LikesFile likes) async {
    final file = _localFile(likes.year, likes.issue);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(likes.toJson()), flush: true);
  }

  Future<_RemoteLikes> _readRemote(
    String year,
    String issue, {
    bool force = true,
  }) async {
    await client.refreshNodes(force: force);
    final folder = client.resolvePath('/Hotline/likes/$year');
    if (folder == null) {
      return const _RemoteLikes(copies: 0, unread: 0, complete: true);
    }
    final name = '$issue.likes.json';
    final copies = await client.filesNamed('/Hotline/likes/$year', name);
    LikesFile? merged;
    final parsedCopies = <LikesFile>[];
    var unread = 0;
    for (final node in copies) {
      try {
        final decoded = jsonDecode(await client.downloadTextFile(node));
        final map = jsonMap(decoded);
        if (map == null) {
          unread++;
          debugPrint(
            'Hotline likes: $name copy ${node.handle} was not a JSON object.',
          );
          continue;
        }
        final parsed = LikesFile.fromJson(map);
        parsedCopies.add(parsed);
        merged = merged == null ? parsed : mergeLikes(merged, parsed);
      } catch (error) {
        unread++;
        debugPrint(
          'Hotline likes: could not read $name copy ${node.handle}: $error',
        );
        client.diagnostics.add(
          'likes copy unreadable issue=$issue handle=${node.handle} error=$error',
        );
      }
    }
    return _RemoteLikes(
      copies: copies.length,
      unread: unread,
      complete: unread == 0,
      merged: merged,
      alreadyStored: merged != null &&
          parsedCopies.any((copy) => _sameLikes(copy, merged!)),
    );
  }

  Future<void> _uploadIfNeeded(
    LikesFile likes,
    _RemoteLikes remote, {
    bool force = false,
  }) async {
    if (!force &&
        remote.copies == 1 &&
        remote.merged != null &&
        _sameLikes(likes, remote.merged!)) {
      return;
    }
    await _upload(likes);
  }

  bool _sameLikes(LikesFile left, LikesFile right) {
    if (left.likes.length != right.likes.length) {
      return false;
    }
    for (final entry in left.likes.entries) {
      final other = right.likes[entry.key];
      if (other == null ||
          other.liked != entry.value.liked ||
          other.ts != entry.value.ts) {
        return false;
      }
    }
    return true;
  }

  Future<void> _upload(LikesFile likes) {
    return client.uploadTextFile(
      folderPath: '/Hotline/likes/${likes.year}',
      name: '${likes.issue}.likes.json',
      contents: jsonEncode(likes.toJson()),
    );
  }
}

class _RemoteLikes {
  const _RemoteLikes({
    required this.copies,
    required this.unread,
    required this.complete,
    this.merged,
    this.alreadyStored = false,
  });

  final int copies;
  final int unread;
  final bool complete;
  final LikesFile? merged;
  final bool alreadyStored;
}

Map<String, dynamic>? jsonMap(Object? decoded) {
  if (decoded is Map<String, dynamic>) {
    return decoded;
  }
  if (decoded is Map) {
    return decoded.map((key, value) => MapEntry(key.toString(), value));
  }
  return null;
}

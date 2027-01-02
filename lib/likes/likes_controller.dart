import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../mega/mega_client.dart';
import '../mega/mega_diagnostics.dart';
import '../mega/mega_models.dart';
import 'likes_file.dart';

class LikesController {
  LikesController({required this.client, required this.directory});

  final MegaClient client;
  final Directory directory;

  Future<void> _chain = Future<void>.value();
  Timer? _uploadTimer;
  final _pendingUploads = <String, LikesFile>{};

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
      client.diagnostics.add(
        'likes sync failed issue=$issue error=${redactMegaSecrets(error.toString())}',
      );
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
        photoId: _likedPhoto(current.likes[photoId], liked: liked, ts: ts),
      },
      callback: current.callback,
      lastCall: current.lastCall,
      blindPick: current.blindPick,
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      _pendingUploads['${next.year}/${next.issue}'] = next;
      _uploadTimer?.cancel();
      _uploadTimer = Timer(const Duration(seconds: 2), () {
        unawaited(flushPendingUploads());
      });
    }
    return next;
  }

  Future<LikesFile> noteCallback(LikesFile current) async {
    if (current.callback) {
      return current;
    }
    final next = LikesFile(
      issue: current.issue,
      year: current.year,
      shown: current.shown,
      likes: current.likes,
      callback: true,
      lastCall: current.lastCall,
      blindPick: current.blindPick,
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      _pendingUploads['${next.year}/${next.issue}'] = next;
      _uploadTimer?.cancel();
      _uploadTimer = Timer(const Duration(seconds: 2), () {
        unawaited(flushPendingUploads());
      });
    }
    return next;
  }

  Future<LikesFile> noteLastCall(LikesFile current) async {
    if (current.lastCall) {
      return current;
    }
    final next = LikesFile(
      issue: current.issue,
      year: current.year,
      shown: current.shown,
      likes: current.likes,
      callback: current.callback,
      lastCall: true,
      blindPick: current.blindPick,
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      _pendingUploads['${next.year}/${next.issue}'] = next;
      _uploadTimer?.cancel();
      _uploadTimer = Timer(const Duration(seconds: 2), () {
        unawaited(flushPendingUploads());
      });
    }
    return next;
  }

  Future<LikesFile> setTags({
    required LikesFile current,
    required String photoId,
    required Map<String, TagChoice> tags,
    required Map<String, TagChoice> negatives,
    required int ts,
  }) async {
    final previous = current.likes[photoId] ?? PhotoLike(liked: false, ts: ts);
    final positive = tags.values.any((tag) => tag.on);
    final next = LikesFile(
      issue: current.issue,
      year: current.year,
      shown: current.shown,
      callback: current.callback,
      lastCall: current.lastCall,
      blindPick: current.blindPick,
      likes: {
        ...current.likes,
        photoId: previous.copyWith(
          liked: previous.liked || positive,
          ts: positive && !previous.liked ? ts : previous.ts,
          tags: tags,
          negatives: negatives,
        ),
      },
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      _pendingUploads['${next.year}/${next.issue}'] = next;
      _uploadTimer?.cancel();
      _uploadTimer = Timer(const Duration(seconds: 2), () {
        unawaited(flushPendingUploads());
      });
    }
    return next;
  }

  Future<LikesFile> setBlindPick({
    required LikesFile current,
    required String photoId,
    required int rating,
    required int ts,
  }) async {
    if (rating < 1 || rating > 5 || photoId.isEmpty) {
      return current;
    }
    final next = LikesFile(
      issue: current.issue,
      year: current.year,
      shown: current.shown,
      likes: current.likes,
      callback: current.callback,
      lastCall: current.lastCall,
      blindPick: BlindPickRating(photoId: photoId, rating: rating, ts: ts),
    );
    await _writeLocal(next);
    if (client.isLoggedIn) {
      _pendingUploads['${next.year}/${next.issue}'] = next;
      _uploadTimer?.cancel();
      _uploadTimer = Timer(const Duration(seconds: 2), () {
        unawaited(flushPendingUploads());
      });
    }
    return next;
  }

  Map<String, TagChoice> _cleared(Map<String, TagChoice>? tags, int ts) {
    if (tags == null) {
      return const {};
    }
    return tags.map(
      (id, choice) => MapEntry(
        id,
        TagChoice(on: false, ts: ts, details: _cleared(choice.details, ts)),
      ),
    );
  }

  PhotoLike _likedPhoto(PhotoLike? previous, {required bool liked, required int ts}) {
    final keptNegatives = previous?.negatives ?? const <String, TagChoice>{};
    return PhotoLike(
      liked: liked,
      ts: ts,
      tags: liked ? (previous?.tags ?? const {}) : _cleared(previous?.tags, ts),
      negatives: keptNegatives,
    );
  }

  /// Uploads likes that were saved locally and not yet written to MEGA.
  Future<void> flushPendingUploads() async {
    _uploadTimer?.cancel();
    _uploadTimer = null;
    final pending = Map<String, LikesFile>.from(_pendingUploads);
    if (pending.isEmpty || !client.isLoggedIn) {
      return;
    }
    await client.holdWakeLock();
    try {
      for (final likes in pending.values) {
        try {
          await _serialized(() => _syncLiked(likes));
          _pendingUploads.remove('${likes.year}/${likes.issue}');
        } catch (error) {
          debugPrint('Hotline likes: could not sync ${likes.issue}: $error');
          client.diagnostics.add(
            'likes save failed issue=${likes.issue} error=${redactMegaSecrets(error.toString())}',
          );
        }
      }
    } finally {
      await client.releaseWakeLock();
    }
  }

  Future<void> _syncLiked(LikesFile next) async {
    final remote = await _readRemote(next.year, next.issue);
    if (!remote.complete) {
      debugPrint(
        'Hotline likes: saved ${next.issue} locally; MEGA copies were not all readable.',
      );
      throw StateError('MEGA likes copies were not all readable.');
    }
    final local = await _readLocal(next.year, next.issue) ?? next;
    final merged = remote.merged == null
        ? local
        : mergeLikes(remote.merged!, local);
    await _writeLocal(merged);
    final newest = remote.newest;
    if (remote.copies == 1 &&
        newest != null &&
        _sameLikes(merged, newest)) {
      client.diagnostics.add(
        'likes save skip upload issue=${next.issue} newest matches',
      );
      return;
    }
    await _upload(merged);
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
          await _healIssue(yearNode.name, issue);
        } catch (error) {
          debugPrint('Hotline likes heal failed for $issue: $error');
          client.diagnostics.add(
            'likes heal failed issue=$issue error=${redactMegaSecrets(error.toString())}',
          );
        }
      }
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
    final folder = '/Hotline/likes/$year';
    final name = '$issue.likes.json';
    final newest = remote.newest;
    if (newest != null && _sameLikes(merged, newest)) {
      client.diagnostics.add('likes heal skip upload issue=$issue newest matches');
      if (remote.copies > 1) {
        await client.confirmAndDedupe(folderPath: folder, name: name);
      }
      return remote.copies > 1;
    }
    await client.uploadTextFile(
      folderPath: folder,
      name: name,
      contents: jsonEncode(merged.toJson()),
    );
    return true;
  }

  Future<String> _downloadLikes(MegaNode node) async {
    final cache = File(
      '${directory.path}/remote-cache/${node.handle}-${node.size}.json',
    );
    if (await cache.exists()) {
      client.diagnostics.add(
        'likes cache hit handle=${node.handle} size=${node.size}',
      );
      return cache.readAsString();
    }
    final text = await client.downloadTextFile(node);
    await cache.parent.create(recursive: true);
    await cache.writeAsString(text, flush: true);
    return text;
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
    final newest = copies.isEmpty
        ? null
        : (copies.toList()
              ..sort((left, right) => right.createdAt.compareTo(left.createdAt)))
            .first;
    LikesFile? merged;
    LikesFile? newestParsed;
    final parsedCopies = <LikesFile>[];
    var unread = 0;
    for (final node in copies) {
      try {
        final decoded = jsonDecode(await _downloadLikes(node));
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
        if (newest != null && node.handle == newest.handle) {
          newestParsed = parsed;
        }
        merged = merged == null ? parsed : mergeLikes(merged, parsed);
      } catch (error) {
        unread++;
        debugPrint(
          'Hotline likes: could not read $name copy ${node.handle}: $error',
        );
        client.diagnostics.add(
          'likes copy unreadable issue=$issue handle=${node.handle} error=${redactMegaSecrets(error.toString())}',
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
      newestMatchesMerged: merged != null &&
          newestParsed != null &&
          _sameLikes(newestParsed, merged),
      newest: newestParsed,
    );
  }

  Future<void> _uploadIfNeeded(
    LikesFile likes,
    _RemoteLikes remote, {
    bool force = false,
  }) async {
    final newest = remote.newest ?? remote.merged;
    if (!force &&
        remote.copies == 1 &&
        newest != null &&
        _sameLikes(likes, newest)) {
      return;
    }
    if (newest != null && _sameLikes(likes, newest) && remote.copies == 1) {
      return;
    }
    await _upload(likes);
  }

  bool _sameLikes(LikesFile left, LikesFile right) {
    if (!_sameBlindPick(left.blindPick, right.blindPick)) {
      return false;
    }
    if (left.likes.length != right.likes.length) {
      return false;
    }
    for (final entry in left.likes.entries) {
      final other = right.likes[entry.key];
      if (other == null || !samePhotoLike(other, entry.value)) {
        return false;
      }
    }
    return true;
  }

  bool _sameBlindPick(BlindPickRating? left, BlindPickRating? right) {
    if (left == null || right == null) {
      return left == null && right == null;
    }
    return left.photoId == right.photoId &&
        left.rating == right.rating &&
        left.ts == right.ts;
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
    this.newestMatchesMerged = false,
    this.newest,
  });

  final int copies;
  final int unread;
  final bool complete;
  final LikesFile? merged;
  final bool alreadyStored;
  final bool newestMatchesMerged;
  final LikesFile? newest;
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

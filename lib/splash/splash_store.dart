import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../mega/mega_client.dart';
import '../reader/original_image.dart';

class SplashPointer {
  const SplashPointer({
    required this.year,
    required this.issue,
    required this.photoId,
  });

  final String year;
  final String issue;
  final String photoId;

  Map<String, String> toJson() => {
    'year': year,
    'issue': issue,
    'photoId': photoId,
  };
}

class SplashState {
  const SplashState({required this.title, this.image, this.pointer});

  final String title;
  final File? image;
  final SplashPointer? pointer;
}

class SplashStore {
  SplashStore({required this.client, required this.directory});

  final MegaClient client;
  final Directory directory;

  File get _imageFile => File('${directory.path}/splash.jpg');
  File get _metaFile => File('${directory.path}/splash.json');

  Future<SplashState> loadLocal() async {
    var title = 'Hotline';
    SplashPointer? pointer;
    if (await _metaFile.exists()) {
      try {
        final decoded = jsonDecode(await _metaFile.readAsString());
        if (decoded is Map) {
          title = decoded['title'] as String? ?? title;
          final splash = decoded['splash'];
          if (splash is Map &&
              splash['year'] is String &&
              splash['issue'] is String &&
              splash['photoId'] is String) {
            pointer = SplashPointer(
              year: splash['year'] as String,
              issue: splash['issue'] as String,
              photoId: splash['photoId'] as String,
            );
          }
        }
      } catch (_) {}
    }
    final image = await _imageFile.exists() ? _imageFile : null;
    return SplashState(title: title, image: image, pointer: pointer);
  }

  Future<void> refreshFromMega() async {
    if (!client.isLoggedIn) {
      return;
    }
    await client.refreshNodes(force: true);
    final folder = client.resolvePath('/Hotline/app');
    if (folder == null) {
      return;
    }
    final copies = await client.filesNamed('/Hotline/app', 'settings.json');
    if (copies.isEmpty) {
      return;
    }
    Map<String, dynamic>? winner;
    var winnerRank = -1;
    Map<String, dynamic>? splashFromCopies;
    var splashRank = -1;
    Map<String, dynamic>? newestMeta;
    DateTime? newestAt;
    var unread = 0;
    for (final node in copies) {
      try {
        final decoded = jsonDecode(await client.downloadTextFile(node));
        if (decoded is! Map) {
          unread++;
          continue;
        }
        final meta = decoded.map((key, value) => MapEntry(key.toString(), value));
        final rank = settingsRank(meta, node.createdAt);
        if (winner == null || rank >= winnerRank) {
          winner = meta;
          winnerRank = rank;
        }
        if (meta['splash'] is Map && rank >= splashRank) {
          splashFromCopies = meta;
          splashRank = rank;
        }
        if (newestAt == null || node.createdAt.isAfter(newestAt)) {
          newestAt = node.createdAt;
          newestMeta = meta;
        }
      } catch (error) {
        unread++;
        debugPrint('Hotline settings: could not read settings.json copy ${node.handle}: $error');
      }
    }
    if (winner == null) {
      return;
    }
    if (winner['splash'] == null && splashFromCopies != null) {
      winner = {...winner, 'splash': splashFromCopies['splash']};
    }
    await directory.create(recursive: true);
    final local = await loadLocal();
    if (winner['splash'] == null && local.pointer != null && local.image != null) {
      winner = {
        ...winner,
        'splash': local.pointer!.toJson(),
      };
    }
    await _metaFile.writeAsString(jsonEncode(winner), flush: true);
    if (copies.length > 1 && unread == 0 && client.isLoggedIn) {
      if (newestMeta != null && _sameSettings(newestMeta, winner)) {
        client.diagnostics.add('settings heal skip upload newest matches');
        await client.confirmAndDedupe(
          folderPath: '/Hotline/app',
          name: 'settings.json',
        );
      } else {
        await client.uploadTextFile(
          folderPath: '/Hotline/app',
          name: 'settings.json',
          contents: jsonEncode(winner),
        );
      }
    } else if (copies.length > 1) {
      debugPrint(
        'Hotline settings: left ${copies.length} settings.json copies because $unread could not be read.',
      );
    }
  }

  Future<void> setSplash({
    required String year,
    required String issue,
    required String photoId,
    required File issueFile,
  }) async {
    final bytes = await extractPhoto(issueFile, photoId);
    if (bytes == null) {
      throw StateError('Could not read the splash photo.');
    }
    await directory.create(recursive: true);
    await _imageFile.writeAsBytes(bytes, flush: true);
    final current = await loadLocal();
    final payload = {
      'title': current.title,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'splash': SplashPointer(year: year, issue: issue, photoId: photoId).toJson(),
    };
    await _metaFile.writeAsString(jsonEncode(payload), flush: true);
    if (client.isLoggedIn) {
      await client.uploadTextFile(
        folderPath: '/Hotline/app',
        name: 'settings.json',
        contents: jsonEncode(payload),
      );
    }
  }

  Future<void> cacheFromIssue(SplashPointer pointer, File issueFile) async {
    final bytes = await extractPhoto(issueFile, pointer.photoId);
    if (bytes == null) {
      return;
    }
    await directory.create(recursive: true);
    await _imageFile.writeAsBytes(bytes, flush: true);
  }

  Future<void> clearSplash() async {
    final current = await loadLocal();
    if (await _imageFile.exists()) {
      await _imageFile.delete();
    }
    final payload = {
      'title': current.title,
      'ts': DateTime.now().millisecondsSinceEpoch,
    };
    await directory.create(recursive: true);
    await _metaFile.writeAsString(jsonEncode(payload), flush: true);
    if (client.isLoggedIn) {
      await client.uploadTextFile(
        folderPath: '/Hotline/app',
        name: 'settings.json',
        contents: jsonEncode(payload),
      );
    }
  }
}

bool _sameSettings(Map<String, dynamic> left, Map<String, dynamic> right) {
  return jsonEncode(_sortedSettings(left)) == jsonEncode(_sortedSettings(right));
}

Object? _sortedSettings(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {for (final key in keys) key: _sortedSettings(value[key])};
  }
  if (value is List) {
    return [for (final item in value) _sortedSettings(item)];
  }
  return value;
}

/// Newer settings win. `ts` is preferred; MEGA mtime is the fallback.
int settingsRank(Map<String, dynamic> settings, DateTime mtime) {
  final ts = settings['ts'];
  if (ts is num) {
    return ts.toInt();
  }
  return mtime.millisecondsSinceEpoch;
}

Future<bool> issueAllowsSplash(File issueFile) async {
  final html = await issueFile.readAsString();
  return RegExp(r'var callback = true\s*;').hasMatch(html);
}

Future<Uint8List?> extractPhoto(File issueFile, String photoId) async {
  final html = await issueFile.readAsString();
  final pattern = RegExp(
    'data-photo-id="${RegExp.escape(photoId)}"[^>]*src="([^"]+)"|src="([^"]+)"[^>]*data-photo-id="${RegExp.escape(photoId)}"',
  );
  final match = pattern.firstMatch(html);
  final src = match?.group(1) ?? match?.group(2);
  if (src == null) {
    return null;
  }
  return loadOriginalImage(src, issueFile: issueFile);
}

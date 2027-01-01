import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../mega/mega_client.dart';
import '../mega/mega_models.dart';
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
    await client.refreshNodes();
    final folder = client.resolvePath('/Hotline/app');
    if (folder == null) {
      return;
    }
    MegaNode? newest;
    for (final node in await client.listFolder('/Hotline/app')) {
      if (node.isFile && node.name == 'settings.json') {
        if (newest == null || node.createdAt.isAfter(newest.createdAt)) {
          newest = node;
        }
      }
    }
    if (newest == null) {
      return;
    }
    final decoded = jsonDecode(await client.downloadTextFile(newest));
    if (decoded is! Map) {
      return;
    }
    await directory.create(recursive: true);
    await _metaFile.writeAsString(jsonEncode(decoded), flush: true);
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
    final payload = {'title': current.title};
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

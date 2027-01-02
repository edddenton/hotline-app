import 'dart:convert';
import 'dart:io';

import '../mega/mega_client.dart';
import 'likes_file.dart';
import 'tag_catalog.dart';
import 'taste_profile.dart';

class TagStore {
  TagStore({required this.client, required this.directory});

  final MegaClient client;
  final Directory directory;
  bool _catalogLogged = false;

  File get _tagsFile => File('${directory.path}/tags.json');
  File get _profileFile => File('${directory.path}/taste-profile.json');

  Future<TagCatalog> loadCatalog() async {
    if (client.isLoggedIn) {
      try {
        final copies = await client.filesNamed('/Hotline/app', 'tags.json');
        if (copies.isNotEmpty) {
          copies.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          final text = await client.downloadTextFile(copies.first);
          final catalog = TagCatalog.parse(text);
          await _tagsFile.parent.create(recursive: true);
          await _tagsFile.writeAsString(text, flush: true);
          _logCatalog('tags.json loaded copies=${copies.length} tags=${catalog.tags.length}');
          return catalog;
        }
        _logCatalog('tags.json missing, using built-in defaults');
      } catch (error) {
        _logCatalog('tags.json read failed, using fallback');
      }
    }
    if (await _tagsFile.exists()) {
      try {
        final catalog = TagCatalog.parse(await _tagsFile.readAsString());
        _logCatalog('tags.json local fallback tags=${catalog.tags.length}');
        return catalog;
      } catch (_) {
        _logCatalog('tags.json local copy unreadable, using built-in defaults');
      }
    }
    _logCatalog('tags.json using built-in defaults');
    return defaultTagCatalog;
  }

  void _logCatalog(String line) {
    if (_catalogLogged) {
      return;
    }
    _catalogLogged = true;
    client.diagnostics.add(line);
  }

  Future<TasteProfile?> loadLocalProfile() async {
    if (!await _profileFile.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await _profileFile.readAsString());
      if (decoded is! Map) {
        return null;
      }
      final map = decoded.map((key, value) => MapEntry(key.toString(), value));
      return TasteProfile(
        builtAt: (map['builtAt'] as num?)?.toInt() ?? 0,
        tags: _doubles(map['tags']),
        details: _doubles(map['details']),
        models: _doubles(map['models']),
        combos: const [],
        blindPicks: map['blindPicks'] is Map
            ? (map['blindPicks'] as Map).map(
                (key, value) => MapEntry(key.toString(), value as Object),
              )
            : const {},
      );
    } catch (_) {
      return null;
    }
  }

  Future<TasteProfile> rebuild({
    required Directory likesDirectory,
    String? splashPhotoId,
  }) async {
    final catalog = await loadCatalog();
    final files = <LikesFile>[];
    if (await likesDirectory.exists()) {
      await for (final entity in likesDirectory.list(recursive: true)) {
        if (entity is File && entity.path.endsWith('.likes.json')) {
          try {
            final decoded = jsonDecode(await entity.readAsString());
            if (decoded is Map) {
              files.add(
                LikesFile.fromJson(
                  decoded.map((key, value) => MapEntry(key.toString(), value)),
                ),
              );
            }
          } catch (_) {}
        }
      }
    }
    final profile = buildTasteProfile(
      files: files,
      catalog: catalog,
      splashPhotoId: splashPhotoId,
    );
    await _profileFile.parent.create(recursive: true);
    await _profileFile.writeAsString(encodeTasteProfile(profile), flush: true);
    if (client.isLoggedIn) {
      await client.uploadTextFile(
        folderPath: '/Hotline/app',
        name: 'taste-profile.json',
        contents: encodeTasteProfile(profile),
      );
      await client.uploadTextFile(
        folderPath: '/Hotline/app',
        name: 'taste-profile.md',
        contents: profile.toMarkdown(),
      );
    }
    return profile;
  }
}

Map<String, double> _doubles(Object? raw) {
  final out = <String, double>{};
  if (raw is Map) {
    raw.forEach((key, value) {
      if (value is num) {
        out[key.toString()] = value.toDouble();
      }
    });
  }
  return out;
}

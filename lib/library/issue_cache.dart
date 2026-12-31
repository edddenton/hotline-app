import 'dart:convert';
import 'dart:io';

class CacheEntry {
  CacheEntry({
    required this.handle,
    required this.fileName,
    required this.size,
    required this.relativePath,
  });

  final String handle;
  final String fileName;
  final int size;
  final String relativePath;

  Map<String, Object> toJson() => {
        'handle': handle,
        'fileName': fileName,
        'size': size,
        'relativePath': relativePath,
      };

  factory CacheEntry.fromJson(Map<String, dynamic> json) {
    return CacheEntry(
      handle: json['handle'] as String,
      fileName: json['fileName'] as String,
      size: json['size'] as int,
      relativePath: json['relativePath'] as String,
    );
  }
}

/// App-private cache for decrypted covers and issues.
class IssueCache {
  IssueCache(this.root);

  final Directory root;

  Directory get _issuesDir => Directory('${root.path}/issues');
  Directory get _coversDir => Directory('${root.path}/covers');
  Directory get _tmpDir => Directory('${root.path}/tmp');
  File get _indexFile => File('${root.path}/index.json');

  Future<void> ensureReady() async {
    await root.create(recursive: true);
    await _issuesDir.create(recursive: true);
    await _coversDir.create(recursive: true);
    await _tmpDir.create(recursive: true);
    await recover();
  }

  Future<Map<String, CacheEntry>> _readIndex() async {
    if (!await _indexFile.exists()) {
      return {};
    }
    try {
      final decoded = jsonDecode(await _indexFile.readAsString());
      if (decoded is! Map) {
        return {};
      }
      final entries = decoded['entries'];
      if (entries is! Map) {
        return {};
      }
      return entries.map((key, value) {
        final map = value is Map<String, dynamic>
            ? value
            : (value as Map).map((k, v) => MapEntry(k.toString(), v));
        return MapEntry(key.toString(), CacheEntry.fromJson(map));
      });
    } catch (_) {
      return {};
    }
  }

  Future<void> _writeIndex(Map<String, CacheEntry> entries) async {
    final payload = {
      'schemaVersion': 1,
      'entries': entries.map((key, value) => MapEntry(key, value.toJson())),
    };
    final tmp = File('${_indexFile.path}.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    if (await _indexFile.exists()) {
      await _indexFile.delete();
    }
    await tmp.rename(_indexFile.path);
  }

  String issueKey(String handle) => 'issue:$handle';
  String coverKey(String handle) => 'cover:$handle';

  Future<File?> lookupIssue(String handle, int size) async {
    final entries = await _readIndex();
    final entry = entries[issueKey(handle)];
    if (entry == null || entry.size != size) {
      return null;
    }
    final file = File('${root.path}/${entry.relativePath}');
    if (!await file.exists() || await file.length() != size) {
      return null;
    }
    return file;
  }

  Future<File?> lookupCover(String handle, int size) async {
    final entries = await _readIndex();
    final entry = entries[coverKey(handle)];
    if (entry == null || entry.size != size) {
      return null;
    }
    final file = File('${root.path}/${entry.relativePath}');
    if (!await file.exists() || await file.length() != size) {
      return null;
    }
    return file;
  }

  Future<File> createTempFile(String prefix) async {
    await _tmpDir.create(recursive: true);
    final name = '$prefix-${DateTime.now().microsecondsSinceEpoch}.part';
    return File('${_tmpDir.path}/$name');
  }

  Future<File> commitIssue({
    required String handle,
    required String fileName,
    required int size,
    required File tempFile,
  }) {
    return _commit(
      key: issueKey(handle),
      handle: handle,
      fileName: fileName,
      size: size,
      tempFile: tempFile,
      relativePath: 'issues/${_safeName(handle)}.html',
    );
  }

  Future<File> commitCover({
    required String handle,
    required String fileName,
    required int size,
    required File tempFile,
  }) {
    return _commit(
      key: coverKey(handle),
      handle: handle,
      fileName: fileName,
      size: size,
      tempFile: tempFile,
      relativePath: 'covers/${_safeName(handle)}.jpg',
    );
  }

  Future<File> _commit({
    required String key,
    required String handle,
    required String fileName,
    required int size,
    required File tempFile,
    required String relativePath,
  }) async {
    final dest = File('${root.path}/$relativePath');
    await dest.parent.create(recursive: true);
    if (await dest.exists()) {
      await dest.delete();
    }
    await tempFile.rename(dest.path);
    final entries = await _readIndex();
    entries[key] = CacheEntry(
      handle: handle,
      fileName: fileName,
      size: size,
      relativePath: relativePath,
    );
    await _writeIndex(entries);
    return dest;
  }

  Future<void> recover() async {
    if (await _tmpDir.exists()) {
      await for (final entity in _tmpDir.list()) {
        await entity.delete(recursive: true);
      }
    }
    final entries = await _readIndex();
    final stale = <String>[];
    for (final entry in entries.entries) {
      final file = File('${root.path}/${entry.value.relativePath}');
      if (!await file.exists()) {
        stale.add(entry.key);
      }
    }
    if (stale.isNotEmpty) {
      for (final key in stale) {
        entries.remove(key);
      }
      await _writeIndex(entries);
    }
  }

  Future<void> clear() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
    await ensureReady();
  }

  String _safeName(String handle) {
    return handle.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  }
}

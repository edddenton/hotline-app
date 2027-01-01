import 'dart:convert';
import 'dart:io';

class CacheEntry {
  CacheEntry({
    required this.handle,
    required this.fileName,
    required this.size,
    required this.relativePath,
    required this.lastOpenedMs,
  });

  final String handle;
  final String fileName;
  final int size;
  final String relativePath;
  final int lastOpenedMs;

  CacheEntry copyWith({int? lastOpenedMs}) {
    return CacheEntry(
      handle: handle,
      fileName: fileName,
      size: size,
      relativePath: relativePath,
      lastOpenedMs: lastOpenedMs ?? this.lastOpenedMs,
    );
  }

  Map<String, Object> toJson() => {
        'handle': handle,
        'fileName': fileName,
        'size': size,
        'relativePath': relativePath,
        'lastOpenedMs': lastOpenedMs,
      };

  factory CacheEntry.fromJson(Map<String, dynamic> json) {
    return CacheEntry(
      handle: json['handle'] as String,
      fileName: json['fileName'] as String,
      size: json['size'] as int,
      relativePath: json['relativePath'] as String,
      lastOpenedMs: (json['lastOpenedMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class CacheUsage {
  const CacheUsage({required this.bytes, required this.issueCount});

  final int bytes;
  final int issueCount;
}

/// A cached issue must start like an HTML document. Truncated downloads do not.
Future<bool> looksLikeIssueHtml(File file) async {
  if (!await file.exists() || await file.length() < 6) {
    return false;
  }
  final raf = await file.open();
  try {
    final bytes = await raf.read(64);
    final head = String.fromCharCodes(bytes).trimLeft().toLowerCase();
    return head.startsWith('<!doctype') || head.startsWith('<html');
  } finally {
    await raf.close();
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
    if (!await looksLikeIssueHtml(file)) {
      await file.delete();
      entries.remove(issueKey(handle));
      await _writeIndex(entries);
      return null;
    }
    return file;
  }

  Future<void> markIssueOpened(String handle, {DateTime? now}) async {
    final entries = await _readIndex();
    final key = issueKey(handle);
    final entry = entries[key];
    if (entry == null) {
      return;
    }
    entries[key] = entry.copyWith(
      lastOpenedMs: (now ?? DateTime.now()).millisecondsSinceEpoch,
    );
    await _writeIndex(entries);
  }

  Future<CacheUsage> usage() async {
    final entries = await _readIndex();
    var bytes = 0;
    var issueCount = 0;
    for (final entry in entries.entries) {
      final file = File('${root.path}/${entry.value.relativePath}');
      if (!await file.exists()) {
        continue;
      }
      bytes += await file.length();
      if (entry.key.startsWith('issue:')) {
        issueCount += 1;
      }
    }
    return CacheUsage(bytes: bytes, issueCount: issueCount);
  }

  /// Drops issues last opened more than [maxAge] ago, then removes the least
  /// recently opened issues until the cache is within [maxBytes].
  Future<void> enforcePolicy({
    required int maxBytes,
    Duration maxAge = const Duration(days: 7),
    DateTime? now,
    String? keepHandle,
  }) async {
    final clock = now ?? DateTime.now();
    final entries = await _readIndex();
    final expiredBefore = clock.subtract(maxAge).millisecondsSinceEpoch;
    final issueKeys = entries.keys.where((key) => key.startsWith('issue:')).toList();

    for (final key in issueKeys) {
      final entry = entries[key]!;
      final opened = entry.lastOpenedMs == 0
          ? clock.millisecondsSinceEpoch
          : entry.lastOpenedMs;
      if (opened < expiredBefore) {
        await _deleteEntry(entries, key);
      }
    }

    Future<int> totalBytes() async {
      var bytes = 0;
      for (final entry in entries.values) {
        final file = File('${root.path}/${entry.relativePath}');
        if (await file.exists()) {
          bytes += await file.length();
        }
      }
      return bytes;
    }

    var bytes = await totalBytes();
    final remaining = entries.entries
        .where((entry) => entry.key.startsWith('issue:'))
        .toList()
      ..sort((left, right) {
        final leftOpened = left.value.lastOpenedMs;
        final rightOpened = right.value.lastOpenedMs;
        return leftOpened.compareTo(rightOpened);
      });
    for (final entry in remaining) {
      if (bytes <= maxBytes) {
        break;
      }
      if (keepHandle != null && entry.value.handle == keepHandle) {
        continue;
      }
      final file = File('${root.path}/${entry.value.relativePath}');
      final size = await file.exists() ? await file.length() : 0;
      await _deleteEntry(entries, entry.key);
      bytes -= size;
    }
    await _writeIndex(entries);
  }

  Future<void> _deleteEntry(Map<String, CacheEntry> entries, String key) async {
    final entry = entries.remove(key);
    if (entry == null) {
      return;
    }
    final file = File('${root.path}/${entry.relativePath}');
    if (await file.exists()) {
      await file.delete();
    }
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
      lastOpenedMs: DateTime.now().millisecondsSinceEpoch,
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

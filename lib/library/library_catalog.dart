import 'dart:convert';
import 'dart:io';

import 'issue_matcher.dart';
import 'issue_sort.dart';

/// Last successful library listing, used when MEGA cannot be reached.
class LibraryCatalog {
  LibraryCatalog(this.file);

  final File file;

  Future<void> save(List<MagazineIssue> issues) async {
    await file.parent.create(recursive: true);
    final payload = {
      'issues': issues
          .map(
            (issue) => {
              'year': issue.year,
              'baseName': issue.baseName,
              'title': issue.title,
              'sortDate': issue.sortDate.toIso8601String(),
              'issue': _fileJson(issue.issue),
              if (issue.cover != null) 'cover': _fileJson(issue.cover!),
              if (issue.meta != null) 'meta': _fileJson(issue.meta!),
              if (issue.lastCall) 'lastCall': true,
              if (issue.blindPick.isNotEmpty) 'blindPick': issue.blindPick,
            },
          )
          .toList(),
    };
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmp.rename(file.path);
  }

  Future<List<MagazineIssue>> load() async {
    if (!await file.exists()) {
      return const [];
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map || decoded['issues'] is! List) {
        return const [];
      }
      final issues = <MagazineIssue>[];
      for (final raw in decoded['issues'] as List) {
        if (raw is! Map) {
          continue;
        }
        final issue = _fileFrom(raw['issue']);
        if (issue == null) {
          continue;
        }
        issues.add(
          MagazineIssue(
            baseName: raw['baseName'] as String? ?? issue.name,
            title: libraryLabel(
              baseName: raw['baseName'] as String? ?? issue.name,
              title: raw['title'] as String?,
            ),
            year: raw['year'] as String? ?? '',
            sortDate:
                DateTime.tryParse(raw['sortDate'] as String? ?? '') ??
                DateTime.fromMillisecondsSinceEpoch(0),
            issue: issue,
            cover: _fileFrom(raw['cover']),
            meta: _fileFrom(raw['meta']),
            lastCall: raw['lastCall'] == true,
            blindPick: raw['blindPick'] as String? ?? '',
          ),
        );
      }
      issues.sort(compareIssues);
      return issues;
    } catch (_) {
      return const [];
    }
  }

  Map<String, Object?> _fileJson(RemoteFile file) => {
    'handle': file.handle,
    'name': file.name,
    'size': file.size,
    'createdAt': file.createdAt?.toIso8601String(),
  };

  RemoteFile? _fileFrom(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final handle = raw['handle'];
    final name = raw['name'];
    final size = raw['size'];
    if (handle is! String || name is! String || size is! num) {
      return null;
    }
    return RemoteFile(
      handle: handle,
      name: name,
      size: size.toInt(),
      createdAt: DateTime.tryParse(raw['createdAt'] as String? ?? ''),
    );
  }
}

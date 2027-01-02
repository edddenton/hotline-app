import 'issue_sort.dart';

class RemoteFile {
  const RemoteFile({
    required this.handle,
    required this.name,
    required this.size,
    this.createdAt,
  });

  final String handle;
  final String name;
  final int size;
  final DateTime? createdAt;
}

class MagazineIssue {
  const MagazineIssue({
    required this.baseName,
    required this.title,
    required this.issue,
    required this.year,
    required this.sortDate,
    this.cover,
    this.meta,
    this.lastCall = false,
    this.blindPick = '',
  });

  final String baseName;
  final String title;
  final RemoteFile issue;
  final RemoteFile? cover;
  final RemoteFile? meta;
  final String year;
  final DateTime sortDate;
  final bool lastCall;
  final String blindPick;

  MagazineIssue copyWith({
    String? title,
    DateTime? sortDate,
    bool? lastCall,
    String? blindPick,
  }) {
    return MagazineIssue(
      baseName: baseName,
      title: title ?? this.title,
      issue: issue,
      cover: cover,
      meta: meta,
      year: year,
      sortDate: sortDate ?? this.sortDate,
      lastCall: lastCall ?? this.lastCall,
      blindPick: blindPick ?? this.blindPick,
    );
  }
}

/// Pair `Name.html` with `Name.cover.jpg` by shared base name.
List<MagazineIssue> matchIssues(
  Iterable<RemoteFile> files, {
  String year = '',
}) {
  final issues = <String, RemoteFile>{};
  final covers = <String, RemoteFile>{};
  final metas = <String, RemoteFile>{};

  for (final file in files) {
    final lower = file.name.toLowerCase();
    if (lower.endsWith('.html')) {
      final base = file.name.substring(0, file.name.length - 5);
      issues[base] = file;
    } else if (lower.endsWith('.cover.jpg')) {
      final base = file.name.substring(0, file.name.length - '.cover.jpg'.length);
      covers[base] = file;
    } else if (lower.endsWith('.meta.json')) {
      final base = file.name.substring(0, file.name.length - '.meta.json'.length);
      metas[base] = file;
    }
  }

  final matched = issues.entries.map((entry) {
    final fileDate =
        entry.value.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return MagazineIssue(
      baseName: entry.key,
      title: entry.key,
      issue: entry.value,
      cover: covers[entry.key],
      meta: metas[entry.key],
      year: year,
      sortDate: issueSortDate(name: entry.key, fileDate: fileDate),
    );
  }).toList();

  matched.sort(compareIssues);
  return matched;
}

int compareIssues(MagazineIssue left, MagazineIssue right) {
  final yearOrder = compareYearNames(left.year, right.year);
  if (yearOrder != 0) {
    return yearOrder;
  }
  final dateOrder = right.sortDate.compareTo(left.sortDate);
  if (dateOrder != 0) {
    return dateOrder;
  }
  return left.title.toLowerCase().compareTo(right.title.toLowerCase());
}

List<String> sortedYearNames(Iterable<String> years) {
  final sorted = years.toList()..sort(compareYearNames);
  return sorted;
}

class RemoteFile {
  const RemoteFile({
    required this.handle,
    required this.name,
    required this.size,
  });

  final String handle;
  final String name;
  final int size;
}

class MagazineIssue {
  const MagazineIssue({
    required this.baseName,
    required this.title,
    required this.issue,
    this.cover,
  });

  final String baseName;
  final String title;
  final RemoteFile issue;
  final RemoteFile? cover;
}

/// Pair `Name.html` with `Name.cover.jpg` by shared base name.
List<MagazineIssue> matchIssues(Iterable<RemoteFile> files) {
  final issues = <String, RemoteFile>{};
  final covers = <String, RemoteFile>{};

  for (final file in files) {
    final lower = file.name.toLowerCase();
    if (lower.endsWith('.html')) {
      final base = file.name.substring(0, file.name.length - 5);
      issues[base] = file;
    } else if (lower.endsWith('.cover.jpg')) {
      final base = file.name.substring(0, file.name.length - '.cover.jpg'.length);
      covers[base] = file;
    }
  }

  final matched = issues.entries.map((entry) {
    return MagazineIssue(
      baseName: entry.key,
      title: entry.key,
      issue: entry.value,
      cover: covers[entry.key],
    );
  }).toList();

  matched.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
  return matched;
}

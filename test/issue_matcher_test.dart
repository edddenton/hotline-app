import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/library/issue_matcher.dart';

void main() {
  test('pairs an issue with its cover by shared base name', () {
    final issues = matchIssues(const [
      RemoteFile(handle: 'issue1', name: 'Brypunky - A Coffee Lover.html', size: 19),
      RemoteFile(handle: 'cover1', name: 'Brypunky - A Coffee Lover.cover.jpg', size: 4),
    ]);

    expect(issues, hasLength(1));
    expect(issues.single.baseName, 'Brypunky - A Coffee Lover');
    expect(issues.single.issue.handle, 'issue1');
    expect(issues.single.cover?.handle, 'cover1');
  });

  test('keeps an issue when the cover is missing', () {
    final issues = matchIssues(const [
      RemoteFile(handle: 'issue1', name: 'Solo.html', size: 10),
    ]);

    expect(issues.single.cover, isNull);
  });

  test('ignores unrelated files and matches case-insensitively', () {
    final issues = matchIssues(const [
      RemoteFile(handle: 'issue1', name: 'Night Set.HTML', size: 10),
      RemoteFile(handle: 'cover1', name: 'Night Set.cover.jpg', size: 3),
      RemoteFile(handle: 'other', name: 'notes.txt', size: 1),
    ]);

    expect(issues, hasLength(1));
    expect(issues.single.cover?.handle, 'cover1');
  });

  test('pairs an issue with its meta sidecar by shared base name', () {
    final issues = matchIssues(const [
      RemoteFile(handle: 'issue1', name: 'Night Set.html', size: 10),
      RemoteFile(handle: 'meta1', name: 'Night Set.meta.json', size: 1),
    ]);

    expect(issues.single.meta?.handle, 'meta1');
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/library/issue_cache.dart';

void main() {
  late Directory temp;
  late IssueCache cache;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('hotline-cache-');
    cache = IssueCache(temp);
    await cache.ensureReady();
  });

  tearDown(() async {
    if (await temp.exists()) {
      await temp.delete(recursive: true);
    }
  });

  test('returns a cached issue only when handle and size match', () async {
    final part = await cache.createTempFile('issue');
    await part.writeAsBytes(List<int>.filled(8, 7));
    await cache.commitIssue(
      handle: 'abc123',
      fileName: 'Issue.html',
      size: 8,
      tempFile: part,
    );

    expect(await cache.lookupIssue('abc123', 8), isNotNull);
    expect(await cache.lookupIssue('abc123', 9), isNull);
    expect(await cache.lookupIssue('other', 8), isNull);
  });

  test('recover deletes leftover partial downloads', () async {
    final part = await cache.createTempFile('issue');
    await part.writeAsBytes(const [1, 2, 3]);
    expect(await part.exists(), isTrue);

    await cache.recover();
    expect(await part.exists(), isFalse);
  });

  test('clear removes cached files', () async {
    final part = await cache.createTempFile('cover');
    await part.writeAsBytes(const [9, 9, 9]);
    await cache.commitCover(
      handle: 'cover1',
      fileName: 'Issue.cover.jpg',
      size: 3,
      tempFile: part,
    );

    await cache.clear();
    expect(await cache.lookupCover('cover1', 3), isNull);
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/library/issue_cache.dart';
import 'package:hotline/library/issue_matcher.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/splash/splash_store.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/updates/update_checker.dart';

void main() {
  test('a corrupt cached issue is rejected so it can be downloaded again', () async {
    final temp = await Directory.systemTemp.createTemp('hotline-corrupt-');
    final cache = IssueCache(temp);
    await cache.ensureReady();
    final part = await cache.createTempFile('issue');
    await part.writeAsString('not html');
    await cache.commitIssue(
      handle: 'bad',
      fileName: 'Bad.html',
      size: 8,
      tempFile: part,
    );

    expect(await cache.lookupIssue('bad', 8), isNull);
    await temp.delete(recursive: true);
  });

  test('the cache cap keeps the issue that was just downloaded', () async {
    final temp = await Directory.systemTemp.createTemp('hotline-cap-');
    final cache = IssueCache(temp);
    await cache.ensureReady();

    Future<void> store(String handle) async {
      final part = await cache.createTempFile('issue');
      await part.writeAsString('<html>$handle');
      await cache.commitIssue(
        handle: handle,
        fileName: '$handle.html',
        size: 6 + handle.length,
        tempFile: part,
      );
    }

    await store('older');
    await cache.markIssueOpened('older', now: DateTime.utc(2027, 1, 1));
    await store('fresh');
    await cache.enforcePolicy(
      maxBytes: 1,
      now: DateTime.utc(2027, 1, 2),
      keepHandle: 'fresh',
    );

    expect(await cache.lookupIssue('older', 11), isNull);
    expect(await cache.lookupIssue('fresh', 11), isNotNull);
    await temp.delete(recursive: true);
  });

  test('offline likes stay local and merge with a newer server copy', () {
    final local = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 30),
      },
    );
    final server = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01', 'Studio/Model/Set/02'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: false, ts: 10),
        'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 20),
      },
    );

    final merged = mergeLikes(server, local);
    expect(merged.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(merged.likes['Studio/Model/Set/02']!.liked, isTrue);
  });

  test('an expired MEGA session is a definitive auth rejection', () {
    expect(
      isDefinitiveAuthRejection(MegaException('expired', code: -15)),
      isTrue,
    );
    expect(
      isDefinitiveAuthRejection(MegaException('again', code: -3)),
      isFalse,
    );
  });

  test('the splash image stays when its source issue is gone', () async {
    final dir = await Directory.systemTemp.createTemp('hotline-splash-keep-');
    final splashDir = Directory('${dir.path}/splash');
    await splashDir.create(recursive: true);
    await File('${splashDir.path}/splash.jpg').writeAsBytes(const [1, 2, 3]);
    await File('${splashDir.path}/splash.json').writeAsString(
      '{"title":"Hotline","splash":{"year":"2027","issue":"Gone","photoId":"A/B/C/01"}}',
    );
    final store = SplashStore(client: MegaClient(), directory: splashDir);
    final state = await store.loadLocal();
    expect(state.image, isNotNull);
    expect(await state.image!.exists(), isTrue);
    await dir.delete(recursive: true);
  });

  test('an empty issue folder matches no issues', () {
    expect(matchIssues(const []), isEmpty);
  });

  test('Windows updates prefer the installer over the portable zip', () {
    const release = AppRelease(
      tag: 'v0.5.0',
      notes: '',
      zipUrl: 'https://example.test/hotline-windows.zip',
      setupUrl: 'https://example.test/hotline-setup.exe',
    );
    expect(release.windowsDownloadUrl, 'https://example.test/hotline-setup.exe');
  });
}

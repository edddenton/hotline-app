import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/likes/last_call.dart';
import 'package:hotline/splash/splash_store.dart';

void main() {
  test('merges every same-name likes copy and keeps the newest photo state', () {
    final copies = [
      LikesFile(
        issue: 'Issue',
        year: '2027',
        shown: const ['Studio/Model/Set/01'],
        likes: {
          'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10),
        },
      ),
      LikesFile(
        issue: 'Issue',
        year: '2027',
        shown: const ['Studio/Model/Set/02'],
        likes: {
          'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 11),
        },
      ),
      LikesFile(
        issue: 'Issue',
        year: '2027',
        shown: const ['Studio/Model/Set/01'],
        likes: {
          'Studio/Model/Set/01': const PhotoLike(liked: false, ts: 20),
        },
      ),
    ];

    final merged = copies.reduce(mergeLikes);
    expect(merged.shown, containsAll(['Studio/Model/Set/01', 'Studio/Model/Set/02']));
    expect(merged.likes['Studio/Model/Set/01']!.liked, isFalse);
    expect(merged.likes['Studio/Model/Set/02']!.liked, isTrue);
  });

  test('settings copies prefer the newest timestamp, then MEGA mtime', () {
    final older = settingsRank({'ts': 10}, DateTime.utc(2027, 1, 2));
    final newer = settingsRank({'ts': 20}, DateTime.utc(2027, 1, 1));
    expect(newer, greaterThan(older));
    expect(
      settingsRank(const {}, DateTime.utc(2027, 1, 3)),
      DateTime.utc(2027, 1, 3).millisecondsSinceEpoch,
    );
  });

  test('splash is allowed only when the issue marks itself Callback', () async {
    final dir = await Directory.systemTemp.createTemp('hotline-callback');
    final callback = File('${dir.path}/callback.html');
    final weekday = File('${dir.path}/weekday.html');
    await callback.writeAsString('<script>var callback = true;</script>');
    await weekday.writeAsString('<script>var callback = false;</script>');

    expect(await issueAllowsSplash(callback), isTrue);
    expect(await issueAllowsSplash(weekday), isFalse);
    await dir.delete(recursive: true);
  });

  test('a Last Call is detected from the HTML marker, sidecar, or name', () async {
    final dir = await Directory.systemTemp.createTemp('hotline-last-call');
    final marked = File('${dir.path}/marked.html');
    final named = File('${dir.path}/named.html');
    final plain = File('${dir.path}/plain.html');
    await marked.writeAsString('<script>var lastCall = true;</script>');
    await named.writeAsString('<script>var lastCall = false;</script>');
    await plain.writeAsString('<script>var callback = false;</script>');
    await File('${dir.path}/named.meta.json').writeAsString('{"lastCall": true}');

    expect(await issueIsLastCall(marked), isTrue);
    expect(await issueIsLastCall(named), isTrue);
    expect(
      await issueIsLastCall(plain, title: 'Hotline - Last Call', fileName: 'Best Of'),
      isTrue,
    );
    expect(await issueIsLastCall(plain, fileName: 'Paisley - Morning'), isFalse);
    expect(await issueAllowsSplash(marked), isFalse);
    await dir.delete(recursive: true);
  });
}

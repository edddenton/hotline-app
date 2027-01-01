import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/likes/likes_open.dart';

void main() {
  test('saved hearts are painted before the MEGA likes load finishes', () async {
    final remote = Completer<LikesFile>();
    final applied = <LikesFile>[];
    final local = LikesFile(
      issue: 'Biawhite - Morning Photo Shoot',
      year: '2027',
      shown: const ['SG/Biawhite/Morning Photo Shoot/02'],
      likes: {
        'SG/Biawhite/Morning Photo Shoot/02': const PhotoLike(liked: true, ts: 4),
        'SG/Biawhite/Morning Photo Shoot/03': const PhotoLike(liked: true, ts: 5),
        'SG/Biawhite/Morning Photo Shoot/07': const PhotoLike(liked: true, ts: 6),
      },
    );

    final opened = openIssueLikes(
      readLocal: () async => local,
      loadRemote: () => remote.future,
      apply: applied.add,
      empty: LikesFile(
        issue: local.issue,
        year: local.year,
        shown: local.shown,
        likes: {},
      ),
    );

    await Future<void>.delayed(Duration.zero);
    expect(applied, isNotEmpty, reason: 'hearts stayed empty while MEGA was still loading');
    expect(applied.first.likes.keys, containsAll(local.likes.keys));

    remote.complete(local);
    final result = await opened;
    expect(result.likes, hasLength(3));
    expect(applied.last.likes.values.where((like) => like.liked), hasLength(3));
  });
}

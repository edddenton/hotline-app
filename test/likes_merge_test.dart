import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/mega/mega_crypto.dart';

void main() {
  test('merges likes from two devices without dropping either heart', () {
    final phone = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10),
      },
    );
    final pc = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01', 'Studio/Model/Set/02'],
      likes: {
        'Studio/Model/Set/02': const PhotoLike(liked: true, ts: 11),
      },
    );

    final merged = mergeLikes(phone, pc);
    expect(merged.shown, containsAll(['Studio/Model/Set/01', 'Studio/Model/Set/02']));
    expect(merged.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(merged.likes['Studio/Model/Set/02']!.liked, isTrue);
  });

  test('a newer unlike wins over an older like', () {
    final older = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: true, ts: 10),
      },
    );
    final newer = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: false, ts: 20),
      },
    );

    expect(mergeLikes(older, newer).likes['Studio/Model/Set/01']!.liked, isFalse);
    expect(mergeLikes(newer, older).likes['Studio/Model/Set/01']!.liked, isFalse);
  });

  test('packed MEGA file keys round-trip through unpack', () {
    final raw = packFileKey(
      Uint8List.fromList(List<int>.filled(16, 3)),
      Uint8List.fromList(List<int>.filled(8, 4)),
      Uint8List.fromList(List<int>.filled(8, 5)),
    );
    final unpacked = unpackFileKey(raw);
    expect(unpacked.nonce, List<int>.filled(8, 4));
    expect(unpacked.metaMac, List<int>.filled(8, 5));
  });
}

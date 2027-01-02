import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_file.dart';
import 'package:hotline/likes/tag_catalog.dart';
import 'package:hotline/likes/taste_profile.dart';

void main() {
  test('a 1.0 likes file without tags still loads', () {
    final file = LikesFile.fromJson({
      'issue': 'Issue',
      'year': '2027',
      'shown': ['Studio/Model/Set/01'],
      'likes': {
        'Studio/Model/Set/01': {'liked': true, 'ts': 10},
      },
    });
    expect(file.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(file.likes['Studio/Model/Set/01']!.tags, isEmpty);
  });

  test('tag merges keep the newer choice from each device', () {
    final phone = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': PhotoLike(
          liked: true,
          ts: 10,
          tags: {'pose': const TagChoice(on: true, ts: 11)},
        ),
      },
    );
    final pc = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': PhotoLike(
          liked: true,
          ts: 12,
          tags: {'feet': const TagChoice(on: true, ts: 13)},
          negatives: {'bad-lighting': const TagChoice(on: true, ts: 14)},
        ),
      },
    );
    final merged = mergeLikes(phone, pc);
    final photo = merged.likes['Studio/Model/Set/01']!;
    expect(photo.liked, isTrue);
    expect(photo.tags['pose']!.on, isTrue);
    expect(photo.tags['feet']!.on, isTrue);
    expect(photo.negatives['bad-lighting']!.on, isTrue);
  });

  test('a tagged Callback like outweighs a plain weekday like', () {
    final weekday = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const ['Studio/Ada/Set/01'],
      likes: {
        'Studio/Ada/Set/01': const PhotoLike(liked: true, ts: 1000),
      },
    );
    final callback = LikesFile(
      issue: 'Call',
      year: '2027',
      shown: const ['Studio/Bea/Set/01'],
      callback: true,
      likes: {
        'Studio/Bea/Set/01': PhotoLike(
          liked: true,
          ts: 1000,
          tags: {'pose': const TagChoice(on: true, ts: 1000)},
        ),
      },
    );
    final profile = buildTasteProfile(
      files: [weekday, callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Bea']!, greaterThan(profile.models['Ada']!));
    expect(profile.tags['pose']!, greaterThan(0));
  });

  test('an unlike clears older positive tags and keeps negative tags', () {
    final liked = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': PhotoLike(
          liked: true,
          ts: 10,
          tags: {'pose': const TagChoice(on: true, ts: 11)},
          negatives: {'bad-lighting': const TagChoice(on: true, ts: 12)},
        ),
      },
    );
    final unliked = LikesFile(
      issue: 'Issue',
      year: '2027',
      shown: const ['Studio/Model/Set/01'],
      likes: {
        'Studio/Model/Set/01': const PhotoLike(liked: false, ts: 20),
      },
    );
    final photo = mergeLikes(liked, unliked).likes['Studio/Model/Set/01']!;
    expect(photo.liked, isFalse);
    expect(photo.tags['pose']!.on, isFalse);
    expect(photo.negatives['bad-lighting']!.on, isTrue);
  });

  test('positive tags without a like are treated as liked', () {
    final file = LikesFile.fromJson({
      'issue': 'Issue',
      'year': '2027',
      'shown': ['Studio/Model/Set/01'],
      'likes': {
        'Studio/Model/Set/01': {
          'liked': false,
          'ts': 10,
          'tags': {
            'pose': {'on': true, 'ts': 11},
          },
        },
      },
    });
    expect(file.likes['Studio/Model/Set/01']!.liked, isTrue);
    expect(file.likes['Studio/Model/Set/01']!.tags['pose']!.on, isTrue);
  });

  test('default catalog marks lighting as quality', () {
    final lighting = defaultTagCatalog.tags.firstWhere((tag) => tag.id == 'bad-lighting');
    expect(lighting.kind, 'quality');
    expect(defaultTagCatalog.positive, hasLength(8));
  });
}

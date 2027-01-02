import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/callback_cap.dart';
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

  test('a re-liked Last Call repeat adds nothing to the taste profile', () {
    const photo = 'Studio/Ada/Set/01';
    final earlier = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final lastCall = LikesFile(
      issue: 'Last Call',
      year: '2027',
      shown: const [photo],
      lastCall: true,
      likes: {
        photo: PhotoLike(
          liked: true,
          ts: 1000,
          tags: {'pose': const TagChoice(on: true, ts: 1000)},
        ),
      },
    );
    final profile = buildTasteProfile(
      files: [earlier, lastCall],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.tags['pose'], isNull);
    expect(profile.models['Ada'], 1);
    expect(profile.combos, isEmpty);
  });

  test('a skipped Last Call repeat adds no pass penalty', () {
    const photo = 'Studio/Ada/Set/01';
    final earlier = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final lastCall = LikesFile(
      issue: 'Last Call',
      year: '2027',
      shown: const [photo],
      lastCall: true,
      likes: const {},
    );
    final profile = buildTasteProfile(
      files: [earlier, lastCall],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Ada'], 1);
  });

  test('a new photo in a Last Call counts at weight 1', () {
    const photo = 'Studio/Bea/Best/01';
    final lastCall = LikesFile(
      issue: 'Last Call',
      year: '2027',
      shown: const [photo],
      lastCall: true,
      callback: true,
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final profile = buildTasteProfile(
      files: [lastCall],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Bea'], 1);
  });

  test('a negative tag on a Last Call repeat adds nothing', () {
    const photo = 'Studio/Ada/Set/01';
    final earlier = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final lastCall = LikesFile(
      issue: 'Last Call',
      year: '2027',
      shown: const [photo],
      lastCall: true,
      likes: {
        photo: PhotoLike(
          liked: false,
          ts: 1000,
          negatives: {'neg-face': const TagChoice(on: true, ts: 1000)},
        ),
      },
    );
    final profile = buildTasteProfile(
      files: [earlier, lastCall],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.tags['neg-face'], isNull);
    expect(profile.models['Ada'], 1);
  });

  test('an old likes file without lastCall still counts a repeated photo', () {
    const photo = 'Studio/Ada/Set/01';
    final earlier = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final later = LikesFile.fromJson({
      'issue': 'Best Of',
      'year': '2027',
      'shown': [photo],
      'likes': {
        photo: {'liked': true, 'ts': 1000},
      },
    });
    expect(later.lastCall, isFalse);
    final profile = buildTasteProfile(
      files: [earlier, later],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    // Two shown copies, both liked at weight 1: (1 + 1) / (1 + 1) = 1.
    // The shown total is 2, so a skipped repeat would have left the score at 1
    // as well. Check the shown weight through a skipped unlike instead.
    expect(profile.models['Ada'], 1);
    final skipped = buildTasteProfile(
      files: [
        earlier,
        LikesFile(
          issue: 'Best Of',
          year: '2027',
          shown: const [photo],
          likes: const {},
        ),
      ],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    // Without lastCall, the second showing is a pass: (1 - 0.15) / 2 = 0.425.
    expect(skipped.models['Ada'], closeTo(0.425, 0.0001));
  });

  test('likes files omit lastCall unless it is true, and merge keeps it', () {
    final plain = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const ['Studio/Ada/Set/01'],
      likes: const {},
    );
    expect(plain.toJson().containsKey('lastCall'), isFalse);
    final marked = LikesFile.fromJson({
      'issue': 'Last Call',
      'year': '2027',
      'shown': ['Studio/Ada/Set/01'],
      'lastCall': true,
      'likes': {},
    });
    expect(marked.lastCall, isTrue);
    expect(marked.toJson()['lastCall'], isTrue);
    expect(mergeLikes(plain, marked).lastCall, isTrue);
  });

  test('blind pick ratings merge by the newer timestamp and old files omit them', () {
    final older = LikesFile.fromJson({
      'issue': 'Callback',
      'year': '2027',
      'shown': ['Studio/Ada/Set/01'],
      'likes': {},
      'blindPick': {
        'photoId': 'Studio/Ada/Set/01',
        'rating': 2,
        'ts': 10,
      },
    });
    final newer = LikesFile.fromJson({
      'issue': 'Callback',
      'year': '2027',
      'shown': ['Studio/Ada/Set/01'],
      'likes': {},
      'blindPick': {
        'photoId': 'Studio/Ada/Set/01',
        'rating': 5,
        'ts': 20,
      },
    });
    final plain = LikesFile.fromJson({
      'issue': 'Week',
      'year': '2027',
      'shown': ['Studio/Ada/Set/02'],
      'likes': {},
    });
    expect(plain.blindPick, isNull);
    expect(plain.toJson().containsKey('blindPick'), isFalse);
    final merged = mergeLikes(older, newer);
    expect(merged.blindPick!.rating, 5);
    expect(mergeLikes(newer, older).blindPick!.rating, 5);
  });

  test('blind pick ratings do not change tag or model scores', () {
    final file = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const ['Studio/Ada/Set/01'],
      likes: {
        'Studio/Ada/Set/01': const PhotoLike(liked: true, ts: 1000),
      },
      blindPick: const BlindPickRating(
        photoId: 'Studio/Ada/Set/01',
        rating: 5,
        ts: 1000,
      ),
    );
    final profile = buildTasteProfile(
      files: [file],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Ada'], 1);
    expect(profile.blindPicks['count'], 1);
    expect(profile.blindPicks['average'], 5);
    final recent = profile.blindPicks['recent']! as List;
    expect(recent, hasLength(1));
    expect((recent.first as Map)['model'], 'Ada');
    expect(profile.toMarkdown(), contains('Blind Picks'));
  });

  test('an unliked Callback repeat adds nothing', () {
    const photo = 'Studio/Ada/Set/01';
    final weekday = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const [photo],
      callback: true,
      likes: const {},
    );
    final profile = buildTasteProfile(
      files: [weekday, callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Ada'], 1);
  });

  test('a liked Callback repeat adds one and does not add shown weight', () {
    const photo = 'Studio/Ada/Set/01';
    final weekday = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const [photo],
      callback: true,
      likes: {
        photo: PhotoLike(
          liked: true,
          ts: 1000,
          tags: {
            'pose': const TagChoice(on: true, ts: 1000),
            'feet': TagChoice(
              on: true,
              ts: 1000,
              details: {'soles': const TagChoice(on: true, ts: 1000)},
            ),
          },
        ),
      },
    );
    final profile = buildTasteProfile(
      files: [weekday, callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    // Weekday like weight 1, shown 1. Callback pick adds +1 to the model and tags.
    expect(profile.models['Ada'], 2);
    expect(profile.tags['pose'], 1);
    expect(profile.tags['feet'], 1);
    expect(profile.details['feet/soles'], 1);
    expect(profile.combos.single['tags'], 'feet + pose');
  });

  test('a Callback photo that never appeared earlier keeps the full Callback weight', () {
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const ['Studio/Bea/Best/01'],
      callback: true,
      likes: {
        'Studio/Bea/Best/01': const PhotoLike(liked: true, ts: 1000),
      },
    );
    final profile = buildTasteProfile(
      files: [callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Bea'], 1);
  });

  test('a negative tag on a liked Callback repeat still subtracts the Callback weight', () {
    const photo = 'Studio/Ada/Set/01';
    final weekday = LikesFile(
      issue: 'Week',
      year: '2027',
      shown: const [photo],
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const [photo],
      callback: true,
      likes: {
        photo: PhotoLike(
          liked: true,
          ts: 1000,
          negatives: {'bad-lighting': const TagChoice(on: true, ts: 1000)},
        ),
      },
    );
    final profile = buildTasteProfile(
      files: [weekday, callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.tags['bad-lighting'], -2);
  });

  test('a Last Call still skips a photo that appeared in a Callback file', () {
    const photo = 'Studio/Ada/Set/01';
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: const [photo],
      callback: true,
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final lastCall = LikesFile(
      issue: 'Last Call',
      year: '2027',
      shown: const [photo],
      lastCall: true,
      likes: {
        photo: const PhotoLike(liked: true, ts: 1000),
      },
    );
    final profile = buildTasteProfile(
      files: [callback, lastCall],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    expect(profile.models['Ada'], 1);
  });

  test('a Callback file with more than four likes counts only the four newest picks', () {
    final likes = <String, PhotoLike>{
      for (var i = 1; i <= 5; i++)
        'Studio/Ada/Set/0$i': PhotoLike(liked: true, ts: i),
    };
    final callback = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: likes.keys.toList(),
      callback: true,
      likes: likes,
    );
    expect(callback.likedCount, 5);
    final merged = mergeLikes(
      callback,
      LikesFile(
        issue: 'Callback',
        year: '2027',
        shown: likes.keys.toList(),
        callback: true,
        likes: likes,
      ),
    );
    expect(merged.likedCount, 5);
    final profile = buildTasteProfile(
      files: [callback],
      catalog: defaultTagCatalog,
      now: DateTime.fromMillisecondsSinceEpoch(1000),
    );
    // Four counted likes at callback weight 2, one ignored like treated as a pass:
    // shown 5 * 2 = 10, liked 8 - 0.15 * 2 = 7.7, score 0.77.
    expect(profile.models['Ada'], closeTo(0.77, 0.0001));
  });

  test('a fifth Callback like is blocked, and a negative tag is not', () {
    final likes = <String, PhotoLike>{
      for (var i = 1; i <= 4; i++)
        'Studio/Ada/Set/0$i': PhotoLike(liked: true, ts: i),
    };
    final file = LikesFile(
      issue: 'Callback',
      year: '2027',
      shown: [...likes.keys, 'Studio/Ada/Set/05'],
      callback: true,
      likes: likes,
    );
    expect(
      callbackCapBlocks(
        file: file,
        photoId: 'Studio/Ada/Set/05',
        cap: 4,
        wouldLike: true,
      ),
      isTrue,
    );
    expect(
      callbackCapBlocks(
        file: file,
        photoId: 'Studio/Ada/Set/05',
        cap: 4,
        wouldLike: false,
      ),
      isFalse,
    );
    expect(
      callbackCapBlocks(
        file: file,
        photoId: 'Studio/Ada/Set/01',
        cap: 4,
        wouldLike: false,
      ),
      isFalse,
    );
  });

  test('tags.json can change the Callback pick cap', () {
    final catalog = TagCatalog.parse(
      '{"callbackPickCap":3,"tags":[{"id":"pose","label":"Pose","polarity":"positive","kind":"taste","explainer":"x"}]}',
    );
    expect(catalog.callbackPickCap, 3);
    expect(defaultTagCatalog.callbackPickCap, 4);
  });
}

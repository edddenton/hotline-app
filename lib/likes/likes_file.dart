class PhotoLike {
  const PhotoLike({required this.liked, required this.ts});

  final bool liked;
  final int ts;

  Map<String, Object> toJson() => {'liked': liked, 'ts': ts};

  factory PhotoLike.fromJson(Map<String, dynamic> json) {
    return PhotoLike(
      liked: json['liked'] == true,
      ts: (json['ts'] as num?)?.toInt() ?? 0,
    );
  }
}

class LikesFile {
  LikesFile({
    required this.issue,
    required this.year,
    required this.shown,
    required this.likes,
  });

  final String issue;
  final String year;
  final List<String> shown;
  final Map<String, PhotoLike> likes;

  Map<String, Object> toJson() => {
    'issue': issue,
    'year': year,
    'shown': shown,
    'likes': likes.map((key, value) => MapEntry(key, value.toJson())),
  };

  factory LikesFile.fromJson(Map<String, dynamic> json) {
    final likes = <String, PhotoLike>{};
    final rawLikes = json['likes'];
    if (rawLikes is Map) {
      rawLikes.forEach((key, value) {
        if (value is Map) {
          likes[key.toString()] = PhotoLike.fromJson(
            value.map((k, v) => MapEntry(k.toString(), v)),
          );
        }
      });
    }
    final shown = <String>[];
    final rawShown = json['shown'];
    if (rawShown is List) {
      for (final item in rawShown) {
        if (item is String) {
          shown.add(item);
        }
      }
    }
    return LikesFile(
      issue: json['issue']?.toString() ?? '',
      year: json['year']?.toString() ?? '',
      shown: shown,
      likes: likes,
    );
  }
}

/// Union of likes. For the same photo, the newer timestamp wins, including an unlike.
LikesFile mergeLikes(LikesFile left, LikesFile right) {
  final shown = <String>{...left.shown, ...right.shown}.toList();
  final likes = <String, PhotoLike>{...left.likes};
  right.likes.forEach((id, incoming) {
    final current = likes[id];
    if (current == null || incoming.ts >= current.ts) {
      likes[id] = incoming;
    }
  });
  return LikesFile(
    issue: right.issue.isNotEmpty ? right.issue : left.issue,
    year: right.year.isNotEmpty ? right.year : left.year,
    shown: shown,
    likes: likes,
  );
}

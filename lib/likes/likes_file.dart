class TagChoice {
  const TagChoice({
    required this.on,
    required this.ts,
    this.details = const {},
  });

  final bool on;
  final int ts;
  final Map<String, TagChoice> details;

  Map<String, Object> toJson() => {
    'on': on,
    'ts': ts,
    if (details.isNotEmpty)
      'details': details.map((key, value) => MapEntry(key, value.toJson())),
  };

  factory TagChoice.fromJson(Map<String, dynamic> json) {
    final details = <String, TagChoice>{};
    final raw = json['details'];
    if (raw is Map) {
      raw.forEach((key, value) {
        if (value is Map) {
          details[key.toString()] = TagChoice.fromJson(
            value.map((k, v) => MapEntry(k.toString(), v)),
          );
        } else if (value is num) {
          details[key.toString()] = TagChoice(on: true, ts: value.toInt());
        }
      });
    }
    return TagChoice(
      on: json['on'] != false,
      ts: (json['ts'] as num?)?.toInt() ?? 0,
      details: details,
    );
  }
}

class PhotoLike {
  const PhotoLike({
    required this.liked,
    required this.ts,
    this.tags = const {},
    this.negatives = const {},
  });

  final bool liked;
  final int ts;
  final Map<String, TagChoice> tags;
  final Map<String, TagChoice> negatives;

  int get tagCount {
    var count = 0;
    for (final tag in [...tags.values, ...negatives.values]) {
      if (!tag.on) {
        continue;
      }
      count += 1;
      count += tag.details.values.where((detail) => detail.on).length;
    }
    return count;
  }

  PhotoLike copyWith({
    bool? liked,
    int? ts,
    Map<String, TagChoice>? tags,
    Map<String, TagChoice>? negatives,
  }) {
    return PhotoLike(
      liked: liked ?? this.liked,
      ts: ts ?? this.ts,
      tags: tags ?? this.tags,
      negatives: negatives ?? this.negatives,
    );
  }

  Map<String, Object> toJson() => {
    'liked': liked,
    'ts': ts,
    if (tags.isNotEmpty)
      'tags': tags.map((key, value) => MapEntry(key, value.toJson())),
    if (negatives.isNotEmpty)
      'negatives': negatives.map((key, value) => MapEntry(key, value.toJson())),
  };

  factory PhotoLike.fromJson(Map<String, dynamic> json) {
    return PhotoLike(
      liked: json['liked'] == true,
      ts: (json['ts'] as num?)?.toInt() ?? 0,
      tags: _choices(json['tags']),
      negatives: _choices(json['negatives']),
    );
  }
}

Map<String, TagChoice> _choices(Object? raw) {
  final out = <String, TagChoice>{};
  if (raw is Map) {
    raw.forEach((key, value) {
      if (value is Map) {
        out[key.toString()] = TagChoice.fromJson(
          value.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    });
  }
  return out;
}

class BlindPickRating {
  const BlindPickRating({
    required this.photoId,
    required this.rating,
    required this.ts,
  });

  final String photoId;
  final int rating;
  final int ts;

  Map<String, Object> toJson() => {
    'photoId': photoId,
    'rating': rating,
    'ts': ts,
  };

  static BlindPickRating? tryParse(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final photoId = raw['photoId']?.toString() ?? '';
    final rating = (raw['rating'] as num?)?.toInt() ?? 0;
    if (photoId.isEmpty || rating < 1 || rating > 5) {
      return null;
    }
    return BlindPickRating(
      photoId: photoId,
      rating: rating,
      ts: (raw['ts'] as num?)?.toInt() ?? 0,
    );
  }
}

class LikesFile {
  LikesFile({
    required this.issue,
    required this.year,
    required this.shown,
    required this.likes,
    this.callback = false,
    this.lastCall = false,
    this.blindPick,
  });

  final String issue;
  final String year;
  final List<String> shown;
  final Map<String, PhotoLike> likes;
  final bool callback;
  final bool lastCall;
  final BlindPickRating? blindPick;

  int get likedCount => likes.values.where((like) => like.liked).length;

  Map<String, Object> toJson() => {
    'issue': issue,
    'year': year,
    'shown': shown,
    if (callback) 'callback': true,
    if (lastCall) 'lastCall': true,
    if (blindPick != null) 'blindPick': blindPick!.toJson(),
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
    final file = LikesFile(
      issue: json['issue']?.toString() ?? '',
      year: json['year']?.toString() ?? '',
      shown: shown,
      likes: likes,
      callback: json['callback'] == true,
      lastCall: json['lastCall'] == true,
      blindPick: BlindPickRating.tryParse(json['blindPick']),
    );
    return healLikes(file);
  }
}

/// A photo with a positive tag was explicitly marked. If the like bit was lost,
/// treat the photo as liked rather than dropping those tags.
LikesFile healLikes(LikesFile file) {
  var changed = false;
  final likes = <String, PhotoLike>{};
  file.likes.forEach((id, like) {
    final healed = healPhotoLike(like);
    if (healed.liked != like.liked) {
      changed = true;
    }
    likes[id] = healed;
  });
  if (!changed) {
    return file;
  }
  return LikesFile(
    issue: file.issue,
    year: file.year,
    shown: file.shown,
    likes: likes,
    callback: file.callback,
    lastCall: file.lastCall,
    blindPick: file.blindPick,
  );
}

PhotoLike healPhotoLike(PhotoLike like) {
  final tagged = like.tags.values.any((tag) => tag.on);
  if (like.liked || !tagged) {
    return like;
  }
  return like.copyWith(liked: true);
}

/// Union of likes. For the same photo, the newer timestamp wins, including an unlike.
/// Tags merge the same way, field by field.
LikesFile mergeLikes(LikesFile left, LikesFile right) {
  final shown = <String>{...left.shown, ...right.shown}.toList();
  final likes = <String, PhotoLike>{...left.likes};
  right.likes.forEach((id, incoming) {
    final current = likes[id];
    likes[id] = current == null ? incoming : _mergePhoto(current, incoming);
  });
  return LikesFile(
    issue: right.issue.isNotEmpty ? right.issue : left.issue,
    year: right.year.isNotEmpty ? right.year : left.year,
    shown: shown,
    likes: likes,
    callback: left.callback || right.callback,
    lastCall: left.lastCall || right.lastCall,
    blindPick: _newerBlindPick(left.blindPick, right.blindPick),
  );
}

BlindPickRating? _newerBlindPick(BlindPickRating? left, BlindPickRating? right) {
  if (left == null) {
    return right;
  }
  if (right == null) {
    return left;
  }
  return right.ts >= left.ts ? right : left;
}

PhotoLike _mergePhoto(PhotoLike left, PhotoLike right) {
  final newer = right.ts >= left.ts ? right : left;
  var tags = _mergeChoices(left.tags, right.tags);
  if (!newer.liked) {
    tags = _clearChoices(tags, newer.ts);
  }
  return healPhotoLike(
    PhotoLike(
      liked: newer.liked,
      ts: newer.ts,
      tags: tags,
      negatives: _mergeChoices(left.negatives, right.negatives),
    ),
  );
}

Map<String, TagChoice> _clearChoices(Map<String, TagChoice> tags, int ts) {
  return tags.map((id, choice) {
    if (choice.ts > ts) {
      return MapEntry(id, choice);
    }
    return MapEntry(
      id,
      TagChoice(on: false, ts: ts, details: _clearChoices(choice.details, ts)),
    );
  });
}

Map<String, TagChoice> _mergeChoices(
  Map<String, TagChoice> left,
  Map<String, TagChoice> right,
) {
  final out = <String, TagChoice>{...left};
  right.forEach((id, incoming) {
    final current = out[id];
    if (current == null || incoming.ts >= current.ts) {
      out[id] = TagChoice(
        on: incoming.on,
        ts: incoming.ts,
        details: _mergeChoices(current?.details ?? const {}, incoming.details),
      );
    } else {
      out[id] = TagChoice(
        on: current.on,
        ts: current.ts,
        details: _mergeChoices(current.details, incoming.details),
      );
    }
  });
  return out;
}

bool samePhotoLike(PhotoLike left, PhotoLike right) {
  return left.liked == right.liked &&
      left.ts == right.ts &&
      _sameChoices(left.tags, right.tags) &&
      _sameChoices(left.negatives, right.negatives);
}

bool _sameChoices(Map<String, TagChoice> left, Map<String, TagChoice> right) {
  if (left.length != right.length) {
    return false;
  }
  for (final entry in left.entries) {
    final other = right[entry.key];
    if (other == null ||
        other.on != entry.value.on ||
        other.ts != entry.value.ts ||
        !_sameChoices(entry.value.details, other.details)) {
      return false;
    }
  }
  return true;
}

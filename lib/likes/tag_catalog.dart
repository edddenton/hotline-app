import 'dart:convert';

class TagDetailDef {
  const TagDetailDef({
    required this.id,
    required this.label,
    required this.explainer,
  });

  final String id;
  final String label;
  final String explainer;

  Map<String, String> toJson() => {
    'id': id,
    'label': label,
    'explainer': explainer,
  };

  factory TagDetailDef.fromJson(Map<String, dynamic> json) {
    return TagDetailDef(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      explainer: json['explainer']?.toString() ?? '',
    );
  }
}

class TagDef {
  const TagDef({
    required this.id,
    required this.label,
    required this.polarity,
    required this.kind,
    required this.explainer,
    this.details = const [],
  });

  final String id;
  final String label;
  final String polarity;
  final String kind;
  final String explainer;
  final List<TagDetailDef> details;

  Map<String, Object> toJson() => {
    'id': id,
    'label': label,
    'polarity': polarity,
    'kind': kind,
    'explainer': explainer,
    if (details.isNotEmpty) 'details': details.map((item) => item.toJson()).toList(),
  };

  factory TagDef.fromJson(Map<String, dynamic> json) {
    final details = <TagDetailDef>[];
    final raw = json['details'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          details.add(
            TagDetailDef.fromJson(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
          );
        }
      }
    }
    return TagDef(
      id: json['id']?.toString() ?? '',
      label: json['label']?.toString() ?? '',
      polarity: json['polarity']?.toString() ?? 'positive',
      kind: json['kind']?.toString() ?? 'taste',
      explainer: json['explainer']?.toString() ?? '',
      details: details,
    );
  }
}

class TagCatalog {
  const TagCatalog({
    required this.tags,
    this.callbackMultiplier = 2,
    this.callbackPickCap = 4,
  });

  final List<TagDef> tags;
  final double callbackMultiplier;
  final int callbackPickCap;

  List<TagDef> get positive =>
      tags.where((tag) => tag.polarity == 'positive').toList();
  List<TagDef> get negative =>
      tags.where((tag) => tag.polarity == 'negative').toList();

  Map<String, Object> toJson() => {
    'callbackMultiplier': callbackMultiplier,
    'callbackPickCap': callbackPickCap,
    'tags': tags.map((tag) => tag.toJson()).toList(),
  };

  factory TagCatalog.fromJson(Map<String, dynamic> json) {
    final tags = <TagDef>[];
    final raw = json['tags'];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final tag = TagDef.fromJson(
            item.map((key, value) => MapEntry(key.toString(), value)),
          );
          if (tag.id.isNotEmpty) {
            tags.add(tag);
          }
        }
      }
    }
    if (tags.isEmpty) {
      return defaultTagCatalog;
    }
    return TagCatalog(
      tags: tags,
      callbackMultiplier: (json['callbackMultiplier'] as num?)?.toDouble() ?? 2,
      callbackPickCap: (json['callbackPickCap'] as num?)?.toInt() ?? 4,
    );
  }

  factory TagCatalog.parse(String text) {
    final decoded = jsonDecode(text);
    if (decoded is Map<String, dynamic>) {
      return TagCatalog.fromJson(decoded);
    }
    if (decoded is Map) {
      return TagCatalog.fromJson(
        decoded.map((key, value) => MapEntry(key.toString(), value)),
      );
    }
    return defaultTagCatalog;
  }
}

const defaultTagCatalog = TagCatalog(
  callbackMultiplier: 2,
  callbackPickCap: 4,
  tags: [
    TagDef(
      id: 'pose',
      label: 'Pose',
      polarity: 'positive',
      kind: 'taste',
      explainer:
          'The body position itself works: sitting, lying, kneeling, arched, stretched. Not the camera angle or the expression.',
    ),
    TagDef(
      id: 'face',
      label: 'Face',
      polarity: 'positive',
      kind: 'taste',
      explainer:
          'Her face is attractive in this shot: features and visibility. Not the expression.',
    ),
    TagDef(
      id: 'expression',
      label: 'Expression',
      polarity: 'positive',
      kind: 'taste',
      explainer: 'The look on her face or the mood: smile, eye contact, playful, calm.',
    ),
    TagDef(
      id: 'body',
      label: 'Body',
      polarity: 'positive',
      kind: 'taste',
      explainer:
          'Her body or build is attractive. Not how the shot shows it; that is Pose or Angle.',
      details: [
        TagDetailDef(id: 'chest', label: 'Chest', explainer: 'Chest is part of the appeal.'),
        TagDetailDef(id: 'butt', label: 'Butt', explainer: 'Butt is part of the appeal.'),
        TagDetailDef(id: 'stomach', label: 'Stomach/abs', explainer: 'Stomach or abs are part of the appeal.'),
        TagDetailDef(id: 'legs', label: 'Legs', explainer: 'Legs are part of the appeal.'),
      ],
    ),
    TagDef(
      id: 'feet',
      label: 'Feet',
      polarity: 'positive',
      kind: 'taste',
      explainer: 'Her feet are especially attractive. Details say which parts are visible and appealing.',
      details: [
        TagDetailDef(id: 'soles', label: 'Soles', explainer: 'Soles are visible and appealing.'),
        TagDetailDef(id: 'toes', label: 'Toes', explainer: 'Toes are visible and appealing.'),
        TagDetailDef(id: 'arches', label: 'Arches', explainer: 'Arches are visible and appealing.'),
      ],
    ),
    TagDef(
      id: 'angle',
      label: 'Angle',
      polarity: 'positive',
      kind: 'taste',
      explainer: 'The camera position or framing makes the shot: low angle, overhead, close crop.',
    ),
    TagDef(
      id: 'setting',
      label: 'Setting',
      polarity: 'positive',
      kind: 'taste',
      explainer: 'The location or props add to the photo.',
    ),
    TagDef(
      id: 'outfit',
      label: 'Outfit',
      polarity: 'positive',
      kind: 'taste',
      explainer: 'What she is wearing, or partly wearing, is part of the appeal.',
    ),
    TagDef(
      id: 'neg-face',
      label: 'Face',
      polarity: 'negative',
      kind: 'taste',
      explainer: 'Her face is not attractive to Ed in this shot. Counts gently against the model and adds up over time.',
    ),
    TagDef(
      id: 'neg-body',
      label: 'Body',
      polarity: 'negative',
      kind: 'taste',
      explainer: 'Her body or build is not attractive to Ed. Counts gently against the model and adds up over time.',
      details: [
        TagDetailDef(id: 'chest', label: 'Chest', explainer: 'Chest is the part that does not work.'),
        TagDetailDef(id: 'butt', label: 'Butt', explainer: 'Butt is the part that does not work.'),
        TagDetailDef(id: 'stomach', label: 'Stomach/abs', explainer: 'Stomach or abs are the part that does not work.'),
        TagDetailDef(id: 'legs', label: 'Legs', explainer: 'Legs are the part that does not work.'),
      ],
    ),
    TagDef(
      id: 'neg-feet',
      label: 'Feet',
      polarity: 'negative',
      kind: 'taste',
      explainer: 'Her feet are not attractive to Ed. Quality details are marked separately.',
      details: [
        TagDetailDef(
          id: 'out-of-focus',
          label: 'Out of focus',
          explainer: 'Feet are present but soft or blurry. Quality problem; curation would cut this.',
        ),
        TagDetailDef(
          id: 'cropped',
          label: 'Cropped or hidden',
          explainer: 'Feet are cut off by the frame or blocked. Quality problem; curation would cut this.',
        ),
        TagDetailDef(
          id: 'nail-color',
          label: 'Nail color',
          explainer: 'Nail color is unattractive. Taste, not a quality cut.',
        ),
      ],
    ),
    TagDef(
      id: 'expression-off',
      label: 'Expression off',
      polarity: 'negative',
      kind: 'taste',
      explainer: 'A blank, forced, or odd face spoils an otherwise good shot.',
    ),
    TagDef(
      id: 'bad-lighting',
      label: 'Bad lighting',
      polarity: 'negative',
      kind: 'quality',
      explainer: 'Too dark, blown out, or harsh shadows, and it hurts the photo. Curation would cut this.',
    ),
  ],
);

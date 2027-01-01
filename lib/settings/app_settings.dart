import 'dart:convert';
import 'dart:io';

class AppSettings {
  AppSettings({
    this.cacheCapBytes = defaultCacheCapBytes,
    this.lastUpdateCheckMs = 0,
  });

  static const defaultCacheCapBytes = 1024 * 1024 * 1024;
  static const cacheCapChoices = <int>[
    256 * 1024 * 1024,
    512 * 1024 * 1024,
    1024 * 1024 * 1024,
    2 * 1024 * 1024 * 1024,
    4 * 1024 * 1024 * 1024,
  ];

  int cacheCapBytes;
  int lastUpdateCheckMs;

  Map<String, Object> toJson() => {
    'cacheCapBytes': cacheCapBytes,
    'lastUpdateCheckMs': lastUpdateCheckMs,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    final cap = (json['cacheCapBytes'] as num?)?.toInt();
    return AppSettings(
      cacheCapBytes: cap != null && cap > 0 ? cap : defaultCacheCapBytes,
      lastUpdateCheckMs: (json['lastUpdateCheckMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class SettingsStore {
  SettingsStore(this.file);

  final File file;

  Future<AppSettings> load() async {
    if (!await file.exists()) {
      return AppSettings();
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map<String, dynamic>) {
        return AppSettings.fromJson(decoded);
      }
      if (decoded is Map) {
        return AppSettings.fromJson(
          decoded.map((key, value) => MapEntry(key.toString(), value)),
        );
      }
    } catch (_) {}
    return AppSettings();
  }

  Future<void> save(AppSettings settings) async {
    await file.parent.create(recursive: true);
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(settings.toJson()), flush: true);
    if (await file.exists()) {
      await file.delete();
    }
    await tmp.rename(file.path);
  }
}

String formatBytes(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
}

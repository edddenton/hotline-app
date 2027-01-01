import 'dart:convert';
import 'dart:io';

import 'version_compare.dart';

class AppRelease {
  const AppRelease({
    required this.tag,
    required this.notes,
    this.apkUrl,
    this.zipUrl,
    this.setupUrl,
  });

  final String tag;
  final String notes;
  final String? apkUrl;
  final String? zipUrl;
  final String? setupUrl;

  /// Windows updates prefer the installer and fall back to the portable zip.
  String? get windowsDownloadUrl => setupUrl ?? zipUrl;
}

class UpdateChecker {
  UpdateChecker({HttpClient? httpClient, this.currentVersion = ''})
    : _http = httpClient ?? HttpClient();

  static const releasesUrl =
      'https://api.github.com/repos/edddenton/hotline-app/releases/latest';

  final HttpClient _http;
  final String currentVersion;

  Future<AppRelease?> latestNewerRelease() async {
    final request = await _http.getUrl(Uri.parse(releasesUrl));
    request.headers.set(HttpHeaders.userAgentHeader, 'Hotline');
    request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw StateError('Could not check for updates.');
    }
    final body = await utf8.decodeStream(response);
    final decoded = jsonDecode(body);
    if (decoded is! Map) {
      return null;
    }
    final tag = decoded['tag_name'];
    if (tag is! String || tag.isEmpty) {
      return null;
    }
    if (!isNewerVersion(tag, currentVersion)) {
      return null;
    }
    String? apkUrl;
    String? zipUrl;
    String? setupUrl;
    final assets = decoded['assets'];
    if (assets is List) {
      for (final asset in assets) {
        if (asset is! Map) {
          continue;
        }
        final name = asset['name'];
        final url = asset['browser_download_url'];
        if (name is! String || url is! String) {
          continue;
        }
        if (name.endsWith('.apk')) {
          apkUrl = url;
        } else if (name == 'hotline-setup.exe' || name.endsWith('.msix')) {
          setupUrl = url;
        } else if (name.endsWith('.zip')) {
          zipUrl = url;
        }
      }
    }
    final notes = decoded['body'];
    return AppRelease(
      tag: tag,
      notes: notes is String ? notes.trim() : '',
      apkUrl: apkUrl,
      zipUrl: zipUrl,
      setupUrl: setupUrl,
    );
  }

  Future<File> downloadApk(String url, File destination) async {
    final request = await _http.getUrl(Uri.parse(url));
    request.headers.set(HttpHeaders.userAgentHeader, 'Hotline');
    final response = await request.close();
    if (response.statusCode != 200) {
      throw StateError('Could not download the update.');
    }
    await destination.parent.create(recursive: true);
    final sink = destination.openWrite();
    try {
      await response.pipe(sink);
    } catch (_) {
      await sink.close();
      rethrow;
    }
    return destination;
  }
}

bool shouldCheckForUpdates({
  required int lastCheckMs,
  required DateTime now,
  Duration interval = const Duration(days: 1),
}) {
  if (lastCheckMs <= 0) {
    return true;
  }
  final last = DateTime.fromMillisecondsSinceEpoch(lastCheckMs);
  return now.difference(last) >= interval;
}

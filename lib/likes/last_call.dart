import 'dart:convert';
import 'dart:io';

/// A Last Call is the annual best-of. Its photos are re-runs of earlier issues.
///
/// Detection order: the HTML marker, then `"lastCall": true` in the sidecar,
/// then a title or file name that contains "Last Call".
Future<bool> issueIsLastCall(
  File issueFile, {
  String title = '',
  String fileName = '',
  Map<String, dynamic>? meta,
}) async {
  if (await issueFile.exists()) {
    final html = await issueFile.readAsString();
    if (RegExp(r'var lastCall = true\s*;').hasMatch(html)) {
      return true;
    }
  }
  if (meta != null && meta['lastCall'] == true) {
    return true;
  }
  final sidecar = File(
    issueFile.path.toLowerCase().endsWith('.html')
        ? '${issueFile.path.substring(0, issueFile.path.length - 5)}.meta.json'
        : '${issueFile.path}.meta.json',
  );
  if (await sidecar.exists()) {
    try {
      final decoded = jsonDecode(await sidecar.readAsString());
      if (decoded is Map && decoded['lastCall'] == true) {
        return true;
      }
    } catch (_) {}
  }
  return lastCallName(title) || lastCallName(fileName);
}

bool lastCallName(String value) => value.toLowerCase().contains('last call');

import 'dart:io';

/// Blind Pick photo id from the issue HTML marker, if present.
Future<String?> issueBlindPickId(File issueFile) async {
  if (!await issueFile.exists()) {
    return null;
  }
  final html = await issueFile.readAsString();
  final match = RegExp(
    r'''var blindPick = ["']([^"']+)["']\s*;''',
  ).firstMatch(html);
  final id = match?.group(1)?.trim() ?? '';
  return id.isEmpty ? null : id;
}

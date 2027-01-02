import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/likes/likes_apply.dart';
import 'package:hotline/likes/likes_file.dart';

const _ids = [
  'SG/Biawhite/Morning Photo Shoot/02',
  'SG/Biawhite/Morning Photo Shoot/03',
  'SG/Biawhite/Morning Photo Shoot/07',
];

void main() {
  test('likes applied after page load fill the three saved hearts', () async {
    final chrome = _chromePath();
    if (chrome == null) {
      fail('Google Chrome is required to exercise likes apply.');
    }

    final directory = await Directory.systemTemp.createTemp('hotline-likes-apply');
    addTearDown(() => directory.delete(recursive: true));
    final page = File('${directory.path}/issue.html');
    final likes = LikesFile(
      issue: 'Biawhite - Morning Photo Shoot',
      year: '2027',
      shown: _ids,
      likes: {
        for (final id in _ids) id: const PhotoLike(liked: true, ts: 10),
      },
    );
    await page.writeAsString(_fixtureHtml(likesApplyScript(likes)));

    final result = await Process.run(chrome, [
      '--headless=new',
      '--disable-gpu',
      '--no-sandbox',
      '--user-data-dir=${directory.path}/chrome-profile',
      '--allow-file-access-from-files',
      '--virtual-time-budget=3000',
      '--dump-dom',
      page.uri.toString(),
    ]).timeout(const Duration(seconds: 45));

    expect(result.exitCode, 0, reason: result.stderr.toString());
    final dom = result.stdout.toString();
    final match = RegExp(r'<pre id="result">([^<]*)</pre>').firstMatch(dom);
    expect(match, isNotNull, reason: dom);
    final report = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
    expect(report['before'], ['♡', '♡', '♡'], reason: report.toString());
    expect(report['after'], ['♥', '♥', '♥'], reason: report.toString());
    expect(report['pressed'], ['true', 'true', 'true'], reason: report.toString());
  }, timeout: const Timeout(Duration(minutes: 2)));
}

String? _chromePath() {
  for (final path in [
    '/usr/bin/google-chrome-stable',
    '/usr/local/bin/google-chrome',
    '/usr/bin/google-chrome',
  ]) {
    if (File(path).existsSync()) {
      return path;
    }
  }
  return null;
}

String _fixtureHtml(String applyScript) {
  final template = File('kit/engine/hotline-template.html').readAsStringSync();
  final start = template.indexOf('<script>\n(function () {\n  var shownNode');
  final end = template.indexOf('</script>', start);
  if (start < 0 || end < 0) {
    fail('The issue template no longer contains the likes script.');
  }
  final script = template
      .substring(start, end + '</script>'.length)
      .replaceAll("{{ 'true' if issue.callback else 'false' }}", 'false')
      .replaceAll("{{ 'true' if issue.last_call else 'false' }}", 'false')
      .replaceAll("{{ (issue.blind_pick or '') | tojson }}", '""');
  final photos = _ids
      .map(
        (id) =>
            '<div class="frame"><img data-photo-id="$id" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==" alt=""></div>',
      )
      .join();
  return '''
<!DOCTYPE html>
<html>
<head><meta charset="utf-8"></head>
<body>
  <section class="hl-cover"><img class="hl-cover-art" data-photo-id="${_ids.first}" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==" alt=""></section>
  $photos
  <div id="hl-lightbox"><div class="lb-actions"></div><img class="lb-image" alt=""></div>
  <script type="application/json" id="hotline-shown">${jsonEncode(_ids)}</script>
  $script
  <script>
    function hearts() {
      return Array.prototype.map.call(document.querySelectorAll(".frame > .hl-heart"), function (node) {
        return node.textContent;
      });
    }
    var before = hearts();
    setTimeout(function () {
      $applyScript;
      var after = hearts();
      var pressed = Array.prototype.map.call(document.querySelectorAll(".frame > .hl-heart"), function (node) {
        return node.getAttribute("aria-pressed");
      });
      var result = document.createElement("pre");
      result.id = "result";
      result.textContent = JSON.stringify({before: before, after: after, pressed: pressed});
      document.body.appendChild(result);
    }, 50);
  </script>
</body>
</html>
''';
}

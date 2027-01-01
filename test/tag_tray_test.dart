import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/reader/tag_tray.dart';

const _id = 'TestStudio/Test Model/Synthetic Set/01';
const _pixel =
    'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==';

void main() {
  test('liking a photo opens a visible tag tray through the app bridge', () async {
    final chrome = _chromePath();
    if (chrome == null) {
      fail('Google Chrome is required to exercise the tag tray.');
    }

    final directory = await Directory.systemTemp.createTemp('hotline-tag-tray');
    addTearDown(() => directory.delete(recursive: true));
    final page = File('${directory.path}/issue.html');
    await page.writeAsString(_fixtureHtml());

    final result = await Process.run(chrome, [
      '--headless=new',
      '--disable-gpu',
      '--no-sandbox',
      '--window-size=1280,800',
      '--user-data-dir=${directory.path}/chrome-profile',
      '--allow-file-access-from-files',
      '--virtual-time-budget=4000',
      '--dump-dom',
      page.uri.toString(),
    ]).timeout(const Duration(seconds: 45));

    expect(result.exitCode, 0, reason: result.stderr.toString());
    final dom = result.stdout.toString();
    final match = RegExp(r'<pre id="result">([^<]*)</pre>').firstMatch(dom);
    expect(match, isNotNull, reason: dom);
    final report = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
    expect(report['liked'], isTrue, reason: report.toString());
    expect(report['bridgeLike'], isTrue, reason: report.toString());
    expect(report['open'], isTrue, reason: report.toString());
    expect(report['pose'], isTrue, reason: report.toString());
    expect(report['visible'], isTrue, reason: report.toString());
    expect(report['aboveLightbox'], isTrue, reason: report.toString());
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

String _fixtureHtml() {
  final template = File('kit/engine/hotline-template.html').readAsStringSync();
  final likes = _script(template, 'var shownNode');
  final trayStart = template.indexOf('<!-- Hotline 1.1 tag tray hooks.');
  final trayEnd = template.indexOf('</script>', trayStart);
  if (trayStart < 0 || trayEnd < 0) {
    fail('The issue template no longer contains the tag tray.');
  }
  final tray = template.substring(trayStart, trayEnd + '</script>'.length);
  return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    #hl-lightbox { position: fixed; inset: 0; z-index: 2147483000; display: flex; }
    #hl-lightbox.lb-closed { display: none; }
  </style>
</head>
<body>
  <div class="frame"><img data-photo-id="$_id" src="$_pixel" alt=""></div>
  <div id="hl-lightbox">
    <div class="lb-bottom"></div>
    <div class="lb-actions"></div>
    <img class="lb-image" src="$_pixel" data-photo-id="$_id" alt="">
  </div>
  <script type="application/json" id="hotline-shown">${jsonEncode([_id])}</script>
  <script>
    window.__bridge = [];
    window.HotlineLikes = { postMessage: function (text) { window.__bridge.push(text); } };
  </script>
  $likes
  $tray
  <script>
    $hotlineTagTrayScript
  </script>
  <script>
    setTimeout(function () {
      var heart = document.querySelector("#hl-lightbox .lb-heart");
      heart.dispatchEvent(new PointerEvent("pointerdown", {bubbles: true}));
      heart.dispatchEvent(new PointerEvent("pointerup", {bubbles: true}));
      heart.click();
      setTimeout(function () {
        var tray = document.getElementById("hl-tag-tray");
        var rect = tray ? tray.getBoundingClientRect() : {top: 0, height: 0, width: 0};
        var x = Math.round(window.innerWidth / 2);
        var y = Math.round(rect.top + Math.min(24, rect.height / 2));
        var top = tray ? document.elementFromPoint(x, y) : null;
        var labels = tray ? Array.prototype.map.call(tray.querySelectorAll("button"), function (button) { return button.textContent; }) : [];
        var result = document.createElement("pre");
        result.id = "result";
        result.textContent = JSON.stringify({
          liked: heart.getAttribute("aria-pressed") === "true",
          bridgeLike: window.__bridge.some(function (text) { return text.indexOf('"type":"like"') >= 0; }),
          open: !!(tray && tray.classList.contains("open")),
          pose: labels.indexOf("Pose") >= 0,
          visible: !!(tray && rect.height > 20 && rect.width > 20),
          aboveLightbox: !!(top && tray && tray.contains(top)),
          labels: labels,
          trayMessages: window.__bridge.filter(function (text) { return text.indexOf('"type":"tray"') >= 0; }).length
        });
        document.body.appendChild(result);
      }, 400);
    }, 400);
  </script>
</body>
</html>
''';
}

String _script(String template, String marker) {
  final start = template.indexOf('<script>\n(function () {\n  $marker');
  final end = template.indexOf('</script>', start);
  if (start < 0 || end < 0) {
    fail('The issue template no longer contains $marker.');
  }
  return template
      .substring(start, end + '</script>'.length)
      .replaceAll("{{ 'true' if issue.callback else 'false' }}", 'false');
}

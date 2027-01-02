import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/reader/tag_tray.dart';

const _ids = [
  'TestStudio/Test Model/Synthetic Set/01',
  'TestStudio/Test Model/Synthetic Set/02',
];
const _pixel =
    'data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///ywAAAAAAQABAAACAUwAOw==';

void main() {
  test('the Tags button opens a tray that stays clickable after the lightbox reopens', () async {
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
      '--window-size=390,844',
      '--user-data-dir=${directory.path}/chrome-profile',
      '--allow-file-access-from-files',
      '--virtual-time-budget=5000',
      '--dump-dom',
      page.uri.toString(),
    ]).timeout(const Duration(seconds: 45));

    expect(result.exitCode, 0, reason: result.stderr.toString());
    final dom = result.stdout.toString();
    final match = RegExp(r'<pre id="result">([^<]*)</pre>').firstMatch(dom);
    expect(match, isNotNull, reason: dom);
    final report = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
    expect(report['heartDidNotOpen'], isTrue, reason: report.toString());
    expect(report['openedByTags'], isTrue, reason: report.toString());
    expect(report['poseSaved'], isTrue, reason: report.toString());
    expect(report['closedTray'], isTrue, reason: report.toString());
    expect(report['reopenedClickable'], isTrue, reason: report.toString());
    expect(report['swipeKeptOpen'], isTrue, reason: report.toString());
    expect(report['swipePhoto'], _ids[1], reason: report.toString());
    expect(report['autoLiked'], isTrue, reason: report.toString());
    expect(report['trayCount'], 1, reason: report.toString());
    expect(report['poseFilled'], isTrue, reason: report.toString());
    expect(report['chipsWrap'], isTrue, reason: report.toString());
    expect(report['hashButton'], isTrue, reason: report.toString());
    expect(report['arrowsCentered'], isTrue, reason: report.toString());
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
  return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    #hl-lightbox { position: fixed; inset: 0; z-index: 2147483000; display: flex; }
    #hl-lightbox.lb-closed { display: none; }
    #hl-lightbox button { background: rgba(20,12,36,.85); color: #fff; }
    #hl-lightbox .lb-prev { position: absolute; top: auto; bottom: 12px; }
    @media (max-width: 999px) { #hl-lightbox .lb-prev { top: auto; bottom: 12px; } }
  </style>
</head>
<body>
  <div class="frame"><img data-photo-id="${_ids[0]}" src="$_pixel" alt=""></div>
  <div class="frame"><img data-photo-id="${_ids[1]}" src="$_pixel" alt=""></div>
  <div id="hl-lightbox">
    <button class="lb-prev" type="button">‹</button>
    <div class="lb-actions"></div>
    <img class="lb-image" src="$_pixel" data-photo-id="${_ids[0]}" alt="">
  </div>
  <script type="application/json" id="hotline-shown">${jsonEncode(_ids)}</script>
  <script>
    window.__bridge = [];
    window.HotlineLikes = { postMessage: function (text) { window.__bridge.push(JSON.parse(text)); } };
  </script>
  $likes
  <script>
    $hotlineTagTrayScript
  </script>
  <script>
    function inertOthers() {
      var box = document.getElementById("hl-lightbox");
      Array.prototype.forEach.call(document.body.children, function (node) {
        if (node !== box && node.tagName !== "SCRIPT") node.inert = true;
      });
    }
    function chipPoint() {
      var tray = document.getElementById("hl-tag-tray");
      var button = tray && Array.prototype.find.call(tray.querySelectorAll("button"), function (node) {
        return node.textContent === "Bad lighting" || node.textContent === "Pose";
      });
      if (!button) return null;
      var rect = button.getBoundingClientRect();
      var top = document.elementFromPoint(rect.left + rect.width / 2, rect.top + rect.height / 2);
      return {inert: tray.inert, hit: !!(top && tray.contains(top)), open: tray.classList.contains("open")};
    }
    setTimeout(function () {
      inertOthers();
      var heart = document.querySelector("#hl-lightbox .lb-heart");
      heart.click();
      setTimeout(function () {
        var tray = document.getElementById("hl-tag-tray");
        var heartDidNotOpen = !(tray && tray.classList.contains("open"));
        document.querySelector("#hl-lightbox .lb-tags").click();
        setTimeout(function () {
          var openedByTags = document.getElementById("hl-tag-tray").classList.contains("open");
          Array.prototype.find.call(document.querySelectorAll("#hl-tag-tray button"), function (node) {
            return node.textContent === "Pose";
          }).click();
          setTimeout(function () {
            var poseSaved = window.__bridge.some(function (message) {
              return message.type === "tags" && message.id === "${_ids[0]}" && message.tags && message.tags.pose && message.tags.pose.on;
            });
            document.querySelector("#hl-lightbox .lb-tags").click();
            var closedTray = !document.getElementById("hl-tag-tray").classList.contains("open");
            document.getElementById("hl-lightbox").classList.add("lb-closed");
            setTimeout(function () {
              document.getElementById("hl-lightbox").classList.remove("lb-closed");
              inertOthers();
              var image = document.querySelector("#hl-lightbox .lb-image");
              image.setAttribute("data-photo-id", "${_ids[1]}");
              image.setAttribute("src", "$_pixel#2");
              document.querySelector("#hl-lightbox .lb-tags").click();
              setTimeout(function () {
                var point = chipPoint();
                var reopenedClickable = !!(point && point.open && !point.inert && point.hit);
                Array.prototype.find.call(document.querySelectorAll("#hl-tag-tray button"), function (node) {
                  return node.textContent === "Back";
                }).click();
                Array.prototype.find.call(document.querySelectorAll("#hl-tag-tray button"), function (node) {
                  return node.textContent === "Face";
                }).click();
                setTimeout(function () {
                  var autoLiked = window.__bridge.some(function (message) {
                    return message.type === "tags" && message.id === "${_ids[1]}" && message.liked === true;
                  });
                  var swipePhoto = document.querySelector("#hl-lightbox .lb-image").getAttribute("data-photo-id");
                  var result = document.createElement("pre");
                  result.id = "result";
                  result.textContent = JSON.stringify({
                    heartDidNotOpen: heartDidNotOpen,
                    openedByTags: openedByTags,
                    poseSaved: poseSaved,
                    closedTray: closedTray,
                    reopenedClickable: reopenedClickable,
                    swipeKeptOpen: document.getElementById("hl-tag-tray").classList.contains("open"),
                    swipePhoto: swipePhoto,
                    autoLiked: autoLiked,
                    trayCount: document.querySelectorAll("#hl-tag-tray").length,
                    poseFilled: (function () {
                      var pose = Array.prototype.find.call(document.querySelectorAll("#hl-tag-tray button"), function (node) { return node.textContent === "Face"; });
                      return !!(pose && pose.classList.contains("on") && getComputedStyle(pose).backgroundColor === "rgb(104, 255, 169)");
                    })(),
                    chipsWrap: (function () {
                      var row = document.querySelector("#hl-tag-tray .hl-tag-row");
                      return !!(row && row.scrollWidth <= row.clientWidth + 1);
                    })(),
                    hashButton: (document.querySelector("#hl-lightbox .lb-tags") || {}).textContent.indexOf("#") === 0,
                    arrowsCentered: (function () {
                      var prev = document.querySelector("#hl-lightbox .lb-prev");
                      var rect = prev.getBoundingClientRect();
                      return Math.abs((rect.top + rect.height / 2) - (window.innerHeight / 2)) < 40;
                    })(),
                    point: point
                  });
                  document.body.appendChild(result);
                }, 250);
              }, 300);
            }, 250);
          }, 200);
        }, 300);
      }, 300);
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

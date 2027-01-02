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

  for (final size in ['390,844', '1280,800']) {
    test('the # count is small on the first lightbox open at $size', () async {
      final chrome = _chromePath();
      if (chrome == null) {
        fail('Google Chrome is required to exercise the tag tray.');
      }

      final directory = await Directory.systemTemp.createTemp('hotline-tag-count');
      addTearDown(() => directory.delete(recursive: true));
      final page = File('${directory.path}/issue.html');
      await page.writeAsString(_countFixtureHtml());

      final result = await Process.run(chrome, [
        '--headless=new',
        '--disable-gpu',
        '--no-sandbox',
        '--window-size=$size',
        '--user-data-dir=${directory.path}/chrome-profile',
        '--allow-file-access-from-files',
        '--virtual-time-budget=6000',
        '--dump-dom',
        page.uri.toString(),
      ]).timeout(const Duration(seconds: 45));

      expect(result.exitCode, 0, reason: result.stderr.toString());
      final dom = result.stdout.toString();
      final match = RegExp(r'<pre id="result">([^<]*)</pre>').firstMatch(dom);
      expect(match, isNotNull, reason: dom);
      final report = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
      for (final key in [
        'zeroBeforeClick',
        'oneDigitBeforeClick',
        'twoDigitBeforeClick',
        'unlitBeforeClick',
        'litBeforeClick',
        'afterClickStillSmall',
        'kitFallbackBeforeClick',
        'olderIssueTakeover',
      ]) {
        expect(report[key], isTrue, reason: '$key failed: $report');
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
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

String _countFixtureHtml() {
  final template = File('kit/engine/hotline-template.html').readAsStringSync();
  final kitTray = _trayScript(template);
  return '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <style>
    #hl-lightbox { position: fixed; inset: 0; z-index: 2147483000; display: flex; }
    #hl-lightbox.lb-closed { display: none; }
    #hl-lightbox button { display: inline-flex; align-items: center; justify-content: center;
      width: 46px; height: 46px; font: 400 22px/1 Arial, sans-serif; padding: 0; }
  </style>
</head>
<body>
  <div id="hl-lightbox">
    <div class="lb-actions"><button class="lb-heart" type="button">♥</button></div>
    <img class="lb-image" src="$_pixel" data-photo-id="${_ids[0]}" alt="">
  </div>
  <script>
    window.HotlineLikes = { postMessage: function () {} };
    window.__hotlineLikes = {};
    function tags(count) {
      var map = {};
      for (var i = 0; i < count; i++) map["t" + i] = {on: true, ts: 1};
      return map;
    }
    function measure() {
      var button = document.querySelector("#hl-lightbox .lb-tags");
      var count = button && button.querySelector(".lb-tags-count");
      var buttonFont = button ? parseFloat(getComputedStyle(button).fontSize) : 0;
      var countFont = count ? parseFloat(getComputedStyle(count).fontSize) : 0;
      var fits = !!(button && button.scrollWidth <= button.clientWidth + 1);
      return {
        html: button ? button.innerHTML : "",
        text: button ? button.textContent : "",
        lit: !!(button && button.classList.contains("on")),
        buttonFont: buttonFont,
        countFont: countFont,
        small: !!(count && countFont > 0 && countFont <= 11 && buttonFont >= 18 && countFont < buttonFont - 6),
        fits: fits
      };
    }
    function show(id, count) {
      var image = document.querySelector("#hl-lightbox .lb-image");
      image.setAttribute("data-photo-id", id);
      window.__hotlineLikes[id] = {liked: count > 0, ts: 1, tags: tags(count), negatives: {}};
      if (window.hotlineRefreshTagTray) window.hotlineRefreshTagTray();
    }
  </script>
  <script>
    $hotlineTagTrayScript
  </script>
  <script>
    setTimeout(function () {
      show("${_ids[0]}", 0);
      setTimeout(function () {
        var zero = measure();
        show("${_ids[0]}", 4);
        setTimeout(function () {
          var one = measure();
          show("${_ids[0]}", 12);
          setTimeout(function () {
            var two = measure();
            document.querySelector("#hl-lightbox .lb-tags").click();
            setTimeout(function () {
              var after = measure();
              var trayOpen = document.getElementById("hl-tag-tray").classList.contains("open");
              document.querySelector("#hl-lightbox .lb-tags").click();
              var frame = document.createElement("iframe");
              frame.style.display = "none";
              document.body.appendChild(frame);
              var doc = frame.contentDocument;
              doc.open();
              doc.write("<!DOCTYPE html><html><head><style>#hl-lightbox button{font:400 22px/1 Arial,sans-serif;width:46px;height:46px;}</style></head><body>" +
                "<div id='hl-lightbox'><div class='lb-actions'><button class='lb-heart' type='button'>♥</button></div>" +
                "<img class='lb-image' data-photo-id='${_ids[1]}'></div>" +
                "<script>window.HotlineLikes={postMessage:function(){}};function tags(count){var map={};for(var i=0;i<count;i++)map['t'+i]={on:true,ts:1};return map;}window.__hotlineLikes={'${_ids[1]}':{liked:true,ts:1,tags:tags(4),negatives:{}}};<\\/script>" +
                "<script>" + ${jsonEncode(kitTray)} + "<\\/script></body></html>");
              doc.close();
              setTimeout(function () {
                var kitButton = doc.querySelector("#hl-lightbox .lb-tags");
                var kitCount = kitButton && kitButton.querySelector(".lb-tags-count");
                var kitSmall = !!(kitCount && parseFloat(doc.defaultView.getComputedStyle(kitCount).fontSize) <= 11 &&
                  kitButton.querySelector(".lb-tags-count").textContent === "4");
                var older = document.createElement("iframe");
                older.style.display = "none";
                document.body.appendChild(older);
                var olderDoc = older.contentDocument;
                olderDoc.open();
                olderDoc.write("<!DOCTYPE html><html><head><style>#hl-lightbox button{font:400 22px/1 Arial,sans-serif;width:46px;height:46px;}</style></head><body>" +
                  "<div id='hl-lightbox'><div class='lb-actions'><button class='lb-heart' type='button'>♥</button></div>" +
                  "<img class='lb-image' data-photo-id='${_ids[0]}'></div>" +
                  "<script>window.__hotlineTagTray=4;window.HotlineLikes={postMessage:function(){}};window.__hotlineLikes={'${_ids[0]}':{liked:true,ts:1,tags:{pose:{on:true,ts:1},face:{on:true,ts:1},angle:{on:true,ts:1},setting:{on:true,ts:1}},negatives:{}}};" +
                  "var b=document.createElement('button');b.className='lb-tags';b.textContent='#4';document.querySelector('.lb-heart').insertAdjacentElement('afterend', b);<\\/script>" +
                  "<script>" + ${jsonEncode(hotlineTagTrayScript)} + "<\\/script></body></html>");
                olderDoc.close();
                setTimeout(function () {
                  var olderButton = olderDoc.querySelector("#hl-lightbox .lb-tags");
                  var olderCount = olderButton && olderButton.querySelector(".lb-tags-count");
                  var olderSmall = !!(olderCount && olderCount.textContent === "4" &&
                    parseFloat(olderDoc.defaultView.getComputedStyle(olderCount).fontSize) <= 11);
                  var result = document.createElement("pre");
                  result.id = "result";
                  result.textContent = JSON.stringify({
                    zeroBeforeClick: zero.text === "#" && !zero.lit && zero.buttonFont >= 18 && zero.fits,
                    oneDigitBeforeClick: one.text === "#4" && one.small && one.fits && one.html.indexOf("lb-tags-count") >= 0,
                    twoDigitBeforeClick: two.text === "#12" && two.small && two.fits,
                    unlitBeforeClick: !zero.lit,
                    litBeforeClick: one.lit && two.lit,
                    afterClickStillSmall: trayOpen && after.small && after.text === "#12",
                    kitFallbackBeforeClick: kitSmall,
                    olderIssueTakeover: olderSmall,
                    zero: zero,
                    one: one,
                    two: two,
                    after: after
                  });
                  document.body.appendChild(result);
                }, 400);
              }, 400);
            }, 250);
          }, 250);
        }, 250);
      }, 250);
    }, 400);
  </script>
</body>
</html>
''';
}

String _trayScript(String template) {
  const marker = '<!-- Hotline 1.1 tag tray hooks.';
  final startMarker = template.indexOf(marker);
  final start = template.indexOf('<script>', startMarker);
  final end = template.indexOf('</script>', start);
  if (startMarker < 0 || start < 0 || end < 0) {
    fail('The issue template no longer contains the tag tray script.');
  }
  return template.substring(start + '<script>'.length, end);
}

String _script(String template, String marker) {
  final start = template.indexOf('<script>\n(function () {\n  $marker');
  final end = template.indexOf('</script>', start);
  if (start < 0 || end < 0) {
    fail('The issue template no longer contains $marker.');
  }
  return template
      .substring(start, end + '</script>'.length)
      .replaceAll("{{ 'true' if issue.callback else 'false' }}", 'false')
      .replaceAll("{{ 'true' if issue.last_call else 'false' }}", 'false')
      .replaceAll("{{ (issue.blind_pick or '') | tojson }}", '""');
}

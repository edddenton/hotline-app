import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/reader/original_image.dart';

const _png =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  test('lightbox controls stay usable and back closes only the lightbox', () async {
    final chrome = _chromePath();
    if (chrome == null) {
      fail('Google Chrome is required to exercise the lightbox bridge.');
    }

    final directory = await Directory.systemTemp.createTemp('hotline-lightbox');
    addTearDown(() => directory.delete(recursive: true));
    final page = File('${directory.path}/lightbox.html');
    await page.writeAsString(_fixtureHtml());
    final profile = Directory('${directory.path}/chrome-profile');

    ProcessResult? result;
    for (var attempt = 0; attempt < 2; attempt++) {
      result = await Process.run(chrome, [
        '--headless=new',
        '--disable-gpu',
        '--no-sandbox',
        '--user-data-dir=${profile.path}',
        '--allow-file-access-from-files',
        '--virtual-time-budget=4000',
        '--dump-dom',
        page.uri.toString(),
      ]).timeout(const Duration(seconds: 45));
      if (result.exitCode == 0 && result.stdout.toString().contains('id="result"')) {
        break;
      }
    }
    expect(result!.exitCode, 0, reason: result.stderr.toString());
    final dom = result.stdout.toString();
    final match = RegExp(
      r'<pre id="result">([^<]*)</pre>',
    ).firstMatch(dom);
    expect(match, isNotNull, reason: dom);
    final report = jsonDecode(match!.group(1)!) as Map<String, dynamic>;
    expect(report['errors'], isEmpty, reason: report.toString());
    expect(report['opened'], isEmpty);
    expect(report['photo'], '2');
    expect(report['closedByButton'], isTrue);
    expect(report['originalPosts'], 1);
    expect(report['closedByBack'], isTrue);
    expect(report['backAfterClose'], isFalse);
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
  final bridge = hotlineOriginalImageBridge;
  return '''
<!DOCTYPE html>
<html>
<body>
  <p id="magazine">Magazine page</p>
  <div id="hl-lightbox" class="lb-closed">
    <button type="button" class="lb-prev">Prev</button>
    <button type="button" class="lb-next">Next</button>
    <button type="button" class="lb-close">Close</button>
    <button type="button" class="lb-zoom">Zoom</button>
    <img alt="preview" src="$_png">
    <a class="lb-original" href="$_png" target="_blank" rel="noopener">Open original</a>
  </div>
  <pre id="result"></pre>
  <script>
    window.__posts = [];
    window.HotlineOriginal = { postMessage: function (message) { window.__posts.push(message); } };
    $bridge

    var photos = ['1', '2', '3'];
    var index = 0;
    var box = document.getElementById('hl-lightbox');
    function show(next) {
      index = next;
      box.classList.remove('lb-closed');
      box.setAttribute('data-photo', photos[index]);
    }
    function closeLightbox() {
      box.classList.add('lb-closed');
    }
    document.querySelector('.lb-prev').addEventListener('click', function () {
      show((index + photos.length - 1) % photos.length);
    });
    document.querySelector('.lb-next').addEventListener('click', function () {
      show((index + 1) % photos.length);
    });
    document.querySelector('.lb-close').addEventListener('click', closeLightbox);
    document.addEventListener('keydown', function (event) {
      if (event.key === 'Escape' && !box.classList.contains('lb-closed')) closeLightbox();
    });

    var errors = [];
    function check(name, ok) { if (!ok) errors.push(name); }

    show(0);
    document.querySelector('.lb-next').click();
    check('next leaves the original viewer closed', window.__posts.length === 0);
    document.querySelector('.lb-prev').click();
    document.querySelector('.lb-next').click();
    check('prev and next change the photo', box.getAttribute('data-photo') === '2');
    document.querySelector('.lb-zoom').click();
    check('zoom does not open the original', window.__posts.length === 0);
    check('lightbox stays open after zoom', !box.classList.contains('lb-closed'));

    document.querySelector('.lb-close').click();
    var closedByButton = box.classList.contains('lb-closed');
    check('close hides the lightbox', closedByButton);
    check('close does not open the original', window.__posts.length === 0);

    show(1);
    document.querySelector('.lb-original').click();
    check('open original posts once', window.__posts.length === 1);
    check('open original leaves the lightbox open', !box.classList.contains('lb-closed'));

    var closedByBack = window.hotlineHandleAppBack(false) === true && box.classList.contains('lb-closed');
    check('back closes the lightbox', closedByBack);
    var backAfterClose = window.hotlineHandleAppBack(false);
    check('back after close returns to the magazine', backAfterClose === false);

    document.getElementById('result').textContent = JSON.stringify({
      errors: errors,
      opened: window.__posts.length === 1 ? [] : window.__posts,
      photo: box.getAttribute('data-photo'),
      closedByButton: closedByButton,
      originalPosts: window.__posts.length,
      closedByBack: closedByBack,
      backAfterClose: backAfterClose
    });
  </script>
</body>
</html>
''';
}

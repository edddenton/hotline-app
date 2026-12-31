import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// JavaScript injected into the issue WebView.
///
/// The magazine HTML stays unchanged for a normal browser. Inside the app this
/// catches Open original, `window.open`, and `target=_blank` image links, then
/// sends the image to Flutter.
const hotlineOriginalImageBridge = r'''
(function () {
  if (window.__hotlineOriginalBridge) return;
  window.__hotlineOriginalBridge = true;

  function post(src) {
    if (!src) return;
    var payload = JSON.stringify({src: String(src)});
    if (window.HotlineOriginal && window.HotlineOriginal.postMessage) {
      window.HotlineOriginal.postMessage(payload);
    } else if (window.chrome && window.chrome.webview) {
      window.chrome.webview.postMessage(payload);
    }
  }

  function send(src) {
    if (!src) return;
    if (String(src).indexOf('blob:') === 0) {
      fetch(src).then(function (response) { return response.blob(); }).then(function (blob) {
        var reader = new FileReader();
        reader.onload = function () { post(reader.result); };
        reader.readAsDataURL(blob);
      }).catch(function () { post(src); });
      return;
    }
    post(src);
  }

  function labelOf(node) {
    if (!node) return '';
    var text = node.innerText || node.textContent || '';
    var aria = node.getAttribute ? (node.getAttribute('aria-label') || '') : '';
    return (text + ' ' + aria).toLowerCase();
  }

  function originalFrom(node) {
    var current = node;
    while (current && current !== document) {
      var href = current.href || (current.getAttribute && (current.getAttribute('href') || current.getAttribute('data-src') || current.getAttribute('data-original')));
      if (href) return href;
      if (labelOf(current).indexOf('open original') !== -1) break;
      current = current.parentElement;
    }
    var images = document.querySelectorAll('img');
    var best = null;
    var bestArea = 0;
    for (var i = 0; i < images.length; i++) {
      var image = images[i];
      var area = (image.naturalWidth || image.width || 0) * (image.naturalHeight || image.height || 0);
      if (area >= bestArea && (image.currentSrc || image.src)) {
        best = image;
        bestArea = area;
      }
    }
    return best ? (best.currentSrc || best.src) : '';
  }

  var nativeOpen = window.open;
  window.open = function (url) {
    if (url) {
      send(url);
      return null;
    }
    return nativeOpen.apply(window, arguments);
  };

  document.addEventListener('click', function (event) {
    var node = event.target;
    var openOriginal = false;
    var link = null;
    while (node && node !== document) {
      if (!link && node.tagName === 'A') link = node;
      if (labelOf(node).indexOf('open original') !== -1) openOriginal = true;
      node = node.parentElement;
    }
    var href = link ? (link.href || link.getAttribute('href') || '') : '';
    var target = link ? String(link.getAttribute('target') || '').toLowerCase() : '';
    var imageLink = href.indexOf('data:image') === 0 || href.indexOf('blob:') === 0;
    if (!openOriginal && target !== '_blank' && !imageLink) return;
    event.preventDefault();
    event.stopPropagation();
    send(href || originalFrom(event.target));
  }, true);
})();
''';

/// Whether a WebView navigation is the original image rather than the issue.
bool isOriginalImageNavigation(String url, {required String issueUrl}) {
  if (url.isEmpty || url == issueUrl || url.startsWith('$issueUrl#')) {
    return false;
  }
  final lower = url.toLowerCase();
  if (lower.startsWith('data:image') || lower.startsWith('blob:')) {
    return true;
  }
  final path = Uri.tryParse(url)?.path.toLowerCase() ?? lower;
  return path.endsWith('.jpg') ||
      path.endsWith('.jpeg') ||
      path.endsWith('.png') ||
      path.endsWith('.webp') ||
      path.endsWith('.gif');
}

/// Reads the image source out of a WebView bridge message.
String? originalImageSourceFromMessage(Object? message) {
  Object? decoded = message;
  if (message is String) {
    final trimmed = message.trim();
    if (trimmed.startsWith('{')) {
      try {
        decoded = jsonDecode(trimmed);
      } catch (_) {
        return trimmed;
      }
    } else {
      return trimmed.isEmpty ? null : trimmed;
    }
  }
  if (decoded is Map && decoded['src'] is String) {
    final src = (decoded['src'] as String).trim();
    return src.isEmpty ? null : src;
  }
  return null;
}

/// Decodes a `data:` URL into image bytes.
Uint8List? decodeDataImageUrl(String src) {
  if (!src.startsWith('data:')) {
    return null;
  }
  final comma = src.indexOf(',');
  if (comma < 0) {
    return null;
  }
  final meta = src.substring(5, comma);
  final payload = src.substring(comma + 1);
  if (meta.contains(';base64')) {
    return Uint8List.fromList(base64Decode(payload));
  }
  return Uint8List.fromList(utf8.encode(Uri.decodeComponent(payload)));
}

/// Loads the original image bytes from a data URL, local file, or HTTP URL.
Future<Uint8List> loadOriginalImage(
  String src, {
  required File issueFile,
  HttpClient? httpClient,
}) async {
  final data = decodeDataImageUrl(src);
  if (data != null) {
    return data;
  }

  final uri = Uri.tryParse(src);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    final client = httpClient ?? HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw StateError('Could not download the original image.');
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
      }
      return builder.takeBytes();
    } finally {
      if (httpClient == null) {
        client.close();
      }
    }
  }

  final file = _localImageFile(src, issueFile);
  if (file != null && await file.exists()) {
    return file.readAsBytes();
  }
  throw StateError('Could not open the original image.');
}

File? _localImageFile(String src, File issueFile) {
  final uri = Uri.tryParse(src);
  if (uri != null && uri.scheme == 'file') {
    return File(uri.toFilePath());
  }
  if (src.startsWith('data:') || src.startsWith('blob:') || src.contains('://')) {
    return null;
  }
  return File.fromUri(issueFile.parent.uri.resolve(src));
}

String originalImageExtension(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    return 'png';
  }
  if (bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
    return 'jpg';
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46) {
    return 'gif';
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46) {
    return 'webp';
  }
  return 'img';
}

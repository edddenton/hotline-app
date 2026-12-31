import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// JavaScript injected into the issue WebView.
///
/// The magazine HTML stays unchanged for a normal browser. Inside the app this
/// catches only the lightbox Open original link, and a new-window request for a
/// blob or data image. Lightbox buttons are left alone.
const hotlineOriginalImageBridge = r'''
(function () {
  if (window.__hotlineOriginalBridge) return;
  window.__hotlineOriginalBridge = true;
  window.__hotlineEscapeClosedLightbox = false;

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

  function originalLink(node) {
    while (node && node !== document) {
      if (node.classList && node.classList.contains('lb-original')) return node;
      node = node.parentElement;
    }
    return null;
  }

  function originalSrc(link) {
    var href = link.href || link.getAttribute('href') || '';
    if (href) return href;
    var image = document.querySelector('#hl-lightbox img');
    return image ? (image.currentSrc || image.src || '') : '';
  }

  function lightboxOpen() {
    var box = document.getElementById('hl-lightbox');
    return !!(box && !box.classList.contains('lb-closed'));
  }

  document.addEventListener('click', function (event) {
    var link = originalLink(event.target);
    if (!link) return;
    event.preventDefault();
    event.stopPropagation();
    send(originalSrc(link));
  }, true);

  document.addEventListener('keydown', function (event) {
    if (event.key !== 'Escape' && event.key !== 'Esc') return;
    if (lightboxOpen()) window.__hotlineEscapeClosedLightbox = true;
  }, true);

  window.hotlineHandleAppBack = function (fromEscape) {
    if (fromEscape && window.__hotlineEscapeClosedLightbox) {
      window.__hotlineEscapeClosedLightbox = false;
      return true;
    }
    window.__hotlineEscapeClosedLightbox = false;
    if (!lightboxOpen()) return false;
    var close = document.querySelector('#hl-lightbox .lb-close');
    if (close) {
      close.click();
    } else {
      document.dispatchEvent(new KeyboardEvent('keydown', {key: 'Escape', bubbles: true}));
    }
    return true;
  };

  var nativeOpen = window.open;
  window.open = function (url) {
    var value = url ? String(url) : '';
    if (value.indexOf('blob:') === 0 || value.indexOf('data:image') === 0) {
      send(value);
      return null;
    }
    return nativeOpen.apply(window, arguments);
  };
})();
''';

/// Script the reader runs when the app Back control is used.
String hotlineLightboxBackScript({required bool fromEscape}) {
  return 'window.hotlineHandleAppBack(${fromEscape ? 'true' : 'false'})';
}

/// Whether a JavaScript back result means the lightbox consumed Back.
bool lightboxBackHandled(Object? result) {
  if (result == true) {
    return true;
  }
  if (result is String) {
    final trimmed = result.trim().toLowerCase();
    return trimmed == 'true' || trimmed == '"true"';
  }
  return false;
}

/// Whether a WebView navigation is an original-image window rather than the issue.
bool isOriginalImageNavigation(String url, {required String issueUrl}) {
  if (url.isEmpty || url == issueUrl || url.startsWith('$issueUrl#')) {
    return false;
  }
  final lower = url.toLowerCase();
  return lower.startsWith('data:image') || lower.startsWith('blob:');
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

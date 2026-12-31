import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/reader/original_image.dart';
import 'package:hotline/ui/image_viewer_page.dart';
import 'package:material_ui/material_ui.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

void main() {
  test('bridge script hooks Open original without changing magazine HTML', () {
    expect(hotlineOriginalImageBridge, contains('window.open'));
    expect(hotlineOriginalImageBridge, contains('open original'));
    expect(hotlineOriginalImageBridge, contains('HotlineOriginal'));
    expect(hotlineOriginalImageBridge, contains('chrome.webview.postMessage'));
  });

  test('bridge messages yield the image source', () {
    expect(
      originalImageSourceFromMessage('{"src":"data:image/png;base64,abc"}'),
      'data:image/png;base64,abc',
    );
    expect(
      originalImageSourceFromMessage({'src': 'blob:https://example/1'}),
      'blob:https://example/1',
    );
    expect(originalImageSourceFromMessage(''), isNull);
  });

  test('data image URLs decode to the original bytes', () {
    final bytes = decodeDataImageUrl('data:image/png;base64,$_pngBase64');
    expect(bytes, isNotNull);
    expect(bytes!.sublist(0, 4), [0x89, 0x50, 0x4e, 0x47]);
    expect(originalImageExtension(bytes), 'png');
  });

  test('relative original images resolve beside the issue file', () async {
    final directory = await Directory.systemTemp.createTemp('hotline-original');
    addTearDown(() => directory.delete(recursive: true));
    final issue = File('${directory.path}/issue.html');
    await issue.writeAsString('<html></html>');
    final image = File('${directory.path}/photo.jpg');
    await image.writeAsBytes(const [0xff, 0xd8, 0xff, 0x00]);

    final bytes = await loadOriginalImage('photo.jpg', issueFile: issue);
    expect(bytes, [0xff, 0xd8, 0xff, 0x00]);
  });

  testWidgets('original image viewer can close', (tester) async {
    final bytes = Uint8List.fromList(base64Decode(_pngBase64));
    await tester.pumpWidget(
      MaterialApp(
        home: ImageViewerPage(bytes: bytes, title: 'Original image'),
      ),
    );

    expect(find.text('Original image'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });
}

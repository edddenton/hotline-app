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
  test('bridge script hooks only the lightbox original link', () {
    expect(hotlineOriginalImageBridge, contains('lb-original'));
    expect(hotlineOriginalImageBridge, contains('hotlineHandleAppBack'));
    expect(hotlineOriginalImageBridge, contains('HotlineOriginal'));
    expect(hotlineOriginalImageBridge, contains('chrome.webview.postMessage'));
    expect(hotlineOriginalImageBridge, isNot(contains('open original')));
    expect(hotlineOriginalImageBridge, isNot(contains('target !== \'_blank\'')));
  });

  test('only blob and data image windows count as original navigations', () {
    const issue = 'file:///tmp/issue.html';
    expect(isOriginalImageNavigation(issue, issueUrl: issue), isFalse);
    expect(
      isOriginalImageNavigation('data:image/jpeg;base64,abc', issueUrl: issue),
      isTrue,
    );
    expect(
      isOriginalImageNavigation('blob:https://example.test/1', issueUrl: issue),
      isTrue,
    );
    expect(
      isOriginalImageNavigation('file:///tmp/photo.jpg', issueUrl: issue),
      isFalse,
    );
    expect(
      isOriginalImageNavigation('https://example.test/photo.png', issueUrl: issue),
      isFalse,
    );
  });

  test('lightbox back results are recognized', () {
    expect(lightboxBackHandled(true), isTrue);
    expect(lightboxBackHandled('true'), isTrue);
    expect(lightboxBackHandled(false), isFalse);
    expect(lightboxBackHandled('false'), isFalse);
    expect(hotlineLightboxBackScript(fromEscape: true), contains('true'));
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
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.byTooltip('Save'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    final image = tester.widget<Image>(find.byType(Image));
    expect(image.fit, BoxFit.contain);
  });

  testWidgets('back from the original viewer returns to the previous page', (
    tester,
  ) async {
    final bytes = Uint8List.fromList(base64Decode(_pngBase64));
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ImageViewerPage(
                        bytes: bytes,
                        title: 'Original image',
                      ),
                    ),
                  );
                },
                child: const Text('Magazine'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Magazine'));
    await tester.pumpAndSettle();
    expect(find.text('Original image'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Magazine'), findsOneWidget);
    expect(find.text('Original image'), findsNothing);

    await tester.tap(find.text('Magazine'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Magazine'), findsOneWidget);
    expect(find.text('Original image'), findsNothing);
  });
}

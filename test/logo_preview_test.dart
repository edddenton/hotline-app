import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/theme/call_log_background.dart';
import 'package:hotline/theme/hiatus_text.dart';
import 'package:hotline/theme/hotline_logo.dart';
import 'package:hotline/theme/hotline_theme.dart';
import 'package:hotline/ui/splash_sync_status.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('cover logo lockup previews render', (tester) async {
    late final ui.Image splashPhoto;
    await tester.runAsync(() async {
      await _loadFonts();
      final bytes = await File('test/fixtures/splash-placeholder.png').readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      splashPhoto = (await codec.getNextFrame()).image;
    });
    await _capture(
      tester,
      size: const Size(720, 420),
      path: 'docs/screenshots/logo-preview/logo-lockup.png',
      child: const _LogoLockupPreview(),
    );
    await _capture(
      tester,
      size: const Size(390, 220),
      path: 'docs/screenshots/logo-preview/app-bar-phone.png',
      child: const _AppBarPreview(),
    );
    await _capture(
      tester,
      size: const Size(1280, 220),
      path: 'docs/screenshots/logo-preview/app-bar-desktop.png',
      child: const _AppBarPreview(),
    );
    await _capture(
      tester,
      size: const Size(390, 844),
      path: 'docs/screenshots/logo-preview/splash-logo.png',
      child: const _SplashPreview(),
    );
    await _capture(
      tester,
      size: const Size(390, 844),
      path: 'docs/screenshots/logo-preview/splash-photo.png',
      child: _SplashPreview(photo: splashPhoto),
    );
  });
}

Future<void> _loadFonts() async {
  Future<void> load(String family, String asset) async {
    final loader = FontLoader(family)..addFont(rootBundle.load(asset));
    await loader.load();
  }

  await load('Michroma', 'assets/fonts/Michroma-Regular.ttf');
  await load('Inter Tight', 'assets/fonts/InterTight-Variable.ttf');
  await load('MaterialIcons', 'fonts/MaterialIcons-Regular.otf');
  await HiatusFace.load();
}

Future<void> _capture(
  WidgetTester tester, {
  required Size size,
  required String path,
  required Widget child,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final key = GlobalKey();
  await tester.pumpWidget(
    MaterialApp(
      theme: hotlineTheme(),
      home: KeyedSubtree(key: key, child: child),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await expectLater(find.byKey(key), matchesGoldenFile('../$path'));
}

class _LogoLockupPreview extends StatelessWidget {
  const _LogoLockupPreview();

  @override
  Widget build(BuildContext context) {
    return const CallLogBackground(
      child: Center(child: HotlineLogo(height: 240)),
    );
  }
}

class _AppBarPreview extends StatelessWidget {
  const _AppBarPreview();

  @override
  Widget build(BuildContext context) {
    return CallLogBackground(
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: const HotlineLogo(height: 58),
          actions: const [
            Icon(Icons.refresh),
            SizedBox(width: 16),
            Icon(Icons.settings),
            SizedBox(width: 16),
          ],
        ),
        body: const SizedBox.expand(),
      ),
    );
  }
}

class _SplashPreview extends StatelessWidget {
  const _SplashPreview({this.photo});

  final ui.Image? photo;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (photo != null)
          RawImage(image: photo, fit: BoxFit.cover)
        else
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF3A1F5C), Color(0xFF1B0F2C), Color(0xFF06050A)],
              ),
            ),
          ),
        const Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Color(0x00000000)],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(top: 10, bottom: 48),
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: 1,
                  child: HotlineLogo(height: 108),
                ),
              ),
            ),
          ),
        ),
        const SplashSyncStatus(status: 'Syncing likes…'),
      ],
    );
  }
}

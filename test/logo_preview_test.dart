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
    await tester.runAsync(_loadFonts);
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
  });
}

Future<void> _loadFonts() async {
  Future<void> load(String family, String asset) async {
    final loader = FontLoader(family)..addFont(rootBundle.load(asset));
    await loader.load();
  }

  await load('Michroma', 'assets/fonts/Michroma-Regular.ttf');
  await load('Inter Tight', 'assets/fonts/InterTight-Variable.ttf');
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
      child: Center(child: HotlineLogo(height: 220)),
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
          title: const HotlineLogo(height: 44),
          actions: const [
            Icon(Icons.refresh),
            SizedBox(width: 12),
            Icon(Icons.settings),
            SizedBox(width: 12),
          ],
        ),
        body: const SizedBox.expand(),
      ),
    );
  }
}

class _SplashPreview extends StatelessWidget {
  const _SplashPreview();

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF3A1F5C), Color(0xFF1B0F2C), Color(0xFF06050A)],
            ),
          ),
        ),
        const Align(
          alignment: Alignment.topCenter,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xE0060212), Color(0x00000000)],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: EdgeInsets.only(top: 12, bottom: 36),
                child: HotlineLogo(height: 88),
              ),
            ),
          ),
        ),
        const SplashSyncStatus(status: 'Syncing likes…'),
      ],
    );
  }
}

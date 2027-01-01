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

  testWidgets('magazine theme previews render', (tester) async {
    await tester.runAsync(_loadFonts);
    await _capture(
      tester,
      size: const Size(390, 844),
      path: 'docs/screenshots/library-phone.png',
      child: const _LibraryPreview(),
    );
    await _capture(
      tester,
      size: const Size(1280, 800),
      path: 'docs/screenshots/library-desktop.png',
      child: const _LibraryPreview(),
    );
    await _capture(
      tester,
      size: const Size(390, 844),
      path: 'docs/screenshots/settings-phone.png',
      child: const _SettingsPreview(),
    );
    await _capture(
      tester,
      size: const Size(390, 844),
      path: 'docs/screenshots/splash-logo.png',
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

class _LibraryPreview extends StatelessWidget {
  const _LibraryPreview();

  @override
  Widget build(BuildContext context) {
    return CallLogBackground(
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: const HotlineLogo(height: 58),
          actions: const [
            Icon(Icons.refresh),
            SizedBox(width: 12),
            Icon(Icons.settings),
            SizedBox(width: 12),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: HiatusText('2027', height: 26),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final title in const [
                  'Lavish - Paisley',
                  'Biawhite - Morning Photo Shoot',
                  'Alexdelaflor - Honey on the Hills',
                ])
                  SizedBox(
                    width: 160,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          height: 200,
                          decoration: BoxDecoration(
                            color: HotlineColors.card,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0x99FF2E93)),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(title, maxLines: 2),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsPreview extends StatelessWidget {
  const _SettingsPreview();

  @override
  Widget build(BuildContext context) {
    return CallLogBackground(
      child: Scaffold(
        appBar: AppBar(title: const Text('Settings')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Cache usage: 128 MB'),
            const Text('3 cached issues'),
            const SizedBox(height: 12),
            const Text('Cache size cap'),
            const SizedBox(height: 8),
            const Wrap(
              spacing: 8,
              children: [
                Chip(label: Text('256 MB')),
                Chip(label: Text('512 MB')),
                Chip(label: Text('1 GB')),
                Chip(label: Text('2 GB')),
                Chip(label: Text('4 GB')),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () {}, child: const Text('Clear cache')),
            const SizedBox(height: 24),
            const Text('Your taste'),
            const SizedBox(height: 8),
            const Text('No taste profile yet. Like and tag a few photos, then rebuild.'),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {},
              child: const Text('Rebuild taste profile'),
            ),
            const SizedBox(height: 24),
            const Text('v1.1.0 (build 29)'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () {},
              child: const Text('Check for updates'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () {}, child: const Text('Diagnostics')),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () {}, child: const Text('Clear splash')),
            const SizedBox(height: 12),
            TextButton(onPressed: () {}, child: const Text('Sign out')),
          ],
        ),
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

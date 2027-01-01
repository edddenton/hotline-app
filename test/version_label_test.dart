import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/app_version.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/session_store.dart';
import 'package:hotline/ui/login_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('version label matches pubspec', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec.contains(
        'version: ${HotlineVersion.versionName}+${HotlineVersion.buildNumber}',
      ),
      isTrue,
    );
    expect(HotlineVersion.label, 'v0.5.4 (build 21)');
  });

  testWidgets('login screen shows the app version and build', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          client: MegaClient(sessionStore: MemorySessionStore()),
          onSignedIn: () {},
        ),
      ),
    );

    expect(find.text('v0.5.4 (build 21)'), findsOneWidget);
  });

  testWidgets('login screen can show a restore note and the version', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          client: MegaClient(sessionStore: MemorySessionStore()),
          bootError: 'Saved sign-in could not be restored. Sign in again.',
          onSignedIn: () {},
        ),
      ),
    );

    expect(
      find.text('Saved sign-in could not be restored. Sign in again.'),
      findsOneWidget,
    );
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('v0.5.4 (build 21)'), findsOneWidget);
  });
}

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_diagnostics.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';
import 'package:hotline/ui/login_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('payload summaries keep keys and lengths, not values', () {
    final summary = summarizeMegaPayload({
      'csid': 'secret-csid-value',
      'u': 'abcdefghijk',
      'f': [
        {'h': 'node'},
      ],
    });

    expect(summary, contains('csid:17'));
    expect(summary, contains('u:11'));
    expect(summary, contains('f:list1'));
    expect(summary.contains('secret-csid-value'), isFalse);
    expect(summary.contains('abcdefghijk'), isFalse);
  });

  test('failed login diagnostics omit email, password, and session values', () async {
    const email = 'nobody@example.com';
    const password = 'secret-password';
    final client = MegaClient(
      sessionStore: MemorySessionStore(),
      apiCall: (command) async {
        if (command['a'] == 'us0') {
          return {'v': 2, 's': megaBase64Encode(Uint8List(16))};
        }
        if (command['a'] == 'us') {
          return -9;
        }
        fail('unexpected command ${command['a']}');
      },
    );

    await expectLater(
      client.login(email: email, password: password),
      throwsA(isA<MegaException>()),
    );

    final dump = client.diagnosticsText;
    expect(dump, contains('prelogin'));
    expect(dump, contains('login'));
    expect(dump, contains('request=us0'));
    expect(dump, contains('request=us'));
    expect(dump, contains('int -9'));
    expect(dump.contains(email), isFalse);
    expect(dump.contains(password), isFalse);
    expect(dump.contains('nobody@example.com'), isFalse);
  });

  testWidgets('login error offers copy diagnostics and version long-press', (
    tester,
  ) async {
    final client = MegaClient(
      sessionStore: MemorySessionStore(),
      apiCall: (command) async => -2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          client: client,
          bootError: 'MEGA fetch nodes failed (-2).',
          onSignedIn: () {},
        ),
      ),
    );

    expect(find.text('Copy diagnostics'), findsOneWidget);
    expect(find.text('v0.4.1 (build 12)'), findsOneWidget);

    await tester.longPress(find.text('v0.4.1 (build 12)'));
    await tester.pumpAndSettle();
    expect(find.text('Diagnostics'), findsOneWidget);
    expect(find.textContaining('MEGA API diagnostics'), findsOneWidget);
  });
}

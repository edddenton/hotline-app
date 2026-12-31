import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';

void main() {
  test('v2 login sends user, uh, and a 16-byte sek', () async {
    final commands = <Map<String, dynamic>>[];
    final salt = megaBase64Encode(Uint8List.fromList(List<int>.filled(16, 7)));
    final client = MegaClient(
      sessionStore: MemorySessionStore(),
      apiCall: (command) async {
        commands.add(Map<String, dynamic>.from(command));
        if (command['a'] == 'us0') {
          return {'v': 2, 's': salt};
        }
        if (command['a'] == 'us') {
          return -9;
        }
        fail('unexpected command ${command['a']}');
      },
    );

    await expectLater(
      client.login(
        email: 'Nobody@Example.COM',
        password: 'not-a-real-password',
      ),
      throwsA(
        isA<MegaException>().having(
          (error) => error.message,
          'message',
          'Email or password is incorrect.',
        ),
      ),
    );

    expect(commands, hasLength(2));
    expect(commands[0], {'a': 'us0', 'user': 'nobody@example.com'});
    expect(commands[1]['a'], 'us');
    expect(commands[1]['user'], 'nobody@example.com');
    expect(commands[1].containsKey('password'), isFalse);
    expect(commands[1]['uh'], isA<String>());
    expect(megaBase64Decode(commands[1]['uh'] as String), hasLength(16));
    expect(commands[1]['sek'], isA<String>());
    expect(megaBase64Decode(commands[1]['sek'] as String), hasLength(16));
  });

  test(
    'login errors name the failing step without echoing credentials',
    () async {
      final client = MegaClient(
        sessionStore: MemorySessionStore(),
        apiCall: (command) async {
          if (command['a'] == 'us0') {
            return {'v': 2, 's': megaBase64Encode(Uint8List(16))};
          }
          return -2;
        },
      );

      try {
        await client.login(
          email: 'nobody@example.com',
          password: 'secret-password',
        );
        fail('login should fail');
      } on MegaException catch (error) {
        expect(error.code, -2);
        expect(error.step, 'login');
        expect(error.message, 'MEGA login failed (-2).');
        expect(error.message.contains('secret-password'), isFalse);
        expect(error.message.contains('nobody@example.com'), isFalse);
      }
    },
  );

  test('prelogin errors name the prelogin step', () async {
    final client = MegaClient(
      sessionStore: MemorySessionStore(),
      apiCall: (command) async => -2,
    );

    try {
      await client.login(
        email: 'nobody@example.com',
        password: 'secret-password',
      );
      fail('login should fail');
    } on MegaException catch (error) {
      expect(error.step, 'prelogin');
      expect(error.message, 'MEGA prelogin failed (-2).');
    }
  });

  test('fetch nodes uses the official f command shape', () {
    expect(buildFetchNodesRequest(), {'a': 'f', 'c': 1, 'r': 1});
  });

  test('buildLoginRequest matches the official us shape', () {
    final request = buildLoginRequest(
      email: 'Nobody@Example.COM',
      userHash: 'abcdefghijklmnopqrstuv',
      sessionKey: 'ABCDEFGHIJKLMNOPQRSTUV',
      twoFactorCode: '123456',
    );

    expect(request, {
      'a': 'us',
      'user': 'nobody@example.com',
      'uh': 'abcdefghijklmnopqrstuv',
      'sek': 'ABCDEFGHIJKLMNOPQRSTUV',
      'mfa': '123456',
    });
  });
}

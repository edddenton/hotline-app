import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';

void main() {
  test('older stored sessions are discarded', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'old-session',
        masterKey: megaBase64Encode(List<int>.filled(16, 1)),
        version: 1,
      ),
    );

    expect(await store.read(), isNull);
  });

  test('resume keeps the session when MEGA returns a non-auth error', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'saved-session',
        masterKey: megaBase64Encode(List<int>.filled(16, 2)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'ug') {
          return {'u': 'abcdefghijk'};
        }
        if (command['a'] == 'f') {
          return -2;
        }
        fail('unexpected command ${command['a']}');
      },
    );

    expect(await client.hasSavedSession(), isTrue);
    expect(await client.resumeSession(), isTrue);
    expect(client.isLoggedIn, isTrue);
    expect(await store.read(), isNotNull);
  });

  test('resume keeps the session when the network request fails', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'saved-session',
        masterKey: megaBase64Encode(List<int>.filled(16, 4)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        throw const SocketException('Network is unreachable');
      },
    );

    expect(await client.resumeSession(), isTrue);
    expect(client.isLoggedIn, isTrue);
    expect(await store.read(), isNotNull);
  });

  test('resume treats an expired session as signed out', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'expired-session',
        masterKey: megaBase64Encode(List<int>.filled(16, 3)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'ug') {
          return -15;
        }
        fail('unexpected command ${command['a']}');
      },
    );

    expect(await client.resumeSession(), isFalse);
    expect(await store.read(), isNull);
  });

  test('resume clears a blocked or rejected session', () async {
    for (final code in [-11, -16, -8]) {
      final store = MemorySessionStore();
      await store.write(
        MegaSession(
          sid: 'rejected-session',
          masterKey: megaBase64Encode(List<int>.filled(16, 5)),
        ),
      );
      final client = MegaClient(
        sessionStore: store,
        apiCall: (command) async => code,
      );

      expect(await client.resumeSession(), isFalse, reason: 'code $code');
      expect(await store.read(), isNull, reason: 'code $code');
    }
  });
}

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

  test('resume failure clears the stored session', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'stale-session',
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
    expect(await client.resumeSession(), isFalse);
    expect(client.isLoggedIn, isFalse);
    expect(await store.read(), isNull);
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
}

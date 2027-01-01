import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';

void main() {
  test('a failed MEGA check is treated as offline', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(List<int>.filled(16, 3)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        throw MegaException('MEGA is unreachable.', step: 'reachability');
      },
    );

    expect(await client.canReachMega(), isFalse);
  });

  test('EAGAIN means MEGA is reachable', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(List<int>.filled(16, 3)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async => -3,
    );

    expect(await client.canReachMega(), isTrue);
  });
}

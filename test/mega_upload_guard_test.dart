import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/mega/mega_crypto.dart';
import 'package:hotline/mega/mega_models.dart';
import 'package:hotline/mega/session_store.dart';

void main() {
  test('upload refuses paths outside likes and app settings', () async {
    final store = MemorySessionStore();
    await store.write(
      MegaSession(
        sid: 'session',
        masterKey: megaBase64Encode(List<int>.filled(16, 1)),
      ),
    );
    final client = MegaClient(
      sessionStore: store,
      apiCall: (command) async {
        if (command['a'] == 'ug') {
          return {'u': 'abcdefghijk'};
        }
        if (command['a'] == 'f') {
          return {'f': <Object>[]};
        }
        fail('unexpected command ${command['a']}');
      },
    );
    expect(await client.resumeSession(), isTrue);

    expect(
      () => client.uploadTextFile(
        folderPath: '/Hotline/issues/2027',
        name: 'Issue.html',
        contents: 'nope',
      ),
      throwsA(isA<MegaException>()),
    );
  });
}

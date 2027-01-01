import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/mega/mega_client.dart';
import 'package:hotline/splash/splash_store.dart';

void main() {
  test('set splash keeps the image and pointer on disk without MEGA', () async {
    final dir = await Directory.systemTemp.createTemp('hotline-splash');
    final issue = File('${dir.path}/issue.html');
    await issue.writeAsString(
      '<img data-photo-id="Studio/Model/Set/01" src="data:image/jpeg;base64,/9j/2Q==">',
    );
    final store = SplashStore(
      client: MegaClient(),
      directory: Directory('${dir.path}/splash'),
    );

    await store.setSplash(
      year: '2027',
      issue: 'Biawhite - Morning Photo Shoot',
      photoId: 'Studio/Model/Set/01',
      issueFile: issue,
    );

    final saved = await store.loadLocal();
    expect(saved.image, isNotNull);
    expect(await saved.image!.exists(), isTrue);
    expect(saved.pointer?.issue, 'Biawhite - Morning Photo Shoot');
    expect(saved.pointer?.photoId, 'Studio/Model/Set/01');
    await dir.delete(recursive: true);
  });
}

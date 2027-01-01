import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/theme/hiatus_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hiatus glyphs load', () async {
    final face = await HiatusFace.load();
    final layout = face.layout('Hotline');
    expect(layout.glyphs, isNotEmpty);
    expect(layout.width, greaterThan(0));
    expect(layout.height, greaterThan(0));
  });
}

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Material icon font is bundled for app bar and viewer icons', () async {
    final data = await rootBundle.load('fonts/MaterialIcons-Regular.otf');
    expect(data.lengthInBytes, greaterThan(1000));
  });
}

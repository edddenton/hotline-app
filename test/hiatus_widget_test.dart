import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/theme/hiatus_text.dart';
import 'package:hotline/theme/hotline_logo.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('hiatus logo paints after glyphs load', (tester) async {
    await tester.runAsync(HiatusFace.load);
    await tester.pumpWidget(
      const MaterialApp(home: Center(child: HotlineLogo(height: 42))),
    );
    await tester.pump();
    await tester.pump();
    final paint = tester.widgetList<CustomPaint>(find.byType(CustomPaint)).toList();
    expect(paint.any((item) => item.size.height == 42), isTrue);
  });
}

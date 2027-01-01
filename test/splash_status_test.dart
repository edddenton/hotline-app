import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/ui/splash_sync_status.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpStatus(WidgetTester tester, double bottomInset) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(400, 800),
            viewPadding: EdgeInsets.only(bottom: bottomInset),
            padding: EdgeInsets.only(bottom: bottomInset),
          ),
          child: const Scaffold(
            body: SplashSyncStatus(status: 'Syncing likes…'),
          ),
        ),
      ),
    );
  }

  testWidgets('splash status stays above a 3-button navigation bar', (
    tester,
  ) async {
    await pumpStatus(tester, 48);
    final text = tester.getRect(find.text('Syncing likes…'));
    expect(text.bottom, lessThanOrEqualTo(800 - 48 - 48));
  });

  testWidgets('splash status stays above a gesture navigation bar', (
    tester,
  ) async {
    await pumpStatus(tester, 24);
    final text = tester.getRect(find.text('Syncing likes…'));
    expect(text.bottom, lessThanOrEqualTo(800 - 24 - 48));
  });
}

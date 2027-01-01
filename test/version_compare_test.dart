import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/updates/update_checker.dart';
import 'package:hotline/updates/version_compare.dart';

void main() {
  test('compares release tags with or without a leading v', () {
    expect(compareVersions('v0.3.0', '0.2.1'), greaterThan(0));
    expect(compareVersions('0.2.1', 'v0.2.1'), 0);
    expect(compareVersions('v0.2.1', 'v0.3.0'), lessThan(0));
    expect(isNewerVersion('v0.3.0', '0.2.1'), isTrue);
    expect(isNewerVersion('v0.2.1', '0.2.1'), isFalse);
    expect(compareVersions('v0.10.0', 'v0.9.9'), greaterThan(0));
    expect(isNewerVersion('v1.0.0', '0.6.1'), isTrue);
    expect(isNewerVersion('v0.6.1', '1.0.0'), isFalse);
    expect(compareVersions('1.0.0', 'v1.0.0'), 0);
  });

  test('launch update checks run at most once a day', () {
    final now = DateTime.utc(2027, 1, 2, 12);
    expect(
      shouldCheckForUpdates(lastCheckMs: 0, now: now),
      isTrue,
    );
    expect(
      shouldCheckForUpdates(
        lastCheckMs: now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch,
        now: now,
      ),
      isFalse,
    );
    expect(
      shouldCheckForUpdates(
        lastCheckMs: now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
        now: now,
      ),
      isTrue,
    );
  });
}

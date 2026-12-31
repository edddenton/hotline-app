import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/library/issue_matcher.dart';

void main() {
  test('matcher is available to the app package', () {
    expect(matchIssues(const []), isEmpty);
  });
}

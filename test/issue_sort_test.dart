import 'package:flutter_test/flutter_test.dart';
import 'package:hotline/library/issue_matcher.dart';
import 'package:hotline/library/issue_sort.dart';

void main() {
  test('sorts year folders newest first', () {
    expect(sortedYearNames(['2026', '2028', '2027']), ['2028', '2027', '2026']);
  });

  test('sorts issues newest first by a date in the name or the file date', () {
    final issues = matchIssues([
      RemoteFile(
        handle: 'old',
        name: 'Older set.html',
        size: 1,
        createdAt: DateTime.utc(2027, 1, 2),
      ),
      RemoteFile(
        handle: 'named',
        name: '2027-03-04 Named date.html',
        size: 1,
        createdAt: DateTime.utc(2027, 1, 1),
      ),
      RemoteFile(
        handle: 'new',
        name: 'Newer set.html',
        size: 1,
        createdAt: DateTime.utc(2027, 2, 1),
      ),
    ], year: '2027');

    expect(
      issues.map((issue) => issue.issue.handle).toList(),
      ['named', 'new', 'old'],
    );
  });

  test('orders a mixed library by year and then by issue date', () {
    final issues = [
      ...matchIssues([
        RemoteFile(
          handle: 'y26',
          name: 'Last year.html',
          size: 1,
          createdAt: DateTime.utc(2026, 12, 31),
        ),
      ], year: '2026'),
      ...matchIssues([
        RemoteFile(
          handle: 'y27',
          name: 'This year.html',
          size: 1,
          createdAt: DateTime.utc(2027, 1, 1),
        ),
      ], year: '2027'),
    ]..sort(compareIssues);

    expect(issues.map((issue) => issue.year).toList(), ['2027', '2026']);
  });

  test('prefers the sidecar date over the filename and the MEGA upload time', () {
    final metaDate = dateFromIssueMeta({'date': '2026-12-20'});
    expect(
      issueSortDate(
        name: '2027-03-04 Named date',
        fileDate: DateTime.utc(2027, 1, 2),
        metaDate: metaDate,
      ),
      DateTime(2026, 12, 20),
    );
    expect(dateFromIssueMeta({'date': 'not-a-date'}), isNull);
    expect(
      issueSortDate(
        name: 'No date',
        fileDate: DateTime.utc(2027, 1, 2),
      ),
      DateTime.utc(2027, 1, 2),
    );
  });

  test('library labels fall back to the file name for a missing or Hotline title', () {
    expect(titleFromIssueMeta({'title': 'Biawhite - Morning Photo Shoot'}), 'Biawhite - Morning Photo Shoot');
    expect(titleFromIssueMeta({'title': 'Hotline'}), isNull);
    expect(titleFromIssueMeta({'title': '  '}), isNull);
    expect(titleFromIssueMeta(const {}), isNull);
    expect(
      libraryLabel(baseName: 'Lavish - Paisley', title: 'Hotline'),
      'Lavish - Paisley',
    );
    expect(
      libraryLabel(baseName: 'Lavish - Paisley', title: ''),
      'Lavish - Paisley',
    );
  });

  test('reads ISO and compact dates from issue names', () {
    expect(dateFromIssueName('2027-03-04 Set'), DateTime(2027, 3, 4));
    expect(dateFromIssueName('20270304 Set'), DateTime(2027, 3, 4));
    expect(dateFromIssueName('No date'), isNull);
  });
}

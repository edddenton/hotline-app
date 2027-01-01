/// Newest year folders first. Numeric years sort ahead of other folder names.
int compareYearNames(String left, String right) {
  final leftYear = int.tryParse(left);
  final rightYear = int.tryParse(right);
  if (leftYear != null && rightYear != null) {
    return rightYear.compareTo(leftYear);
  }
  if (leftYear != null) {
    return -1;
  }
  if (rightYear != null) {
    return 1;
  }
  return right.toLowerCase().compareTo(left.toLowerCase());
}

/// Reads a date from an issue name when the name contains one.
DateTime? dateFromIssueName(String name) {
  final iso = RegExp(r'(20\d{2})-(\d{2})-(\d{2})').firstMatch(name);
  if (iso != null) {
    return _date(iso.group(1)!, iso.group(2)!, iso.group(3)!);
  }
  final compact = RegExp(r'(20\d{2})(\d{2})(\d{2})').firstMatch(name);
  if (compact != null) {
    return _date(compact.group(1)!, compact.group(2)!, compact.group(3)!);
  }
  return null;
}

DateTime issueSortDate({required String name, required DateTime fileDate}) {
  return dateFromIssueName(name) ?? fileDate;
}

DateTime? _date(String year, String month, String day) {
  final parsed = DateTime.tryParse('$year-$month-$day');
  if (parsed == null) {
    return null;
  }
  if (parsed.year != int.parse(year) ||
      parsed.month != int.parse(month) ||
      parsed.day != int.parse(day)) {
    return null;
  }
  return parsed;
}

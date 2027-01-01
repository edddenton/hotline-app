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

DateTime issueSortDate({
  required String name,
  required DateTime fileDate,
  DateTime? metaDate,
}) {
  return metaDate ?? dateFromIssueName(name) ?? fileDate;
}

/// Issue date from a `<base>.meta.json` sidecar. Returns null when the date is missing or invalid.
DateTime? dateFromIssueMeta(Map<String, dynamic> meta) {
  final raw = meta['date'];
  if (raw is! String) {
    return null;
  }
  final match = RegExp(r'^(20\d{2})-(\d{2})-(\d{2})$').firstMatch(raw.trim());
  if (match == null) {
    return null;
  }
  return _date(match.group(1)!, match.group(2)!, match.group(3)!);
}

/// Sidecar title for the library label. Missing, empty, or the magazine
/// default "Hotline" means the caller should use the file base name.
String? titleFromIssueMeta(Map<String, dynamic> meta) {
  final raw = meta['title'];
  if (raw is! String) {
    return null;
  }
  final title = raw.trim();
  if (title.isEmpty || title == 'Hotline') {
    return null;
  }
  return title;
}

String libraryLabel({required String baseName, String? title}) {
  final trimmed = title?.trim() ?? '';
  if (trimmed.isEmpty || trimmed == 'Hotline') {
    return baseName;
  }
  return trimmed;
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

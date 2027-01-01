/// Compares dotted version tags such as `v0.2.1` and `0.3.0`.
///
/// Returns a negative number when [left] is older, zero when they match, and a
/// positive number when [left] is newer. A leading `v` is ignored.
int compareVersions(String left, String right) {
  final leftParts = _parts(left);
  final rightParts = _parts(right);
  final length = leftParts.length > rightParts.length
      ? leftParts.length
      : rightParts.length;
  for (var i = 0; i < length; i++) {
    final leftValue = i < leftParts.length ? leftParts[i] : 0;
    final rightValue = i < rightParts.length ? rightParts[i] : 0;
    if (leftValue != rightValue) {
      return leftValue.compareTo(rightValue);
    }
  }
  return 0;
}

bool isNewerVersion(String candidate, String current) {
  return compareVersions(candidate, current) > 0;
}

List<int> _parts(String version) {
  final trimmed = version.trim();
  final withoutPrefix = trimmed.startsWith('v') || trimmed.startsWith('V')
      ? trimmed.substring(1)
      : trimmed;
  final core = withoutPrefix.split(RegExp(r'[-+]')).first;
  if (core.isEmpty) {
    return const [0];
  }
  return core.split('.').map((part) => int.tryParse(part) ?? 0).toList();
}

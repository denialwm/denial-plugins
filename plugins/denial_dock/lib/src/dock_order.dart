// The dock's remembered arrangement: the order the user dragged the icons into,
// kept as application ids in one setting.

/// Application ids compare without their `.desktop` suffix or case, the way the
/// host looks icons up.
String normalizeAppId(String id) {
  final lower = id.trim().toLowerCase();
  return lower.endsWith('.desktop')
      ? lower.substring(0, lower.length - '.desktop'.length)
      : lower;
}

/// Puts [entries] in the order [order] names, one application id per comma.
/// Applications the order says nothing about keep the dock's own order behind
/// the named ones, and the windows of one application stay together wherever
/// it was dragged.
List<T> arrangeByAppOrder<T>(
  List<T> entries,
  String order, {
  required String Function(T entry) appIdOf,
}) {
  final positions = <String, int>{};
  for (final raw in order.split(',')) {
    final token = normalizeAppId(raw);
    if (token.isEmpty || positions.containsKey(token)) continue;
    positions[token] = positions.length;
  }
  if (positions.isEmpty) return entries;
  final place = positions.length;
  final indexed = [
    for (var index = 0; index < entries.length; index++)
      (index, entries[index]),
  ];
  indexed.sort((a, b) {
    final left = positions[normalizeAppId(appIdOf(a.$2))] ?? place;
    final right = positions[normalizeAppId(appIdOf(b.$2))] ?? place;
    return left != right ? left.compareTo(right) : a.$1.compareTo(b.$1);
  });
  return [for (final item in indexed) item.$2];
}

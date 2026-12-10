/// Number parsing that accepts BOTH real JSON numbers and numeric
/// strings.
///
/// The server database (PostgreSQL via node-pg) returns BIGINT and
/// NUMERIC values as JSON strings — e.g. `"userNo": "20"`. Casting such
/// a value with `as num?` throws a TypeError, which is exactly what
/// broke every login: the server answered 200, then parsing the user
/// object threw before the app could continue. Every model must parse
/// numbers through these helpers, never with a bare `as num` cast.
int? toIntOrNull(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? double.tryParse(v)?.toInt();
  return null;
}

double? toDoubleOrNull(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int toIntOr(Object? v, int fallback) => toIntOrNull(v) ?? fallback;

double toDoubleOr(Object? v, double fallback) =>
    toDoubleOrNull(v) ?? fallback;

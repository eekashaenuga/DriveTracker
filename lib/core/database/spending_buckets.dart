import 'package:sqflite/sqflite.dart' as sqflite;

/// Sums [amountColumn] of [table] for one vehicle into consecutive
/// `[boundaries[i], boundaries[i + 1])` buckets with a single indexed query.
///
/// Boundaries are compared as ISO-8601 UTC strings, exactly like the existing
/// per-range `spendingForVehicleBetween` queries, so totals are identical.
Future<List<int>> spendingBuckets(
  sqflite.DatabaseExecutor db, {
  required String table,
  required String amountColumn,
  required String vehicleId,
  required List<DateTime> boundaries,
  String? extraWhere,
}) async {
  if (boundaries.length < 2) return const [];
  final keys = [for (final b in boundaries) b.toUtc().toIso8601String()];
  final columns = <String>[];
  final args = <Object?>[];
  for (var i = 0; i < keys.length - 1; i++) {
    columns.add(
      'COALESCE(SUM(CASE WHEN event_datetime >= ? AND event_datetime < ? '
      'THEN $amountColumn END), 0) AS b$i',
    );
    args
      ..add(keys[i])
      ..add(keys[i + 1]);
  }
  final rows = await db.rawQuery(
    '''
    SELECT ${columns.join(', ')}
    FROM $table
    WHERE vehicle_id = ?
      AND event_datetime >= ?
      AND event_datetime < ?
      ${extraWhere == null ? '' : 'AND $extraWhere'}
    ''',
    [...args, vehicleId, keys.first, keys.last],
  );
  final row = rows.first;
  return [for (var i = 0; i < keys.length - 1; i++) row['b$i'] as int];
}

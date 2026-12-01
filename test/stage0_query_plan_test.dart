import 'dart:io';

import 'package:drivetracker/core/calculations/analytics_date_range.dart';
import 'package:drivetracker/core/database/app_database.dart';
import 'package:drivetracker/features/daily_records/domain/history_filter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_services.dart';
import 'helpers/ten_year_dataset.dart';

/// Stage 0 §2.5: History, Home and Insights queries must use indexes on
/// record tables. Every SQL statement they run is captured and checked with
/// `EXPLAIN QUERY PLAN`; a `SCAN` of a record table fails the test.
void main() {
  late _CapturingAppDatabase database;
  late TestServices s;
  late List<String> vehicleIds;

  setUpAll(() async {
    sqfliteFfiInit();
    final dir = await Directory.systemTemp.createTemp('dt_query_plan_');
    database = _CapturingAppDatabase(p.join(dir.path, 'drive_tracker.db'));
    s = TestServices(
      database,
      attachmentRoot: Directory(p.join(dir.path, 'f')),
    );
    final inner = await database.inner;
    vehicleIds = (await seedTenYearDataset(inner)).vehicleIds;
    await inner.execute('ANALYZE');
    addTearDown(() async {
      await database.close();
      await dir.delete(recursive: true);
    });
  });

  Future<List<String>> scanOffenders(Future<Object?> Function() run) async {
    database.log.clear();
    await run();
    expect(database.log, isNotEmpty, reason: 'no SQL was run');
    final inner = await database.inner;
    final offenders = <String>[];
    for (final (sql, args) in database.log) {
      final plan = await inner.rawQuery('EXPLAIN QUERY PLAN $sql', args);
      for (final row in plan) {
        final detail = row['detail'] as String;
        final match = RegExp(r'^SCAN (\w+)').firstMatch(detail);
        if (match != null && !_lookupTables.contains(match.group(1))) {
          offenders.add(
            '$detail\n  in: ${sql.replaceAll(RegExp(r'\s+'), ' ')}',
          );
        }
      }
    }
    return offenders;
  }

  Future<void> expectIndexed(
    String name,
    Future<Object?> Function() run,
  ) async {
    expect(
      await scanOffenders(run),
      isEmpty,
      reason: '$name scans a record table',
    );
  }

  test('the checker flags an unindexed record-table query', () async {
    final offenders = await scanOffenders(
      () async => (await database.database).rawQuery(
        'SELECT * FROM refuels WHERE station = ?',
        ['x'],
      ),
    );
    expect(offenders, hasLength(1));
  });

  test('History first page and next page', () async {
    final id = vehicleIds.first;
    await expectIndexed('history page', () async {
      final first = await s.activities.page(
        HistoryFilter(vehicleId: id),
        now: tenYearNow,
      );
      return s.activities.page(
        HistoryFilter(vehicleId: id),
        after: first.next,
        now: tenYearNow,
      );
    });
  });

  test('Home dashboard', () async {
    await expectIndexed(
      'home',
      () => s.homeRepository.getVehicleDashboard(
        vehicleIds.first,
        now: tenYearNow,
      ),
    );
  });

  test('Insights range queries', () async {
    for (final range in [AnalyticsDateRange.all, AnalyticsDateRange.year]) {
      await expectIndexed(
        'insights ${range.preset.name}',
        () => s.insights.loadInsights(
          vehicleId: vehicleIds.first,
          range: range,
          now: tenYearNow,
        ),
      );
    }
  });
}

/// Small lookup tables that may be scanned (never record tables).
/// Aliases match the repositories' SQL.
const _lookupTables = {
  'v',
  'vehicles',
  'c',
  'record_categories',
  'app_settings',
  'app_meta',
  'CONSTANT',
};

class _CapturingAppDatabase extends AppDatabase {
  _CapturingAppDatabase(String path)
    : super(databaseFactory: databaseFactoryFfi, databasePath: path);

  final log = <(String, List<Object?>)>[];

  Future<Database> get inner => super.database;

  @override
  Future<Database> get database async =>
      _CapturingDatabase(await super.database, log);
}

class _CapturingDatabase implements Database {
  _CapturingDatabase(this._inner, this._log);

  final Database _inner;
  final List<(String, List<Object?>)> _log;

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    _log.add((sql, arguments ?? const []));
    return _inner.rawQuery(sql, arguments);
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) {
    final sql = StringBuffer(
      'SELECT ${distinct == true ? 'DISTINCT ' : ''}'
      '${columns?.join(', ') ?? '*'} FROM $table',
    );
    if (where != null) sql.write(' WHERE $where');
    if (groupBy != null) sql.write(' GROUP BY $groupBy');
    if (having != null) sql.write(' HAVING $having');
    if (orderBy != null) sql.write(' ORDER BY $orderBy');
    if (limit != null) sql.write(' LIMIT $limit');
    if (offset != null) sql.write(' OFFSET $offset');
    _log.add((sql.toString(), whereArgs ?? const []));
    return _inner.query(
      table,
      distinct: distinct,
      columns: columns,
      where: where,
      whereArgs: whereArgs,
      groupBy: groupBy,
      having: having,
      orderBy: orderBy,
      limit: limit,
      offset: offset,
    );
  }

  @override
  bool get isOpen => _inner.isOpen;

  @override
  String get path => _inner.path;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('Read-only capture: ${invocation.memberName}');
}

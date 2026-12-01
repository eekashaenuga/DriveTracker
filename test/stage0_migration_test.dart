import 'dart:io';

import 'package:drivetracker/core/database/app_database.dart';
import 'package:drivetracker/core/database/database_migrations.dart';
import 'package:drivetracker/features/attachments/domain/attachment_io.dart';
import 'package:drivetracker/features/daily_records/domain/daily_activity.dart';
import 'package:drivetracker/features/daily_records/domain/fuel_economy_calculator.dart';
import 'package:drivetracker/features/daily_records/domain/history_filter.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/data_safety/domain/data_safety_service.dart';
import 'package:drivetracker/features/reminders/domain/reminder_notification_scheduler.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures/v1_1_release/fixture.dart' as v11;
import 'fixtures/v1_2_release/fixture.dart' as v12;
import 'helpers/test_services.dart';
import 'notification_scheduler_test.dart' show FakeLocalNotificationClient;

typedef _Fixture = ({
  String name,
  int version,
  Future<Map<String, List<Map<String, Object?>>>> Function(String path) build,
});

final _fixtures = <_Fixture>[
  (name: 'V1.1 (schema V5)', version: 5, build: v11.createReleasedFixture),
  (name: 'V1.2 (schema V6)', version: 6, build: v12.createReleasedV12Fixture),
];

void main() {
  setUpAll(sqfliteFfiInit);
  tearDown(() => DatabaseMigrations.debugV7StepHook = null);

  for (final fixture in _fixtures) {
    group(fixture.name, () {
      late Directory dir;
      late String path;
      late Map<String, List<Map<String, Object?>>> original;

      setUp(() async {
        dir = await Directory.systemTemp.createTemp('dt_stage0_migration_');
        addTearDown(() => dir.delete(recursive: true));
        path = p.join(dir.path, 'drive_tracker.db');
        original = await fixture.build(path);
      });

      test('fixture really is the released schema version', () async {
        final db = await databaseFactoryFfi.openDatabase(path);
        expect(await DatabaseMigrations.readSchemaVersion(db), fixture.version);
        await db.close();
      });

      test('migrates to V7 preserving every field, id and link', () async {
        final database = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: path,
        );
        addTearDown(database.close);
        final db = await database.database;
        expect(await DatabaseMigrations.validateSchema(db), 7);
        for (final entry in original.entries) {
          final migrated = await db.query(entry.key);
          expect(migrated, hasLength(entry.value.length), reason: entry.key);
          final byKey = {for (final row in migrated) _key(entry.key, row): row};
          for (final row in entry.value) {
            final now = byKey[_key(entry.key, row)];
            expect(
              now,
              isNotNull,
              reason: '${entry.key} ${_key(entry.key, row)}',
            );
            expect(
              {for (final c in row.keys) c: now![c]},
              row,
              reason: '${entry.key} row ${_key(entry.key, row)} changed',
            );
          }
        }
        for (final vehicle in await db.query('vehicles')) {
          expect(vehicle['currency_code'], 'GBP');
          expect(vehicle['volume_unit'], 'L');
          expect(vehicle['economy_unit'], 'mpg_uk');
        }
        for (final refuel in await db.query('refuels')) {
          expect(refuel['entry_mode'], isNull, reason: 'unknown, not guessed');
        }
        expect(await db.query('reminder_actions'), isEmpty);
        final meta = await db.query('app_meta');
        expect(meta.map((r) => r['key']), ['onboarding_completed_at']);
        expect(await db.rawQuery('PRAGMA integrity_check'), [
          {'integrity_check': 'ok'},
        ]);
        expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      });

      test('reopening V7 twice is a no-op', () async {
        final database = AppDatabase(
          databaseFactory: databaseFactoryFfi,
          databasePath: path,
        );
        addTearDown(database.close);
        final first = await _dump(await database.database);
        for (var i = 0; i < 2; i++) {
          await database.close();
          expect(await _dump(await database.database), first);
        }
      });

      test(
        'interrupted migration leaves the old version usable, then retries',
        () async {
          DatabaseMigrations.debugV7StepHook = (step) {
            if (step == 3) throw StateError('Simulated crash during migration');
          };
          final failing = AppDatabase(
            databaseFactory: databaseFactoryFfi,
            databasePath: path,
          );
          await expectLater(failing.database, throwsA(anything));
          await failing.close();

          final raw = await databaseFactoryFfi.openDatabase(path);
          expect(
            await DatabaseMigrations.readSchemaVersion(raw),
            fixture.version,
          );
          expect(
            await DatabaseMigrations.validateSchema(
              raw,
              expectedVersion: fixture.version,
            ),
            fixture.version,
          );
          final columns = (await raw.rawQuery('PRAGMA table_info(vehicles)'))
              .map((r) => r['name']);
          expect(columns, isNot(contains('currency_code')));
          for (final entry in original.entries) {
            expect(await raw.query(entry.key), hasLength(entry.value.length));
          }
          expect(await raw.rawQuery('PRAGMA integrity_check'), [
            {'integrity_check': 'ok'},
          ]);
          await raw.close();

          DatabaseMigrations.debugV7StepHook = null;
          final retry = AppDatabase(
            databaseFactory: databaseFactoryFfi,
            databasePath: path,
          );
          addTearDown(retry.close);
          expect(
            await DatabaseMigrations.validateSchema(await retry.database),
            7,
          );
        },
      );

      test('calculations are identical before and after migration', () async {
        final raw = await databaseFactoryFfi.openDatabase(path);
        final before = await _calculations(raw);
        await raw.close();

        final services = TestServices(
          AppDatabase(databaseFactory: databaseFactoryFfi, databasePath: path),
          attachmentRoot: Directory(p.join(dir.path, 'files')),
        );
        addTearDown(services.database.close);
        final after = await _calculations(await services.database.database);
        expect(after, before);

        // History through the real repository matches the stored counts.
        for (final vehicle in await services.vehicles.listActive()) {
          final listed = await services.activities.search(
            HistoryFilter(vehicleId: vehicle.id),
            limit: 10000,
          );
          final counts = <String, int>{};
          for (final a in listed) {
            counts[a.type.name] = (counts[a.type.name] ?? 0) + 1;
          }
          expect(
            counts,
            (before['history'] as Map)[vehicle.id] ?? const {},
            reason: vehicle.id,
          );
        }
      });
    });
  }

  test(
    'V1 backup from V1.2 restores into V1.3 with files and reminders',
    () async {
      final dir = await Directory.systemTemp.createTemp(
        'dt_stage0_v12_backup_',
      );
      addTearDown(() => dir.delete(recursive: true));
      final sourcePath = p.join(dir.path, 'source.db');
      final rows = await v12.createReleasedV12Fixture(sourcePath);
      final backup = await v12.createReleasedV12Backup(sourcePath, dir, rows);

      final target = await createFileBackedTestServices();
      final storage = ManagedAttachmentStorage(
        rootDirectory: () async => target.attachmentRoot,
      );
      final safety = DataSafetyService(
        database: target.database,
        attachmentStorage: storage,
      );
      final inspection = await safety.inspectBackupFile(backup.path);
      expect(inspection.formatVersion, 1);
      expect(inspection.manifest.schemaVersion, 6);
      await safety.restoreBackupFromFile(backup.path);

      final db = await target.database.database;
      expect(await DatabaseMigrations.validateSchema(db), 7);
      for (final entry in rows.entries) {
        expect(await db.query(entry.key), hasLength(entry.value.length));
      }
      final restored = File(
        await storage.resolveAbsolutePath(v12.v12AttachmentPath),
      );
      expect(await restored.readAsBytes(), v12.v12AttachmentBytes);

      final requests = await ReminderNotificationScheduler(
        client: FakeLocalNotificationClient(),
        vehicleRepository: target.vehicles,
        odometerRepository: target.odometers,
        maintenanceItemService: target.maintenanceItemService,
        documentRepository: target.documents,
        clock: () => DateTime(2027, 1, 1, 8),
      ).buildDateReminderRequests();
      expect(
        requests.map((r) => r.payload).toSet(),
        containsAll([
          'document_date_v12-doc-mot',
          'maintenance_date_v12-m-mot',
        ]),
      );
    },
  );
}

String _key(String table, Map<String, Object?> row) => switch (table) {
  'app_settings' => row['key'] as String,
  'income_activity_expenses' => row['expense_id'] as String,
  _ => row['id'] as String,
};

Future<Map<String, List<Map<String, Object?>>>> _dump(Database db) async {
  return {
    for (final table in DatabaseMigrations.requiredTablesFor(7))
      table: await db.query(
        table,
        orderBy: switch (table) {
          'app_settings' || 'app_meta' => 'key',
          'income_activity_expenses' => 'expense_id',
          _ => 'id',
        },
      ),
  };
}

/// Economy, fuel spend, volume-weighted price, earnings gross/net and History
/// counts per vehicle, computed from the stored rows with the app's own
/// calculators. Works on V5, V6 and V7 databases.
Future<Map<String, Object?>> _calculations(Database db) async {
  final result = <String, Object?>{};
  final history = <String, Map<String, int>>{};
  final incomeColumns = (await db.rawQuery('PRAGMA table_info(income_records)'))
      .map((r) => r['name'])
      .toSet();
  for (final vehicle in await db.query('vehicles', orderBy: 'id')) {
    final id = vehicle['id'] as String;
    final unit = DistanceUnit.fromStorage(vehicle['distance_unit'] as String);
    final refuels = (await db.query(
      'refuels',
      where: 'vehicle_id = ?',
      whereArgs: [id],
      orderBy: 'event_datetime, created_at',
    )).map(Refuel.fromMap).toList();
    final intervals = FuelEconomyCalculator.validIntervals(
      refuels: refuels,
      distanceUnit: unit,
    );
    final spend = refuels.fold<int>(0, (s, r) => s + r.totalCostMinor);
    final volume = refuels.fold<int>(0, (s, r) => s + r.volumeMillilitres);

    var gross = 0;
    final nets = <String, int>{};
    for (final income in await db.query(
      'income_records',
      where: 'vehicle_id = ?',
      whereArgs: [id],
      orderBy: 'id',
    )) {
      gross += income['amount_minor'] as int;
      if (incomeColumns.contains('direct_costs_complete') &&
          income['direct_costs_complete'] == 1) {
        final linked = await db.rawQuery(
          'SELECT COALESCE(SUM(e.amount_minor), 0) AS c '
          'FROM income_activity_expenses l JOIN expenses e ON e.id = l.expense_id '
          'WHERE l.income_id = ?',
          [income['id']],
        );
        nets[income['id'] as String] =
            (income['amount_minor'] as int) - (linked.first['c'] as int);
      }
    }

    Future<int> count(String sql) async =>
        (await db.rawQuery(sql, [id])).first.values.first as int;
    final counts = <String, int>{
      DailyActivityType.refuel.name: await count(
        'SELECT COUNT(*) FROM refuels WHERE vehicle_id = ?',
      ),
      DailyActivityType.expense.name: await count(
        'SELECT COUNT(*) FROM expenses WHERE vehicle_id = ?',
      ),
      DailyActivityType.income.name: await count(
        'SELECT COUNT(*) FROM income_records WHERE vehicle_id = ?',
      ),
      DailyActivityType.service.name: await count(
        'SELECT COUNT(*) FROM services WHERE vehicle_id = ?',
      ),
      DailyActivityType.odometer.name: await count(
        "SELECT COUNT(*) FROM odometer_entries WHERE vehicle_id = ? AND source_type = 'MANUAL'",
      ),
    }..removeWhere((_, v) => v == 0);
    if (vehicle['is_archived'] == 0) history[id] = counts;

    result[id] = {
      'intervals': [
        for (final i in intervals)
          [
            i.startRefuel.id,
            i.endRefuel.id,
            i.distance,
            i.volumeMillilitres,
            i.ukMpg,
          ],
      ],
      'aggregateMpg': FuelEconomyCalculator.aggregateUkMpg(intervals, unit),
      'fuelSpend': spend,
      'weightedPriceMicros': volume == 0 ? null : spend * 10000000 ~/ volume,
      'gross': gross,
      'net': nets,
    };
  }
  result['history'] = history;
  return result;
}

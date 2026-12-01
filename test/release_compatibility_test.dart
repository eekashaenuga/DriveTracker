import 'dart:io';

import 'package:drivetracker/core/calculations/analytics_date_range.dart';
import 'package:drivetracker/core/database/app_database.dart';
import 'package:drivetracker/core/database/database_migrations.dart';
import 'package:drivetracker/core/notifications/local_notification_service.dart';
import 'package:drivetracker/features/attachments/domain/attachment_io.dart';
import 'package:drivetracker/features/daily_records/data/income_activity_expense_repository.dart';
import 'package:drivetracker/features/daily_records/domain/income.dart';
import 'package:drivetracker/features/daily_records/domain/income_activity.dart';
import 'package:drivetracker/features/reminders/domain/reminder_notification_scheduler.dart';
import 'package:drivetracker/features/reports/data/report_repository.dart';
import 'package:drivetracker/features/reports/domain/report_request.dart';
import 'package:drivetracker/features/data_safety/domain/data_safety_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fixtures/v1_1_release/fixture.dart';
import 'helpers/test_services.dart';

final _now = DateTime(2026, 12, 20, 12);

void main() {
  setUpAll(sqfliteFfiInit);

  test('released V1.1 V5 migrates without rewriting records and reopens twice', () async {
    final dir = await _directory();
    final path = '${dir.path}/released.db';
    final original = await createReleasedFixture(path);
    final services = _services(path, Directory('${dir.path}/files'));
    await _assertLegacy(services, original);
    final first = await _snapshot(await services.database.database);
    final schema = await (await services.database.database).rawQuery(
      'SELECT type,name,tbl_name,sql FROM sqlite_master ORDER BY type,name',
    );
    for (var i = 0; i < 2; i++) {
      await services.database.close();
      await _assertLegacy(services, original);
      expect(await _snapshot(await services.database.database), first);
      expect(
        await (await services.database.database).rawQuery(
          'SELECT type,name,tbl_name,sql FROM sqlite_master ORDER BY type,name',
        ),
        schema,
        reason: 'Opening V6 must not recreate or rerun its migration',
      );
    }
    await _assertConsumers(services, modern: false);
    await _assertConstraints(services);
  });

  test(
    'released format-1 V5 backup restores all records and attachment bytes',
    () async {
      final dir = await _directory();
      final path = '${dir.path}/released.db';
      final original = await createReleasedFixture(path);
      final backup = await createReleasedBackup(path, dir, original);
      final target = _services(
        '${dir.path}/restored.db',
        Directory('${dir.path}/restored-files'),
      );
      final safety = _safety(target);
      final inspection = await safety.inspectBackupFile(backup.path);
      expect(inspection.manifest.schemaVersion, 5);
      expect(inspection.manifest.backupFormatVersion, 1);
      expect(inspection.manifest.tableCounts, {
        for (final e in original.entries) e.key: e.value.length,
      });
      await safety.restoreBackupFromFile(backup.path);
      await _assertLegacy(target, original);
      await _assertAttachment(target);
      final source = _services(path, Directory('${dir.path}/source-files'));
      final expectedRequests = await _requests(source);
      expect(expectedRequests, isNotEmpty);
      expect(await _requests(target), expectedRequests);
      final persisted = await _snapshot(await target.database.database);
      await target.database.close();
      await _assertLegacy(target, original);
      await _assertAttachment(target);
      await _assertConsumers(target, modern: false);
      expect(await _requests(target), expectedRequests);
      expect(
        await _snapshot(await target.database.database),
        persisted,
        reason: 'Reading derived History, Insights, reports and schedules must not persist derived data',
      );
      await _assertConstraints(target);
    },
  );

  test('integrated V6 round trip preserves legacy and modern activity relationships', () async {
    final dir = await _directory();
    final path = '${dir.path}/source.db';
    final original = await createReleasedFixture(path);
    final source = _services(path, Directory('${dir.path}/files'));
    await _assertLegacy(source, original);
    final file = File('${source.attachmentRoot.path}/$fixtureAttachmentPath');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(fixtureBytes);
    final modern = await source.incomeService.createIncome(
      IncomeDraft(
        vehicleId: 'vehicle',
        categoryId: 'cat_income_delivery',
        eventDateTime: DateTime(2026, 1, 4, 12),
        amountMinor: 10000,
        activity: const IncomeActivity(
          type: IncomeActivityType.delivery,
          baseMinor: 8000,
          tipsMinor: 1000,
          travelMinor: 500,
          otherMinor: 500,
          distanceMm: 16093440,
          durationMinutes: 60,
          deliveryCount: 4,
          directCostsComplete: true,
        ),
        linkedExpenseIds: const ['expense'],
      ),
    );
    final before = await _snapshot(await source.database.database);
    final requests = await _requests(source);
    final backup = await _safety(source).createBackup(outputDirectory: dir);
    final target = _services(
      '${dir.path}/target.db',
      Directory('${dir.path}/target-files'),
    );
    final manifest = (await _safety(target).inspectBackupFile(backup.file.path))
        .manifest;
    expect(manifest.backupFormatVersion, DataSafetyService.backupFormatVersion);
    expect(manifest.schemaVersion, 7);
    await _safety(target).restoreBackupFromFile(backup.file.path);
    for (var i = 0; i < 2; i++) {
      await target.database.close();
      final db = await target.database.database;
      await _assertHealth(db);
      expect(await _snapshot(db), before);
      final restored = (await target.incomes.getById(modern.id))!;
      expect(restored.toMap(), modern.toMap());
      final costs = IncomeActivityExpenseRepository(target.database);
      expect((await costs.linked(modern.id)).map((e) => e.id), ['expense']);
      expect((await costs.earnings(restored)).directCostsMinor, 725);
      expect((await costs.earnings(restored)).netMinor, 9275);
      expect(
        await db.query('expenses'),
        before['expenses'],
        reason: 'Linking and restore must not duplicate or rewrite canonical expense',
      );
      expect(
        (await db.rawQuery('PRAGMA table_info(income_records)'))
            .map((r) => r['name']),
        isNot(contains('net_minor')),
      );
      await _assertAttachment(target);
      await _assertConsumers(target, modern: true);
      expect(await _requests(target), requests);
      expect(await _snapshot(db), before);
    }
    await _assertConstraints(target);
  });
}

Future<Directory> _directory() async {
  final dir = await Directory.systemTemp.createTemp('vehnora_release_compat_');
  addTearDown(() => dir.delete(recursive: true));
  return dir;
}

TestServices _services(String path, Directory attachments) {
  final database = AppDatabase(
    databaseFactory: databaseFactoryFfi,
    databasePath: path,
  );
  addTearDown(database.close);
  return TestServices(database, attachmentRoot: attachments);
}

DataSafetyService _safety(TestServices s) => DataSafetyService(
  database: s.database,
  attachmentStorage: ManagedAttachmentStorage(
    rootDirectory: () async => s.attachmentRoot,
  ),
  clock: () => DateTime.utc(2026, 12, 20, 12),
);

Future<void> _assertHealth(Database db) async {
  expect(await DatabaseMigrations.validateSchema(db), 7);
  expect(await db.rawQuery('PRAGMA foreign_keys'), [
    {'foreign_keys': 1},
  ]);
  expect(
    (await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'",
    )).map((r) => r['name']),
    unorderedEquals([
      ...fixtureTables,
      'income_activity_expenses',
      'reminder_actions',
      'app_meta',
    ]),
    reason: 'Only domain tables belong in this compatibility database',
  );
  expect(await db.rawQuery('PRAGMA integrity_check'), [
    {'integrity_check': 'ok'},
  ]);
  expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
}

Future<Map<String, List<Map<String, Object?>>>> _snapshot(Database db) async =>
    {
      for (final table in [...fixtureTables, 'income_activity_expenses'])
        table: await db.query(
          table,
          orderBy: table == 'app_settings'
              ? 'key'
              : table == 'income_activity_expenses'
              ? 'expense_id'
              : 'id',
        ),
    };

Future<void> _assertLegacy(
  TestServices s,
  Map<String, List<Map<String, Object?>>> original,
) async {
  final db = await s.database.database;
  await _assertHealth(db);
  for (final table in fixtureTables) {
    final rows = await db.query(table);
    expect(rows.length, original[table]!.length, reason: table);
    final key = table == 'app_settings' ? 'key' : 'id';
    for (final old in original[table]!) {
      final actual = rows.singleWhere((r) => r[key] == old[key]);
      for (final field in old.entries) {
        expect(
          actual[field.key],
          field.value,
          reason: '$table ${old[key]} ${field.key}',
        );
      }
    }
  }
  for (final id in ['income-legacy', 'income-archived-vehicle']) {
    final income = (await s.incomes.getById(id))!;
    expect(income.amountMinor, 12345);
    expect(income.activity.type, IncomeActivityType.simple);
    expect(income.activity.directCostsComplete, false);
    final row = (await db.query(
      'income_records',
      where: 'id = ?',
      whereArgs: [id],
    )).single;
    for (final name in [
      'base_amount_minor',
      'tips_minor',
      'travel_compensation_minor',
      'other_income_minor',
      'activity_distance_mm',
      'duration_minutes',
      'delivery_count',
      'reimbursement_rate_micros',
      'reimbursement_rate_unit',
    ]) {
      expect(row[name], isNull, reason: '$id $name must remain unknown');
    }
    final links = IncomeActivityExpenseRepository(s.database);
    expect(await links.linked(id), isEmpty);
    expect((await links.earnings(income)).netMinor, isNull);
  }
  expect(await db.query('income_activity_expenses'), isEmpty);
  expect(await s.settings.getSelectedVehicleId(), 'vehicle');
  expect(await s.settings.getThemeMode(), 'dark');
  expect(await s.settings.getLocalReminderNotificationsEnabled(), true);
  expect((await s.vehicles.getById('vehicle-archived'))!.isArchived, true);
  expect((await s.vehicles.listArchived()).map((v) => v.id), [
    'vehicle-archived',
  ]);
  expect((await s.vehicles.listActive()).map((v) => v.id), ['vehicle']);
}

Future<void> _assertAttachment(TestServices s) async {
  final attachment = (await s.attachments.getById('attachment'))!;
  expect(attachment.storedPath, fixtureAttachmentPath);
  final storage = ManagedAttachmentStorage(
    rootDirectory: () async => s.attachmentRoot,
  );
  expect(
    await File(await storage.resolveAbsolutePath(attachment.storedPath))
        .readAsBytes(),
    fixtureBytes,
  );
}

Future<void> _assertConsumers(TestServices s, {required bool modern}) async {
  final history = await s.activities.listForVehicle('vehicle');
  expect(
    history.map((r) => r.recordId),
    containsAll([
      'income-legacy',
      'expense',
      'service',
      'refuel-0',
      'refuel-1',
    ]),
  );
  expect(history.every((r) => r.vehicleId == 'vehicle'), true);
  expect(
    (await s.activities.listForVehicle('vehicle-archived'))
        .map((r) => r.recordId),
    contains('income-archived-vehicle'),
  );
  final insights = await s.insights.loadInsights(
    vehicleId: 'vehicle',
    range: AnalyticsDateRange.all,
    now: _now,
  );
  expect(insights.incomeMinor, modern ? 22345 : 12345);
  expect(
    insights.incomeActivities.map((r) => r.activity.type),
    modern
        ? containsAll([IncomeActivityType.simple, IncomeActivityType.delivery])
        : everyElement(IncomeActivityType.simple),
  );
  final report = await ReportRepository(s.database, clock: () => _now).load(
    ReportRequest(
      vehicleId: 'vehicle',
      range: AnalyticsDateRange.all,
      sections: ReportSection.values.toSet(),
      format: ReportFormat.xlsx,
    ),
  );
  expect(report.recordCount, greaterThan(0));
  expect(report.tables, isNotEmpty);
}

Future<void> _assertConstraints(TestServices s) async {
  final db = await s.database.database;
  final before = await _snapshot(db);
  // Both INSERT and subsequent vehicle reassignment guards must survive.
  await expectLater(
    db.insert('income_activity_expenses', {
      'income_id': 'income-archived-vehicle',
      'expense_id': 'expense',
      'created_at': fixtureStamp,
    }),
    throwsA(isA<DatabaseException>()),
  );
  final existing = await db.query('income_activity_expenses');
  if (existing.isEmpty) {
    await db.insert('income_activity_expenses', {
      'income_id': 'income-legacy',
      'expense_id': 'expense',
      'created_at': fixtureStamp,
    });
  }
  final owner = (await db.query('income_activity_expenses'))
      .single['income_id'];
  await expectLater(
    db.update(
      'income_records',
      {'vehicle_id': 'vehicle-archived'},
      where: 'id = ?',
      whereArgs: [owner],
    ),
    throwsA(isA<DatabaseException>()),
  );
  await expectLater(
    db.update(
      'expenses',
      {'vehicle_id': 'vehicle-archived'},
      where: 'id = ?',
      whereArgs: ['expense'],
    ),
    throwsA(isA<DatabaseException>()),
  );
  await expectLater(
    db.insert('income_activity_expenses', {
      'income_id': 'income-legacy',
      'expense_id': 'expense',
      'created_at': fixtureStamp,
    }),
    throwsA(isA<DatabaseException>()),
  );
  if (existing.isEmpty) await db.delete('income_activity_expenses');
  expect(await _snapshot(db), before);
  await _assertHealth(db);
}

Future<List<Object>> _requests(TestServices s) async {
  final scheduler = ReminderNotificationScheduler(
    client: const NoopLocalNotificationClient(),
    vehicleRepository: s.vehicles,
    odometerRepository: s.odometers,
    maintenanceItemService: s.maintenanceItemService,
    documentRepository: s.documents,
    clock: () => _now,
  );
  final requests = await scheduler.buildDateReminderRequests();
  expect(requests.every((r) => r.scheduledAt.isAfter(_now)), true);
  return requests
      .map((r) => (r.id, r.stableId, r.scheduledAt, r.title, r.body, r.payload))
      .toList();
}

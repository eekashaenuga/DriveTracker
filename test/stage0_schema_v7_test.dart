import 'dart:io';

import 'package:drivetracker/core/database/app_database.dart';
import 'package:drivetracker/core/database/database_migrations.dart';
import 'package:drivetracker/core/utilities/validation_exception.dart';
import 'package:drivetracker/features/daily_records/domain/fuel_entry_calculator.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/data_safety/data/app_meta_repository.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_item.dart';
import 'package:drivetracker/features/reminders/data/reminder_action_repository.dart';
import 'package:drivetracker/features/reminders/domain/reminder_action.dart';
import 'package:drivetracker/features/reminders/domain/reminder_notification_scheduler.dart';
import 'package:drivetracker/features/vehicles/data/vehicle_repository.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers/test_services.dart';
import 'notification_scheduler_test.dart' show FakeLocalNotificationClient;

void main() {
  group('Schema V7 shape', () {
    test('fresh install validates and has no onboarding marker', () async {
      final services = createTestServices();
      final db = await services.database.database;
      expect(await DatabaseMigrations.readSchemaVersion(db), 7);
      expect(await db.query('app_meta'), isEmpty);
      final columns = (await db.rawQuery('PRAGMA table_info(vehicles)'))
          .map((r) => r['name'])
          .toSet();
      expect(
        columns,
        containsAll(['currency_code', 'volume_unit', 'economy_unit']),
      );
    });

    test('new vehicles default to GBP, litres and UK MPG', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final stored = await services.vehicles.getById(vehicle.id);
      expect(stored!.currencyCode, 'GBP');
      expect(stored.volumeUnit, VolumeUnit.litres);
      expect(stored.economyUnit, EconomyUnit.ukMpg);
    });

    test('CHECK constraints reject unknown unit and mode values', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final db = await services.database.database;
      await expectLater(
        db.update('vehicles', {'volume_unit': 'pints'}),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.update('vehicles', {'currency_code': 'gbp'}),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.insert('reminder_actions', {
          'id': 'a',
          'vehicle_id': vehicle.id,
          'target_type': 'document',
          'target_id': 'd',
          'action': 'snoozed',
          'created_at': 1,
        }),
        throwsA(isA<DatabaseException>()),
        reason: 'snoozed requires snooze_until',
      );
    });

    test(
      'V6 database gets onboarding marker only when vehicles exist',
      () async {
        sqfliteFfiInit();
        final dir = await Directory.systemTemp.createTemp('dt_v7_onboard_');
        addTearDown(() => dir.delete(recursive: true));
        for (final withVehicle in [true, false]) {
          final path = p.join(dir.path, 'v6_$withVehicle.db');
          final old = await databaseFactoryFfi.openDatabase(
            path,
            options: OpenDatabaseOptions(
              version: 6,
              onCreate: DatabaseMigrations.createSchema,
            ),
          );
          if (withVehicle) {
            await old.insert('vehicles', {
              'id': 'v',
              'name': 'Car',
              'make': 'Ford',
              'model': 'Ka',
              'fuel_type': 'PETROL',
              'distance_unit': 'MILES',
              'created_at': '2026-01-01T00:00:00.000Z',
              'updated_at': '2026-01-01T00:00:00.000Z',
            });
          }
          await old.close();
          final database = AppDatabase(
            databaseFactory: databaseFactoryFfi,
            databasePath: path,
          );
          final db = await database.database;
          final meta = await db.query('app_meta');
          expect(meta.length, withVehicle ? 1 : 0);
          if (withVehicle) {
            final v = (await db.query('vehicles')).single;
            expect(v['currency_code'], 'GBP');
            expect(v['volume_unit'], 'L');
            expect(v['economy_unit'], 'mpg_uk');
            expect(
              v['updated_at'],
              '2026-01-01T00:00:00.000Z',
              reason: 'migration must not touch updated_at',
            );
          }
          await database.close();
        }
      },
    );
  });

  group('Currency lock', () {
    test('currency can change before any money record exists', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final updated = await services.vehicleService.updateVehicleCurrency(
        vehicle.id,
        'eur',
      );
      expect(updated.currencyCode, 'EUR');
    });

    test('currency is locked once a money record exists', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      await services.refuelService.createRefuel(
        _refuelDraft(vehicle, odometer: 70100),
      );
      await expectLater(
        services.vehicleService.updateVehicleCurrency(vehicle.id, 'EUR'),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.message,
            'message',
            VehicleRepository.currencyLockedMessage,
          ),
        ),
      );
      // The repository enforces the rule even if a caller skips the service.
      final stored = (await services.vehicles.getById(vehicle.id))!;
      final changed = Vehicle.fromMap({
        ...stored.toMap(),
        'currency_code': 'EUR',
      });
      await expectLater(
        services.vehicles.update(changed),
        throwsA(isA<ValidationException>()),
      );
      expect(
        (await services.vehicles.getById(vehicle.id))!.currencyCode,
        'GBP',
      );
    });

    test('editing a vehicle keeps its V7 settings', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      await services.vehicleService.updateVehicleCurrency(vehicle.id, 'EUR');
      await services.vehicleService.updateVehicle(
        vehicle.id,
        const VehicleDraft(
          name: 'Renamed',
          make: 'Ford',
          model: 'Focus',
          fuelType: FuelType.pluginHybrid,
          distanceUnit: DistanceUnit.miles,
        ),
      );
      final stored = (await services.vehicles.getById(vehicle.id))!;
      expect(stored.name, 'Renamed');
      expect(stored.fuelType, FuelType.pluginHybrid);
      expect(stored.currencyCode, 'EUR');
    });
  });

  group('Refuel entry mode', () {
    test('stores entry mode and keeps it when an edit omits it', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final refuel = await services.refuelService.createRefuel(
        _refuelDraft(
          vehicle,
          odometer: 70100,
          entryMode: RefuelEntryMode.litresTotal,
        ),
      );
      expect(
        (await services.refuels.getById(refuel.id))!.entryMode,
        RefuelEntryMode.litresTotal,
      );
      await services.refuelService.updateRefuel(
        refuel.id,
        _refuelDraft(vehicle, odometer: 70120),
      );
      expect(
        (await services.refuels.getById(refuel.id))!.entryMode,
        RefuelEntryMode.litresTotal,
      );
    });

    test('rounding rule is round-half-up on integers', () {
      // 40.5 L x 139.9p = 5665.95p -> 5666p
      expect(
        FuelEntryCalculator.calculateTotalCostMinor(
          volumeMillilitres: 40500,
          unitPriceMicrosPerLitre: 1399000,
        ),
        5666,
      );
      // exact half rounds up: 1 L x 0.5p = 0.5p -> 1p
      expect(
        FuelEntryCalculator.calculateTotalCostMinor(
          volumeMillilitres: 1000,
          unitPriceMicrosPerLitre: 5000,
        ),
        1,
      );
      expect(
        FuelEntryCalculator.calculateTotalCostMinor(
          volumeMillilitres: 1000,
          unitPriceMicrosPerLitre: 4999,
        ),
        0,
      );
      // price = total / litres: 5666p / 40.5 L = 139.9012...p
      expect(
        FuelEntryCalculator.calculateUnitPriceMicrosPerLitre(
          totalCostMinor: 5666,
          volumeMillilitres: 40500,
        ),
        1399012,
      );
      // litres = total / price: 5666p / 139.9p = 40.5004 L
      expect(
        FuelEntryCalculator.calculateVolumeMillilitres(
          totalCostMinor: 5666,
          unitPriceMicrosPerLitre: 1399000,
        ),
        40500,
      );
    });

    test('entry mode maps to the calculated field and back', () {
      for (final mode in RefuelEntryMode.values) {
        final calculated = FuelEntryCalculator.calculatedFieldFor(mode);
        final typed = FuelEntryField.values.where((f) => f != calculated);
        expect(FuelEntryCalculator.entryModeFor(typed), mode);
      }
    });
  });

  group('Reminder actions', () {
    test('suppresses rules for snooze and dismiss', () {
      final snooze = ReminderAction(
        id: 'a',
        vehicleId: 'v',
        targetType: ReminderTargetType.document,
        targetId: 'd',
        action: ReminderActionKind.snoozed,
        snoozeUntilEpochDay: EpochDay.fromLocalDate(DateTime(2026, 9, 10)),
        createdAt: DateTime.utc(2026, 9, 1),
      );
      final updated = DateTime.utc(2026, 1, 1);
      expect(
        snooze.suppresses(
          scheduledAt: DateTime(2026, 9, 9, 9),
          targetUpdatedAt: updated,
        ),
        isTrue,
      );
      expect(
        snooze.suppresses(
          scheduledAt: DateTime(2026, 9, 10, 9),
          targetUpdatedAt: updated,
        ),
        isFalse,
      );
      final dismiss = ReminderAction(
        id: 'b',
        vehicleId: 'v',
        targetType: ReminderTargetType.document,
        targetId: 'd',
        action: ReminderActionKind.dismissed,
        createdAt: DateTime.utc(2026, 9, 1),
      );
      expect(
        dismiss.suppresses(
          scheduledAt: DateTime(2026, 12, 1, 9),
          targetUpdatedAt: updated,
        ),
        isTrue,
      );
      expect(
        dismiss.suppresses(
          scheduledAt: DateTime(2026, 12, 1, 9),
          targetUpdatedAt: DateTime.utc(2026, 9, 2),
        ),
        isFalse,
        reason: 'a renewal/edit after dismissal resumes reminders',
      );
    });

    test('epoch day round-trips local dates', () {
      final day = EpochDay.fromLocalDate(DateTime(2026, 3, 29, 23, 30));
      expect(EpochDay.toLocalDate(day), DateTime(2026, 3, 29));
    });

    test('scheduler skips snoozed notifications then resumes', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final item = await _motItem(services, vehicle);
      final actions = ReminderActionRepository(services.database);
      final client = FakeLocalNotificationClient();
      final scheduler = _scheduler(services, client, actions);

      final before = await scheduler.buildDateReminderRequests();
      expect(before, hasLength(1));
      expect(before.single.scheduledAt, DateTime(2026, 9, 1, 9));

      await actions.insert(
        ReminderAction(
          id: 'snooze-1',
          vehicleId: vehicle.id,
          targetType: ReminderTargetType.maintenanceItem,
          targetId: item.id,
          action: ReminderActionKind.snoozed,
          snoozeUntilEpochDay: EpochDay.fromLocalDate(DateTime(2026, 9, 15)),
          createdAt: DateTime.utc(2026, 8, 31),
        ),
      );
      expect(await scheduler.buildDateReminderRequests(), isEmpty);

      // A later, shorter snooze replaces it: the 1 Sep reminder resumes.
      await actions.insert(
        ReminderAction(
          id: 'snooze-2',
          vehicleId: vehicle.id,
          targetType: ReminderTargetType.maintenanceItem,
          targetId: item.id,
          action: ReminderActionKind.snoozed,
          snoozeUntilEpochDay: EpochDay.fromLocalDate(DateTime(2026, 9, 1)),
          createdAt: DateTime.utc(2026, 8, 31, 1),
        ),
      );
      final resumed = await scheduler.buildDateReminderRequests();
      expect(resumed.single.stableId, before.single.stableId);
    });

    test('scheduler skips dismissed targets until they change', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final item = await _motItem(services, vehicle);
      final actions = ReminderActionRepository(services.database);
      final scheduler = _scheduler(
        services,
        FakeLocalNotificationClient(),
        actions,
      );
      await actions.insert(
        ReminderAction(
          id: 'dismiss',
          vehicleId: vehicle.id,
          targetType: ReminderTargetType.maintenanceItem,
          targetId: item.id,
          action: ReminderActionKind.dismissed,
          createdAt: item.updatedAt.add(const Duration(minutes: 1)),
        ),
      );
      expect(await scheduler.buildDateReminderRequests(), isEmpty);

      final db = await services.database.database;
      await db.update(
        'maintenance_items',
        {
          'updated_at': item.updatedAt
              .add(const Duration(days: 1))
              .toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [item.id],
      );
      expect(await scheduler.buildDateReminderRequests(), hasLength(1));
    });

    test('actions for one vehicle never affect another', () async {
      final services = createTestServices();
      final a = await _addVehicle(services, name: 'A');
      final b = await _addVehicle(services, name: 'B');
      final itemA = await _motItem(services, a);
      await _motItem(services, b);
      final actions = ReminderActionRepository(services.database);
      await actions.insert(
        ReminderAction(
          id: 'dismiss-a',
          vehicleId: a.id,
          targetType: ReminderTargetType.maintenanceItem,
          targetId: itemA.id,
          action: ReminderActionKind.dismissed,
          createdAt: DateTime.utc(2026, 8, 1),
        ),
      );
      final requests = await _scheduler(
        services,
        FakeLocalNotificationClient(),
        actions,
      ).buildDateReminderRequests();
      expect(requests, hasLength(1));
      expect(requests.single.title, isNotEmpty);
      expect(requests.single.body, startsWith('B:'));
    });
  });

  group('App meta and backup status', () {
    test('unknown last backup is reported honestly', () async {
      final services = createTestServices();
      await _addVehicle(services);
      final meta = AppMetaRepository(services.database);
      final status = await meta.backupStatus();
      expect(status.lastBackupAt, isNull);
      expect(status.recordsChangedSinceBackup, isNull);
      expect(status.changedLabel, 'No backup made with this version yet');
      expect(status.reminderInterval, BackupReminderInterval.monthly);
    });

    test('counts rows changed since the last backup', () async {
      final services = createTestServices();
      final vehicle = await _addVehicle(services);
      final meta = AppMetaRepository(services.database);
      // Test clocks run in January 2026; back up "after" that.
      await meta.recordSuccessfulBackup(DateTime.utc(2026, 2, 1));
      var status = await meta.backupStatus();
      expect(status.recordsChangedSinceBackup, 0);
      expect(status.lastBackupRecordCount, 2, reason: 'vehicle + odometer');

      final db = await services.database.database;
      await db.update(
        'vehicles',
        {'updated_at': '2026-02-02T00:00:00.000Z'},
        where: 'id = ?',
        whereArgs: [vehicle.id],
      );
      status = await meta.backupStatus();
      expect(status.recordsChangedSinceBackup, 1);
      expect(status.changedLabel, '1 record changed since your last backup');
    });
  });
}

ReminderNotificationScheduler _scheduler(
  TestServices services,
  FakeLocalNotificationClient client,
  ReminderActionRepository actions,
) {
  return ReminderNotificationScheduler(
    client: client,
    vehicleRepository: services.vehicles,
    odometerRepository: services.odometers,
    maintenanceItemService: services.maintenanceItemService,
    documentRepository: services.documents,
    clock: () => DateTime(2026, 9, 1, 8),
    reminderActionRepository: actions,
  );
}

Future<MaintenanceItem> _motItem(TestServices services, Vehicle vehicle) async {
  final item = await services.maintenanceItemService.createMaintenanceItem(
    MaintenanceItemDraft(
      vehicleId: vehicle.id,
      name: 'MOT',
      timeIntervalDays: 365,
      dateWarningDays: 30,
    ),
  );
  await services.serviceRecordService.createBaselineCompletion(
    item: item,
    eventDateTime: DateTime(2025, 10, 1, 12),
    odometer: 70000,
  );
  return (await services.maintenanceItems.getById(item.id))!;
}

Future<Vehicle> _addVehicle(TestServices services, {String name = 'Commuter'}) {
  return services.vehicleService.addVehicle(
    VehicleDraft(
      name: name,
      make: 'Ford',
      model: 'Focus',
      currentOdometer: 70000,
      fuelType: FuelType.petrol,
      distanceUnit: DistanceUnit.miles,
    ),
  );
}

RefuelDraft _refuelDraft(
  Vehicle vehicle, {
  required int odometer,
  RefuelEntryMode? entryMode,
}) {
  return RefuelDraft(
    vehicleId: vehicle.id,
    eventDateTime: DateTime.utc(2026, 1, 3, 10),
    odometer: odometer,
    fuelType: FuelType.petrol,
    totalCostMinor: 6000,
    volumeMillilitres: 40000,
    unitPriceMicrosPerLitre: 1500000,
    isFullTank: true,
    missedPreviousRefuel: false,
    entryMode: entryMode,
  );
}

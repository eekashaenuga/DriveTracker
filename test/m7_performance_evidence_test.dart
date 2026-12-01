import 'package:drivetracker/app/app_controller.dart';
import 'package:drivetracker/features/daily_records/data/refuel_repository.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/home/data/home_repository.dart';
import 'package:drivetracker/features/maintenance/data/service_record_repository.dart';
import 'package:drivetracker/features/maintenance/domain/service_record.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_item.dart';
import 'package:drivetracker/features/odometer/domain/odometer_entry.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_details_screen.dart';
import 'package:drivetracker/shared/widgets/dt_activity_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'helpers/report_fixture.dart';

import 'package:provider/provider.dart';

import 'm7_reliability_test.dart' show waitFor;

class RefuelCount extends RefuelRepository {
  RefuelCount(super.database);
  int calls = 0, records = 0;
  @override
  Future<List<Refuel>> listForVehicle(
    String id, {
    int? limit,
    bool ascending = false,
    DatabaseExecutor? executor,
  }) async {
    calls++;
    final result = await super.listForVehicle(
      id,
      limit: limit,
      ascending: ascending,
      executor: executor,
    );
    records += result.length;
    return result;
  }
}

class CompletionCount extends ServiceRecordRepository {
  CompletionCount(super.database);
  int calls = 0, batchCalls = 0;
  @override
  Future<Map<String, List<MaintenanceCompletion>>>
  completionsForMaintenanceItems(
    String vehicleId,
    Iterable<String> itemIds, {
    DatabaseExecutor? executor,
  }) {
    batchCalls++;
    return super.completionsForMaintenanceItems(
      vehicleId,
      itemIds,
      executor: executor,
    );
  }

  @override
  Future<List<MaintenanceCompletion>> completionsForMaintenanceItem(
    String vehicleId,
    String itemId, {
    DatabaseExecutor? executor,
  }) {
    calls++;
    return super.completionsForMaintenanceItem(
      vehicleId,
      itemId,
      executor: executor,
    );
  }
}

class DetailCount extends DriveTrackerController {
  DetailCount({required super.database}) : super(clock: () => reportNow);
  int fetched = 0;
  @override
  Future<List<OdometerEntry>> odometerEntriesForVehicle(String id) async {
    final rows = await super.odometerEntriesForVehicle(id);
    fetched = rows.length;
    return rows;
  }
}

void main() {
  test('Home reads a bounded refuel window and batches completions', () async {
    final (s, id) = await reportFixture();
    final db = await s.database.database;
    final original = (await db.query('refuels')).first;
    await db.transaction((t) async {
      for (var i = 0; i < 1000; i++) {
        await t.insert('refuels', {
          ...original,
          'id': 'sample$i',
          'odometer': 2000 + i,
        });
      }
      for (var i = 0; i < 20; i++) {
        await t.insert(
          'maintenance_items',
          MaintenanceItem(
            id: 'sample$i',
            vehicleId: id,
            name: 'Tracked item $i',
            mileageInterval: 10000,
            mileageWarning: 1000,
            dateWarningDays: 30,
            reminderEnabled: true,
            isArchived: false,
            createdAt: reportNow,
            updatedAt: reportNow,
          ).toMap(),
        );
      }
    });
    final fuel = RefuelCount(s.database),
        completions = CompletionCount(s.database);
    final home = HomeRepository(
      documentRepository: s.documents,
      vehicleRepository: s.vehicles,
      odometerRepository: s.odometers,
      refuelRepository: fuel,
      financialSummaryRepository: s.financialSummary,
      activityRepository: s.activities,
      maintenanceItemRepository: s.maintenanceItems,
      serviceRecordRepository: completions,
    );
    final dashboard = await home.getVehicleDashboard(id, now: reportNow);
    expect(dashboard.vehicle.id, id);
    // Stage 0 §3: no full-history refuel read, one batched completion query.
    expect(fuel.calls, greaterThanOrEqualTo(1));
    expect(fuel.records, lessThan(1005));
    expect(completions.calls, 0);
    expect(completions.batchCalls, 1);
    debugPrint(
      'HOME: ${fuel.calls} bounded refuel queries read ${fuel.records} of 1005 refuels; '
      '${completions.batchCalls} batched completion query for 20 items.',
    );
  });
  testWidgets('Vehicle Details already limits the preview from 501 readings', (
    t,
  ) async {
    late DetailCount c;
    await t.runAsync(() async {
      final (s, id) = await reportFixture();
      final db = await s.database.database;
      await db.transaction((tx) async {
        for (var i = 0; i < 500; i++) {
          await tx.insert(
            'odometer_entries',
            OdometerEntry(
              id: 'reading$i',
              vehicleId: id,
              odometer: 2000 + i,
              eventDateTime: reportNow,
              sourceType: OdometerSourceType.manual,
              createdAt: reportNow,
              updatedAt: reportNow,
            ).toMap(),
          );
        }
      });
      c = DetailCount(database: s.database);
      await c.initialize();
    });
    addTearDown(c.dispose);
    // This controller uses the real read path; mount only needs the base provider.
    await t.binding.setSurfaceSize(const Size(360, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ChangeNotifierProvider<DriveTrackerController>.value(
        value: c,
        child: MaterialApp(
          home: VehicleDetailsScreen(vehicleId: c.selectedVehicle!.id),
        ),
      ),
    );
    await waitFor(t, () => c.fetched == 20);
    for (
      var i = 0;
      i < 15 && find.byType(DTActivityRow).evaluate().isEmpty;
      i++
    ) {
      await t.drag(
        find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
        const Offset(0, -200),
      );
      await t.pump();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 30)),
      );
      await t.pump();
    }
    final mounted = find.byType(DTActivityRow).evaluate().length;
    debugPrint(
      'DETAIL LIST: fetched=${c.fetched}, mounted row elements=$mounted from 501 database readings. Existing preview is capped at 20 and its delegate is lazy.',
    );
    expect(mounted, greaterThan(0));
    expect(mounted, lessThan(25));
    expect(t.takeException(), isNull);
  });
}

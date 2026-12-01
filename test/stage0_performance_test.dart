import 'package:drivetracker/core/calculations/analytics_date_range.dart';
import 'package:drivetracker/features/daily_records/domain/history_filter.dart';
import 'package:drivetracker/features/home/domain/vehicle_dashboard.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fixtures/legacy_home/legacy_home_repository.dart';
import 'helpers/test_services.dart';
import 'helpers/ten_year_dataset.dart';

/// Stage 0 §3 benchmark on the 10-year synthetic dataset.
///
/// The ceilings are deliberately generous so CI only catches large
/// regressions; the precise numbers go into docs/stage0/STAGE0_REPORT.md.
void main() {
  late TestServices s;
  late TenYearDataset data;

  setUpAll(() async {
    s = await createFileBackedTestServices();
    data = await seedTenYearDataset(await s.database.database);
  });

  LegacyHomeRepository legacy() => LegacyHomeRepository(
    documentRepository: s.documents,
    vehicleRepository: s.vehicles,
    odometerRepository: s.odometers,
    refuelRepository: s.refuels,
    financialSummaryRepository: s.financialSummary,
    activityRepository: s.activities,
    maintenanceItemRepository: s.maintenanceItems,
    serviceRecordRepository: s.serviceRecords,
  );

  test('dataset has the planned shape', () {
    expect(data.counts['refuels'], 1500);
    expect(data.counts['expenses'], 600);
    expect(data.counts['services'], 120);
    expect(data.counts['service_items'], greaterThanOrEqualTo(399));
    expect(data.counts['income_records'], 2000);
    expect(data.counts['documents'], 300);
    expect(data.counts['attachments'], 150);
  });

  test('Home dashboard is identical to the V1.2 implementation', () async {
    for (final id in data.vehicleIds) {
      final before = await legacy().getVehicleDashboard(id, now: tenYearNow);
      final after = await s.homeRepository.getVehicleDashboard(
        id,
        now: tenYearNow,
      );
      expect(dashboardSnapshot(after), dashboardSnapshot(before), reason: id);
    }
  });

  test(
    'category spend and batched completions match per-item queries',
    () async {
      for (final id in data.vehicleIds) {
        final start = DateTime(2025, 1);
        final end = DateTime(2026, 1);
        final byCategory = await s.financialSummary.spendByCategoryBetween(
          id,
          startInclusive: start,
          endExclusive: end,
        );
        expect(
          byCategory.values.fold<int>(0, (a, b) => a + b),
          await s.financialSummary.spendingForVehicleBetween(
            id,
            startInclusive: start,
            endExclusive: end,
          ),
        );
        final items = await s.maintenanceItems.listForVehicle(
          id,
          includeArchived: true,
        );
        final batched = await s.serviceRecords.completionsForMaintenanceItems(
          id,
          items.map((i) => i.id),
        );
        for (final item in items) {
          final single = await s.serviceRecords.completionsForMaintenanceItem(
            id,
            item.id,
          );
          expect(
            [for (final c in batched[item.id]!) c.serviceItemId],
            [for (final c in single) c.serviceItemId],
          );
        }
      }
    },
  );

  test('benchmark: Home, History first page and Insights all time', () async {
    final id = data.vehicleIds.first;
    final legacyHome = await _median(
      () => legacy().getVehicleDashboard(id, now: tenYearNow),
    );
    final home = await _median(
      () => s.homeRepository.getVehicleDashboard(id, now: tenYearNow),
    );
    final history = await _median(
      () => s.activities.page(HistoryFilter(vehicleId: id), now: tenYearNow),
    );
    final insights = await _median(
      () => s.insights.loadInsights(
        vehicleId: id,
        range: AnalyticsDateRange.all,
        now: tenYearNow,
      ),
    );
    final speedup = legacyHome.inMicroseconds / home.inMicroseconds;
    debugPrint(
      'STAGE0 BENCHMARK (median of 5): '
      'home_legacy=${_ms(legacyHome)} home=${_ms(home)} '
      'speedup=${speedup.toStringAsFixed(1)}x '
      'history_first_page=${_ms(history)} insights_all_time=${_ms(insights)}',
    );
    // Acceptance (§3.4): ≥5× faster than baseline OR under 100 ms total.
    expect(
      speedup >= 5 || home < const Duration(milliseconds: 100),
      isTrue,
      reason: 'home=${_ms(home)} legacy=${_ms(legacyHome)}',
    );
    // Generous CI ceilings for large regressions.
    expect(home, lessThan(const Duration(seconds: 2)));
    expect(history, lessThan(const Duration(seconds: 2)));
    expect(insights, lessThan(const Duration(seconds: 10)));
  });
}

String _ms(Duration d) => '${(d.inMicroseconds / 1000).toStringAsFixed(1)}ms';

Future<Duration> _median(Future<Object?> Function() run) async {
  await run(); // warm-up
  final samples = <Duration>[];
  for (var i = 0; i < 5; i++) {
    final watch = Stopwatch()..start();
    await run();
    samples.add(watch.elapsed);
  }
  samples.sort();
  return samples[2];
}

/// Comparable view of every value the Home screen renders.
Map<String, Object?> dashboardSnapshot(VehicleDashboard d) {
  final interval = d.latestFuelEconomyInterval;
  final maintenance = d.nextMaintenanceAttention;
  final document = d.nextDocumentAttention;
  return {
    'vehicle': d.vehicle.id,
    'odometer': d.currentOdometer,
    'recentOdometer': [for (final e in d.recentOdometerEntries) e.id],
    'monthSpend': d.monthSpendMinor,
    'latestPrice': d.latestFuelPriceMicrosPerLitre,
    'economy': interval == null
        ? null
        : [
            interval.startRefuel.id,
            interval.endRefuel.id,
            interval.distance,
            interval.volumeMillilitres,
            interval.ukMpg,
          ],
    'recentActivity': [
      for (final a in d.recentActivity)
        '${a.type.name}:${a.recordId}:${a.amountMinor}',
    ],
    'maintenance': maintenance == null
        ? null
        : [
            maintenance.item.id,
            maintenance.state.name,
            maintenance.nextDateDue?.toIso8601String(),
            maintenance.nextMileageDue,
            maintenance.completions.length,
          ],
    'document': document == null
        ? null
        : [document.document.id, document.state.name, document.daysRemaining],
    'trend': [
      for (final m in d.spendingTrend)
        '${m.month.toIso8601String()}=${m.amountMinor}',
    ],
  };
}

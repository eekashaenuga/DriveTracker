import '../domain/monthly_spending.dart';
import '../domain/refuel.dart';
import 'expense_repository.dart';
import 'refuel_repository.dart';
import '../../maintenance/data/service_record_repository.dart';

class FinancialSummaryRepository {
  FinancialSummaryRepository({
    required this.refuelRepository,
    required this.expenseRepository,
    required this.serviceRecordRepository,
  });

  final RefuelRepository refuelRepository;
  final ExpenseRepository expenseRepository;
  final ServiceRecordRepository serviceRecordRepository;

  Future<int> monthSpendForVehicle(String vehicleId, {DateTime? now}) async {
    final localNow = (now ?? DateTime.now()).toLocal();
    final start = DateTime(localNow.year, localNow.month);
    final end = DateTime(localNow.year, localNow.month + 1);

    return spendingForVehicleBetween(
      vehicleId,
      startInclusive: start,
      endExclusive: end,
    );
  }

  Future<int> spendingForVehicleBetween(
    String vehicleId, {
    required DateTime startInclusive,
    required DateTime endExclusive,
  }) async {
    final fuelSpend = await refuelRepository.spendingForVehicleBetween(
      vehicleId,
      startInclusive: startInclusive,
      endExclusive: endExclusive,
    );
    final expenseSpend = await expenseRepository.spendingForVehicleBetween(
      vehicleId,
      startInclusive: startInclusive,
      endExclusive: endExclusive,
    );
    final serviceSpend = await serviceRecordRepository
        .spendingForVehicleBetween(
          vehicleId,
          startInclusive: startInclusive,
          endExclusive: endExclusive,
        );
    return fuelSpend + expenseSpend + serviceSpend;
  }

  Future<List<MonthlySpending>> spendingTrendForVehicle(
    String vehicleId, {
    DateTime? now,
    int monthCount = 6,
  }) async {
    if (monthCount <= 0) {
      return const [];
    }

    final localNow = (now ?? DateTime.now()).toLocal();
    final currentMonth = DateTime(localNow.year, localNow.month);
    final trend = <MonthlySpending>[];
    for (var index = monthCount - 1; index >= 0; index -= 1) {
      final month = DateTime(currentMonth.year, currentMonth.month - index);
      final nextMonth = DateTime(month.year, month.month + 1);
      trend.add(
        MonthlySpending(
          month: month,
          amountMinor: await spendingForVehicleBetween(
            vehicleId,
            startInclusive: month,
            endExclusive: nextMonth,
          ),
        ),
      );
    }
    return trend;
  }

  /// Same result as [spendingTrendForVehicle] (the last bucket is also
  /// [monthSpendForVehicle]) using three queries instead of 3 × [monthCount].
  Future<List<MonthlySpending>> spendingTrendForVehicleBatched(
    String vehicleId, {
    DateTime? now,
    int monthCount = 6,
  }) async {
    if (monthCount <= 0) {
      return const [];
    }
    final localNow = (now ?? DateTime.now()).toLocal();
    final currentMonth = DateTime(localNow.year, localNow.month);
    final boundaries = [
      for (var index = monthCount - 1; index >= -1; index -= 1)
        DateTime(currentMonth.year, currentMonth.month - index),
    ];
    final fuel = await refuelRepository.spendingBucketsForVehicle(
      vehicleId,
      boundaries,
    );
    final expense = await expenseRepository.spendingBucketsForVehicle(
      vehicleId,
      boundaries,
    );
    final service = await serviceRecordRepository.spendingBucketsForVehicle(
      vehicleId,
      boundaries,
    );
    return [
      for (var i = 0; i < monthCount; i++)
        MonthlySpending(
          month: boundaries[i],
          amountMinor: fuel[i] + expense[i] + service[i],
        ),
    ];
  }

  /// Spend in a range grouped by source: `fuel`, `service`, and one entry per
  /// expense category id. Zero-spend groups are omitted. One query.
  Future<Map<String, int>> spendByCategoryBetween(
    String vehicleId, {
    required DateTime startInclusive,
    required DateTime endExclusive,
  }) async {
    final db = await refuelRepository.database.database;
    final start = startInclusive.toUtc().toIso8601String();
    final end = endExclusive.toUtc().toIso8601String();
    final rows = await db.rawQuery(
      '''
      SELECT 'fuel' AS grp, SUM(total_cost_minor) AS total FROM refuels
        WHERE vehicle_id = ?1 AND event_datetime >= ?2 AND event_datetime < ?3
      UNION ALL
      SELECT 'service', SUM(total_cost_minor) FROM services
        WHERE vehicle_id = ?1 AND is_baseline = 0
          AND event_datetime >= ?2 AND event_datetime < ?3
      UNION ALL
      SELECT category_id, SUM(amount_minor) FROM expenses
        WHERE vehicle_id = ?1 AND event_datetime >= ?2 AND event_datetime < ?3
        GROUP BY category_id
      ''',
      [vehicleId, start, end],
    );
    return {
      for (final row in rows)
        if ((row['total'] as int? ?? 0) > 0)
          row['grp'] as String: row['total'] as int,
    };
  }

  Future<Refuel?> latestRefuelForVehicle(String vehicleId) {
    return refuelRepository.latestForVehicle(vehicleId);
  }
}

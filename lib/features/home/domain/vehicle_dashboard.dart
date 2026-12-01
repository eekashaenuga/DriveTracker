import '../../documents/domain/vehicle_document.dart';
import '../../daily_records/domain/daily_activity.dart';
import '../../daily_records/domain/fuel_economy_calculator.dart';
import '../../daily_records/domain/income.dart';
import '../../daily_records/domain/monthly_spending.dart';
import '../../daily_records/domain/refuel.dart';
import '../../maintenance/domain/maintenance_reminder.dart';
import '../../odometer/domain/odometer_entry.dart';
import '../../vehicles/domain/vehicle.dart';
import 'coming_up.dart';

/// This calendar month's recorded spend, split for the Home stat card.
class MonthSpend {
  const MonthSpend({
    required this.monthStart,
    required this.fuelMinor,
    required this.otherMinor,
  });

  final DateTime monthStart;
  final int fuelMinor;
  final int otherMinor;

  /// Known zero when nothing was recorded this month.
  int get totalMinor => fuelMinor + otherMinor;

  /// Builds from `spendByCategoryBetween`: `fuel` is fuel, everything else
  /// (service and every expense category) is "other".
  factory MonthSpend.fromCategories(
    DateTime monthStart,
    Map<String, int> byCategory,
  ) {
    var fuel = 0, other = 0;
    byCategory.forEach((key, value) {
      if (key == 'fuel') {
        fuel += value;
      } else {
        other += value;
      }
    });
    return MonthSpend(monthStart: monthStart, fuelMinor: fuel, otherMinor: other);
  }
}

class VehicleDashboard {
  const VehicleDashboard({
    this.nextDocumentAttention,
    required this.vehicle,
    required this.currentOdometer,
    required this.recentOdometerEntries,
    required this.monthSpendMinor,
    required this.latestFuelPriceMicrosPerLitre,
    required this.latestFuelEconomyInterval,
    required this.recentActivity,
    required this.nextMaintenanceAttention,
    required this.spendingTrend,
    this.latestOdometerReading,
    this.monthSpend,
    this.economySummary,
    this.comingUp = const [],
    this.latestRefuel,
    this.latestTemplatedIncome,
    this.hasRecords = false,
  });

  bool get showDocumentAttention {
    final document = nextDocumentAttention;
    final maintenance = nextMaintenanceAttention;
    if (document == null) return false;
    if (maintenance == null) return true;
    final severity = document.state.severity.compareTo(
      maintenance.state.severity,
    );
    return severity > 0 ||
        (severity == 0 &&
            document.daysRemaining < (maintenance.daysRemaining ?? (1 << 30)));
  }

  final DocumentExpiryReminder? nextDocumentAttention;
  final Vehicle vehicle;
  final int? currentOdometer;
  final List<OdometerEntry> recentOdometerEntries;
  final int monthSpendMinor;
  final int? latestFuelPriceMicrosPerLitre;
  final FuelEconomyInterval? latestFuelEconomyInterval;
  final List<DailyActivity> recentActivity;
  final MaintenanceReminder? nextMaintenanceAttention;
  final List<MonthlySpending> spendingTrend;

  /// The highest reading and its source, for "From refuel · 2 days ago".
  final OdometerEntry? latestOdometerReading;
  final MonthSpend? monthSpend;
  final FuelEconomySummary? economySummary;

  /// Up to three rows for Home's "Coming up" card.
  final List<ComingUpItem> comingUp;

  /// For the Add sheet's "Repeat a recent one".
  final Refuel? latestRefuel;

  /// The latest income that used an activity template (not "Simple").
  final Income? latestTemplatedIncome;

  /// Any refuel, expense, earnings or service. The starting odometer reading
  /// and maintenance baselines do not count, so a new vehicle shows
  /// "Add your first refuel".
  final bool hasRecords;
}

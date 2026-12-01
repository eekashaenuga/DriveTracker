import '../../documents/data/document_repository.dart';
import '../../documents/domain/vehicle_document.dart';
import '../../../core/utilities/validation_exception.dart';
import '../../daily_records/data/activity_repository.dart';
import '../../daily_records/data/financial_summary_repository.dart';
import '../../daily_records/data/income_repository.dart';
import '../../daily_records/data/refuel_repository.dart';
import '../../daily_records/domain/fuel_economy_calculator.dart';
import '../../maintenance/data/maintenance_item_repository.dart';
import '../../maintenance/data/service_record_repository.dart';
import '../../maintenance/domain/maintenance_reminder.dart';
import '../../maintenance/domain/maintenance_reminder_engine.dart';
import '../../odometer/data/odometer_repository.dart';
import '../../vehicles/data/vehicle_repository.dart';
import '../../vehicles/domain/vehicle.dart';
import '../domain/coming_up.dart';
import '../domain/vehicle_dashboard.dart';

class HomeRepository {
  HomeRepository({
    this.documentRepository,
    this.incomeRepository,
    required this.vehicleRepository,
    required this.odometerRepository,
    required this.refuelRepository,
    required this.financialSummaryRepository,
    required this.activityRepository,
    required this.maintenanceItemRepository,
    required this.serviceRecordRepository,
    MaintenanceReminderEngine? reminderEngine,
  }) : _reminderEngine = reminderEngine ?? const MaintenanceReminderEngine();

  final DocumentRepository? documentRepository;
  final IncomeRepository? incomeRepository;
  final VehicleRepository vehicleRepository;
  final OdometerRepository odometerRepository;
  final RefuelRepository refuelRepository;
  final FinancialSummaryRepository financialSummaryRepository;
  final ActivityRepository activityRepository;
  final MaintenanceItemRepository maintenanceItemRepository;
  final ServiceRecordRepository serviceRecordRepository;
  final MaintenanceReminderEngine _reminderEngine;

  Future<VehicleDashboard> getVehicleDashboard(
    String vehicleId, {
    DateTime? now,
  }) async {
    final vehicle = await vehicleRepository.getById(vehicleId);
    if (vehicle == null) {
      throw const ValidationException(['Vehicle not found.']);
    }
    final asOf = now ?? DateTime.now();

    // The highest reading (same value as MAX(odometer)) plus its source.
    final latestReading = await odometerRepository.latestReadingForVehicle(
      vehicleId,
    );
    final currentOdometer = latestReading?.odometer;
    final recentOdometerEntries = await odometerRepository.recentForVehicle(
      vehicleId,
      limit: 6,
    );
    // Six month buckets in three queries; the last bucket is this month.
    final spendingTrend = await financialSummaryRepository
        .spendingTrendForVehicleBatched(vehicleId, now: asOf);
    final monthSpendMinor = spendingTrend.last.amountMinor;
    final latestRefuel = await financialSummaryRepository
        .latestRefuelForVehicle(vehicleId);
    final economySummary = await _economySummary(
      vehicleId,
      vehicle.distanceUnit,
    );
    final latestFuelEconomyInterval = economySummary?.latest;
    final monthStart = DateTime(asOf.year, asOf.month);
    final monthSpend = MonthSpend.fromCategories(
      monthStart,
      await financialSummaryRepository.spendByCategoryBetween(
        vehicleId,
        startInclusive: monthStart,
        endExclusive: DateTime(asOf.year, asOf.month + 1),
      ),
    );
    final recentActivity = await activityRepository.listForVehicle(
      vehicleId,
      limit: 5,
    );
    final maintenanceItems = await maintenanceItemRepository.listForVehicle(
      vehicleId,
    );
    final completionsByItem = await serviceRecordRepository
        .completionsForMaintenanceItems(
          vehicleId,
          maintenanceItems.map((item) => item.id),
        );
    final reminders = <MaintenanceReminder>[];
    for (final item in maintenanceItems) {
      final completions = completionsByItem[item.id]!;
      reminders.add(
        _reminderEngine.evaluate(
          item: item,
          completions: completions,
          currentOdometer: currentOdometer,
          asOf: asOf,
        ),
      );
    }
    final nextMaintenanceAttention = _homeMaintenanceAttention(reminders);
    final documents =
        await documentRepository?.activeExpiringForVehicle(vehicleId) ??
        <VehicleDocument>[];
    final documentReminders =
        documents
            .map(
              (d) => DocumentExpiryReminder.evaluate(document: d, asOf: asOf),
            )
            .where((r) => r.needsAttention)
            .toList()
          ..sort((a, b) {
            final severity = b.state.severity.compareTo(a.state.severity);
            return severity == 0
                ? a.daysRemaining.compareTo(b.daysRemaining)
                : severity;
          });
    final nextDocumentAttention = documentReminders.firstOrNull;
    final undatedDocuments =
        await documentRepository?.activeUndatedForVehicle(vehicleId) ??
        <VehicleDocument>[];
    final comingUp = ComingUpItem.build(
      reminders: reminders,
      datedDocuments: documents,
      undatedDocuments: undatedDocuments,
      asOf: asOf,
    );
    final latestTemplatedIncome = await incomeRepository
        ?.latestTemplatedForVehicle(vehicleId);

    return VehicleDashboard(
      vehicle: vehicle,
      currentOdometer: currentOdometer,
      recentOdometerEntries: recentOdometerEntries,
      monthSpendMinor: monthSpendMinor,
      latestFuelPriceMicrosPerLitre: latestRefuel?.unitPriceMicrosPerLitre,
      latestFuelEconomyInterval: latestFuelEconomyInterval,
      recentActivity: recentActivity,
      nextMaintenanceAttention: nextMaintenanceAttention,
      nextDocumentAttention: nextDocumentAttention,
      spendingTrend: spendingTrend,
      latestOdometerReading: latestReading,
      monthSpend: monthSpend,
      economySummary: economySummary,
      comingUp: comingUp,
      latestRefuel: latestRefuel,
      latestTemplatedIncome: latestTemplatedIncome,
      hasRecords: await vehicleRepository.hasMoneyRecords(vehicleId),
    );
  }

  /// The latest full-to-full interval and a recent average, without reading
  /// the whole history.
  Future<FuelEconomySummary?> _economySummary(
    String vehicleId,
    DistanceUnit distanceUnit,
  ) {
    return FuelEconomyCalculator.latestSummaryPaged(
      newestFirst: (limit) =>
          refuelRepository.listForVehicle(vehicleId, limit: limit),
      distanceUnit: distanceUnit,
    );
  }

  MaintenanceReminder? _homeMaintenanceAttention(
    Iterable<MaintenanceReminder> reminders,
  ) {
    final sorted = _reminderEngine.sortByUrgency(
      reminders.where((reminder) => reminder.shouldShowAsReminder),
    );
    for (final reminder in sorted) {
      if (reminder.state.severity >=
          MaintenanceReminderState.upcoming.severity) {
        return reminder;
      }
    }
    return sorted
        .where((r) => r.state == MaintenanceReminderState.setupNeeded)
        .firstOrNull;
  }
}

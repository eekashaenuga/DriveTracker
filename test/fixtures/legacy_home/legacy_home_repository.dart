// Frozen copy of lib/features/home/data/home_repository.dart from tag v1.2.0.
// Used only as the parity and benchmark baseline for Stage 0 Section 3.
// Do not update it to match production code.
import 'package:drivetracker/features/documents/data/document_repository.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/core/utilities/validation_exception.dart';
import 'package:drivetracker/features/daily_records/data/activity_repository.dart';
import 'package:drivetracker/features/daily_records/data/financial_summary_repository.dart';
import 'package:drivetracker/features/daily_records/data/refuel_repository.dart';
import 'package:drivetracker/features/daily_records/domain/fuel_economy_calculator.dart';
import 'package:drivetracker/features/maintenance/data/maintenance_item_repository.dart';
import 'package:drivetracker/features/maintenance/data/service_record_repository.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_reminder.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_reminder_engine.dart';
import 'package:drivetracker/features/odometer/data/odometer_repository.dart';
import 'package:drivetracker/features/vehicles/data/vehicle_repository.dart';
import 'package:drivetracker/features/home/domain/vehicle_dashboard.dart';

class LegacyHomeRepository {
  LegacyHomeRepository({
    this.documentRepository,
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

    final currentOdometer = await odometerRepository.currentOdometerForVehicle(
      vehicleId,
    );
    final recentOdometerEntries = await odometerRepository.recentForVehicle(
      vehicleId,
      limit: 6,
    );
    final monthSpendMinor = await financialSummaryRepository
        .monthSpendForVehicle(vehicleId, now: asOf);
    final spendingTrend = await financialSummaryRepository
        .spendingTrendForVehicle(vehicleId, now: asOf);
    final latestRefuel = await financialSummaryRepository
        .latestRefuelForVehicle(vehicleId);
    final refuels = await refuelRepository.listForVehicle(
      vehicleId,
      ascending: true,
    );
    final latestFuelEconomyInterval = FuelEconomyCalculator.latestValidInterval(
      refuels: refuels,
      distanceUnit: vehicle.distanceUnit,
    );
    final recentActivity = await activityRepository.listForVehicle(
      vehicleId,
      limit: 5,
    );
    final maintenanceItems = await maintenanceItemRepository.listForVehicle(
      vehicleId,
    );
    final reminders = <MaintenanceReminder>[];
    for (final item in maintenanceItems) {
      final completions = await serviceRecordRepository
          .completionsForMaintenanceItem(vehicleId, item.id);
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

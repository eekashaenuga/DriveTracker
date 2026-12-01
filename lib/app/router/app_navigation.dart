import '../../features/reports/domain/report_service.dart';
import '../../features/reports/presentation/export_reports_screen.dart';

import 'package:provider/provider.dart';

import '../app_controller.dart';
import '../../features/reminders/presentation/reminders_screen.dart';

import 'package:flutter/material.dart';

import '../../features/calculator/presentation/fuel_calculator_screen.dart';
import '../../features/data_safety/presentation/data_storage_screen.dart';
import '../../features/daily_records/domain/expense.dart';
import '../../features/daily_records/domain/daily_activity.dart';
import '../../features/daily_records/presentation/record_details_screen.dart';
import '../../features/daily_records/presentation/managed_categories_screen.dart';
import '../../features/daily_records/domain/history_filter.dart';
import '../../features/daily_records/domain/income.dart';
import '../../features/daily_records/domain/income_activity.dart';
import '../../features/daily_records/domain/refuel.dart';
import '../../features/daily_records/presentation/expense_form_screen.dart';
import '../../features/daily_records/presentation/history_screen.dart';
import '../../features/daily_records/presentation/income_form_screen.dart';
import '../../features/daily_records/presentation/refuel_form_screen.dart';
import '../../features/documents/domain/vehicle_document.dart';
import '../../features/documents/presentation/document_details_screen.dart';
import '../../features/documents/presentation/document_form_screen.dart';
import '../../features/documents/presentation/documents_screen.dart';
import '../../features/maintenance/domain/maintenance_item.dart';
import '../../features/maintenance/domain/service_record.dart';
import '../../features/maintenance/presentation/maintenance_item_details_screen.dart';
import '../../features/maintenance/presentation/maintenance_item_form_screen.dart';
import '../../features/maintenance/presentation/maintenance_screen.dart';
import '../../features/maintenance/presentation/service_form_screen.dart';
import '../../features/odometer/domain/odometer_entry.dart';
import '../../features/odometer/presentation/odometer_entry_form_screen.dart';
import '../../features/odometer/presentation/update_odometer_screen.dart';
import '../../features/more/presentation/vehicles_data_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';
import '../../features/settings/presentation/vehicle_units_screen.dart';
import '../../features/vehicles/domain/vehicle.dart';
import '../../features/vehicles/presentation/vehicle_details_screen.dart';
import '../../features/vehicles/presentation/vehicle_form_screen.dart';
import '../../features/vehicles/presentation/vehicles_screen.dart';
import '../theme/dt_motion.dart';

class AppNavigation {
  const AppNavigation._();

  static Future<void> openAddVehicle(
    BuildContext context, {
    bool firstVehicle = false,
  }) {
    return _push<void>(
      context,
      (_) => VehicleFormScreen(firstVehicle: firstVehicle),
    );
  }

  static Future<void> openEditVehicle(BuildContext context, Vehicle vehicle) {
    return _push<void>(context, (_) => VehicleFormScreen(vehicle: vehicle));
  }

  static Future<void> openVehicleDetails(
    BuildContext context,
    Vehicle vehicle,
  ) {
    return _push<void>(
      context,
      (_) => VehicleDetailsScreen(vehicleId: vehicle.id),
    );
  }

  static Future<void> openVehicles(BuildContext context) {
    return _push<void>(context, (_) => const VehiclesScreen());
  }

  static Future<void> openUpdateOdometer(BuildContext context) {
    return _push<void>(context, (_) => const UpdateOdometerScreen());
  }

  static Future<void> openEditOdometerEntry(
    BuildContext context,
    OdometerEntry entry,
  ) {
    return _push<void>(context, (_) => OdometerEntryFormScreen(entry: entry));
  }

  static Future<void> editRefuel(BuildContext context, Refuel record) =>
      _push<void>(context, (_) => RefuelFormScreen(refuel: record));

  static Future<void> openRefuel(
    BuildContext context, {
    Refuel? refuel,
    RefuelPrefill? prefill,
  }) {
    if (refuel != null) {
      return openRecordDetails(context, DailyActivityType.refuel, refuel.id);
    }
    return _push<void>(context, (_) => RefuelFormScreen(prefill: prefill));
  }

  static Future<void> editExpense(BuildContext context, Expense record) =>
      _push<void>(context, (_) => ExpenseFormScreen(expense: record));

  static Future<void> openExpense(BuildContext context, {Expense? expense}) {
    if (expense != null) {
      return openRecordDetails(context, DailyActivityType.expense, expense.id);
    }
    return _push<void>(context, (_) => const ExpenseFormScreen());
  }

  static Future<void> editIncome(BuildContext context, Income record) =>
      _push<void>(context, (_) => IncomeFormScreen(income: record));

  static Future<void> openIncome(
    BuildContext context, {
    Income? income,
    IncomeActivityType? template,
    String? categoryId,
  }) {
    if (income != null) {
      return openRecordDetails(context, DailyActivityType.income, income.id);
    }
    return _push<void>(
      context,
      (_) => IncomeFormScreen(
        initialTemplate: template,
        initialCategoryId: categoryId,
      ),
    );
  }

  static Future<void> editService(
    BuildContext context,
    ServiceRecordWithItems record,
  ) => _push<void>(context, (_) => ServiceFormScreen(service: record));

  static Future<void> openService(
    BuildContext context, {
    ServiceRecordWithItems? service,
    String? preselectedMaintenanceItemId,
  }) async {
    if (service != null) {
      return openRecordDetails(
        context,
        DailyActivityType.service,
        service.record.id,
      );
    }
    String? vehicleId;
    int? odometer;
    if (preselectedMaintenanceItemId != null) {
      final controller = context.read<DriveTrackerController>();
      final item = await controller.maintenanceItemById(
        preselectedMaintenanceItemId,
      );
      vehicleId = item?.vehicleId;
      if (vehicleId != null) {
        odometer = await controller.currentOdometerForVehicle(vehicleId);
      }
      if (!context.mounted) return;
    }
    return _push<void>(
      context,
      (_) => ServiceFormScreen(
        initialVehicleId: vehicleId,
        initialOdometer: odometer,
        service: service,
        preselectedMaintenanceItemId: preselectedMaintenanceItemId,
      ),
    );
  }

  static Future<void> openReminders(
    BuildContext context, {
    String? vehicleId,
  }) =>
      _push<void>(context, (_) => RemindersScreen(initialVehicleId: vehicleId));

  static Future<void> openMaintenance(BuildContext context) {
    return _push<void>(context, (_) => const MaintenanceScreen());
  }

  static Future<void> openDocuments(BuildContext context, {String? vehicleId}) {
    return _push<void>(context, (_) => DocumentsScreen(vehicleId: vehicleId));
  }

  static Future<VehicleDocument?> openAddDocument(
    BuildContext context, {
    String? vehicleId,
    String? category,
  }) {
    return _push<VehicleDocument>(
      context,
      (_) =>
          DocumentFormScreen(vehicleId: vehicleId, initialCategory: category),
    );
  }

  static Future<VehicleDocument?> openEditDocument(
    BuildContext context,
    VehicleDocument document,
  ) {
    return _push<VehicleDocument>(
      context,
      (_) => DocumentFormScreen(document: document),
    );
  }

  static Future<VehicleDocument?> openRenewDocument(
    BuildContext context,
    VehicleDocument document,
  ) {
    return _push<VehicleDocument>(
      context,
      (_) => DocumentFormScreen(renewingFrom: document),
    );
  }

  static Future<void> openDocumentDetails(
    BuildContext context,
    String documentId,
  ) {
    return _push<void>(
      context,
      (_) => DocumentDetailsScreen(documentId: documentId),
    );
  }

  static Future<void> openAddMaintenanceItem(BuildContext context) {
    return _push<void>(context, (_) => const MaintenanceItemFormScreen());
  }

  static Future<void> openEditMaintenanceItem(
    BuildContext context,
    MaintenanceItem item,
  ) {
    return _push<void>(context, (_) => MaintenanceItemFormScreen(item: item));
  }

  static Future<void> openMaintenanceItemDetails(
    BuildContext context,
    String itemId,
  ) {
    return _push<void>(
      context,
      (_) => MaintenanceItemDetailsScreen(itemId: itemId),
    );
  }

  static Future<void> openHistory(
    BuildContext context, {
    HistoryFilter? filter,
  }) {
    return _push<void>(context, (_) => HistoryScreen(initialFilter: filter));
  }

  static Future<void> openManagedCategories(BuildContext context) =>
      _push<void>(context, (_) => const ManagedCategoriesScreen());
  static Future<void> openRecordDetails(
    BuildContext context,
    DailyActivityType type,
    String id,
  ) => _push<void>(
    context,
    (_) => RecordDetailsScreen(type: type, recordId: id),
  );

  static Future<void> openVehiclesAndData(BuildContext context) {
    return _push<void>(context, (_) => const VehiclesDataScreen());
  }

  static Future<void> openSettings(BuildContext context) {
    return _push<void>(context, (_) => const SettingsScreen());
  }

  static Future<void> openVehicleUnits(BuildContext context) {
    return _push<void>(context, (_) => const VehicleUnitsScreen());
  }

  static Future<void> openReports(BuildContext context) => _push<void>(
    context,
    (_) => ExportReportsScreen(service: context.read<ReportService>()),
  );

  static Future<void> openDataStorage(BuildContext context) {
    return _push<void>(context, (_) => const DataStorageScreen());
  }

  static Future<void> openFuelCalculator(BuildContext context) {
    return _push<void>(context, (_) => const FuelCalculatorScreen());
  }

  /// Forms, details and settings cover the tab bar, as in the designs, so
  /// they go on the root navigator rather than the current tab's navigator.
  static Future<T?> _push<T>(BuildContext context, WidgetBuilder builder) {
    return Navigator.of(context, rootNavigator: true).push(_route<T>(builder));
  }

  static PageRoute<T> _route<T>(WidgetBuilder builder) {
    return _DTMaterialPageRoute<T>(builder: builder);
  }
}

class _DTMaterialPageRoute<T> extends MaterialPageRoute<T> {
  _DTMaterialPageRoute({required super.builder});

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (DTMotion.reduceMotionOf(context)) {
      return child;
    }
    return super.buildTransitions(
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

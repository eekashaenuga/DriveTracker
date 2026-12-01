import '../features/daily_records/domain/history_page.dart';
import '../features/documents/domain/vehicle_document_overview.dart';
import '../core/notifications/notification_target.dart';
import '../features/daily_records/data/income_activity_expense_repository.dart';
import '../features/daily_records/domain/income_earnings.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../core/calculations/analytics_date_range.dart';
import '../core/database/app_database.dart';
import '../core/notifications/local_notification_service.dart';
import '../core/product_identity.dart';
import '../core/utilities/validation_exception.dart';
import '../features/attachments/data/attachment_repository.dart';
import '../features/attachments/domain/attachment.dart';
import '../features/attachments/domain/attachment_io.dart';
import '../features/attachments/domain/attachment_service.dart';
import '../features/calculator/domain/fuel_calculator.dart';
import '../features/data_safety/data/app_meta_repository.dart';
import '../features/data_safety/domain/data_safety_service.dart';
import '../features/daily_records/data/activity_repository.dart';
import '../features/daily_records/data/category_repository.dart';
import '../features/daily_records/data/expense_repository.dart';
import '../features/daily_records/data/financial_summary_repository.dart';
import '../features/daily_records/data/income_repository.dart';
import '../features/daily_records/data/refuel_repository.dart';
import '../features/daily_records/domain/category_service.dart';
import '../features/daily_records/domain/daily_activity.dart';
import '../features/daily_records/domain/expense.dart';
import '../features/daily_records/domain/expense_service.dart';
import '../features/daily_records/domain/fuel_economy_calculator.dart';
import '../features/daily_records/domain/history_filter.dart';
import '../features/daily_records/domain/income.dart';
import '../features/daily_records/domain/income_service.dart';
import '../features/daily_records/domain/monthly_spending.dart';
import '../features/daily_records/domain/record_category.dart';
import '../features/daily_records/domain/refuel.dart';
import '../features/daily_records/domain/refuel_service.dart';
import '../features/documents/data/document_repository.dart';
import '../features/documents/domain/document_service.dart';
import '../features/documents/domain/vehicle_document.dart';
import '../features/home/data/home_repository.dart';
import '../features/home/domain/coming_up.dart';
import '../features/home/domain/vehicle_dashboard.dart';
import '../features/insights/data/insights_repository.dart';
import '../features/insights/domain/vehicle_insights.dart';
import '../features/maintenance/data/maintenance_item_repository.dart';
import '../features/maintenance/data/service_record_repository.dart';
import '../features/maintenance/domain/maintenance_item.dart';
import '../features/maintenance/domain/maintenance_item_service.dart';
import '../features/maintenance/domain/maintenance_reminder.dart';
import '../features/maintenance/domain/service_record.dart';
import '../features/maintenance/domain/service_record_service.dart';
import '../features/odometer/data/odometer_repository.dart';
import '../features/odometer/domain/odometer_entry.dart';
import '../features/odometer/domain/odometer_policy.dart';
import '../features/odometer/domain/odometer_service.dart';
import '../features/reminders/data/reminder_action_repository.dart';
import '../features/reminders/domain/reminder_notification_scheduler.dart';
import '../features/settings/data/settings_repository.dart';
import '../features/vehicles/data/vehicle_repository.dart';
import '../features/vehicles/domain/vehicle.dart';
import '../features/vehicles/domain/vehicle_draft.dart';
import '../features/vehicles/domain/vehicle_service.dart';

class DriveTrackerController extends ChangeNotifier {
  DriveTrackerController({
    required AppDatabase database,
    DateTime Function()? clock,
    AttachmentStorage? attachmentStorage,
    AttachmentPicker? attachmentPicker,
    AttachmentOpener? attachmentOpener,
    DataSafetyFileBridge? dataSafetyFileBridge,
    LocalNotificationClient? notificationClient,
  }) : _database = database,
       _clock = clock ?? DateTime.now,
       _attachmentStorage = attachmentStorage ?? ManagedAttachmentStorage(),
       _vehicleRepository = VehicleRepository(database),
       _odometerRepository = OdometerRepository(database),
       _settingsRepository = SettingsRepository(database),
       _categoryRepository = CategoryRepository(database),
       _refuelRepository = RefuelRepository(database),
       _expenseRepository = ExpenseRepository(database),
       _incomeRepository = IncomeRepository(database),
       _activityRepository = ActivityRepository(database),
       _insightsRepository = InsightsRepository(database),
       _maintenanceItemRepository = MaintenanceItemRepository(database),
       _serviceRecordRepository = ServiceRecordRepository(database),
       _attachmentRepository = AttachmentRepository(database),
       _documentRepository = DocumentRepository(database) {
    final financialSummaryRepository = FinancialSummaryRepository(
      refuelRepository: _refuelRepository,
      expenseRepository: _expenseRepository,
      serviceRecordRepository: _serviceRecordRepository,
    );
    _homeRepository = HomeRepository(
      documentRepository: _documentRepository,
      incomeRepository: _incomeRepository,
      vehicleRepository: _vehicleRepository,
      odometerRepository: _odometerRepository,
      refuelRepository: _refuelRepository,
      financialSummaryRepository: financialSummaryRepository,
      activityRepository: _activityRepository,
      maintenanceItemRepository: _maintenanceItemRepository,
      serviceRecordRepository: _serviceRecordRepository,
    );
    _vehicleService = VehicleService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      odometerRepository: _odometerRepository,
      settingsRepository: _settingsRepository,
    );
    _odometerService = OdometerService(
      vehicleRepository: _vehicleRepository,
      odometerRepository: _odometerRepository,
      clock: () => _clock().toUtc(),
    );
    _categoryService = CategoryService(categoryRepository: _categoryRepository);
    _attachmentService = AttachmentService(
      database: _database,
      attachmentRepository: _attachmentRepository,
      storage: _attachmentStorage,
      picker: attachmentPicker ?? const PlatformAttachmentPicker(),
      opener: attachmentOpener ?? const PlatformAttachmentOpener(),
      parentExists: _attachmentParentExists,
    );
    _documentService = DocumentService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      documentRepository: _documentRepository,
      attachmentRepository: _attachmentRepository,
      attachmentService: _attachmentService,
      clock: () => _clock().toUtc(),
    );
    _refuelService = RefuelService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      odometerRepository: _odometerRepository,
      refuelRepository: _refuelRepository,
      attachmentService: _attachmentService,
    );
    _expenseService = ExpenseService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      categoryRepository: _categoryRepository,
      odometerRepository: _odometerRepository,
      expenseRepository: _expenseRepository,
      attachmentService: _attachmentService,
    );
    _incomeService = IncomeService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      categoryRepository: _categoryRepository,
      odometerRepository: _odometerRepository,
      incomeRepository: _incomeRepository,
      attachmentService: _attachmentService,
    );
    _maintenanceItemService = MaintenanceItemService(
      vehicleRepository: _vehicleRepository,
      maintenanceItemRepository: _maintenanceItemRepository,
      serviceRecordRepository: _serviceRecordRepository,
    );
    _serviceRecordService = ServiceRecordService(
      database: _database,
      vehicleRepository: _vehicleRepository,
      maintenanceItemRepository: _maintenanceItemRepository,
      odometerRepository: _odometerRepository,
      serviceRecordRepository: _serviceRecordRepository,
      attachmentService: _attachmentService,
    );
    _dataSafetyService = DataSafetyService(
      database: _database,
      attachmentStorage: _attachmentStorage,
      fileBridge: dataSafetyFileBridge,
      clock: () => _clock().toUtc(),
    );
    _notificationClient =
        notificationClient ?? defaultLocalNotificationClient();
    if (_notificationClient is NotificationInteractionClient) {
      (_notificationClient as NotificationInteractionClient).onNotificationTap =
          receiveNotificationTarget;
    }
    _notificationScheduler = ReminderNotificationScheduler(
      client: _notificationClient,
      vehicleRepository: _vehicleRepository,
      odometerRepository: _odometerRepository,
      maintenanceItemService: _maintenanceItemService,
      documentRepository: _documentRepository,
      clock: _clock,
      reminderActionRepository: ReminderActionRepository(_database),
    );
  }

  static const _themeSystem = 'system';
  static const _themeLight = 'light';
  static const _themeDark = 'dark';

  final AppDatabase _database;
  final DateTime Function() _clock;
  final AttachmentStorage _attachmentStorage;
  final VehicleRepository _vehicleRepository;
  final OdometerRepository _odometerRepository;
  final SettingsRepository _settingsRepository;
  final CategoryRepository _categoryRepository;
  final RefuelRepository _refuelRepository;
  final ExpenseRepository _expenseRepository;
  final IncomeRepository _incomeRepository;
  final ActivityRepository _activityRepository;
  final InsightsRepository _insightsRepository;
  final MaintenanceItemRepository _maintenanceItemRepository;
  final ServiceRecordRepository _serviceRecordRepository;
  final AttachmentRepository _attachmentRepository;
  final DocumentRepository _documentRepository;
  late final HomeRepository _homeRepository;
  late final VehicleService _vehicleService;
  late final OdometerService _odometerService;
  late final CategoryService _categoryService;
  late final AttachmentService _attachmentService;
  late final DocumentService _documentService;
  late final RefuelService _refuelService;
  late final ExpenseService _expenseService;
  late final IncomeService _incomeService;
  late final MaintenanceItemService _maintenanceItemService;
  late final ServiceRecordService _serviceRecordService;
  late final DataSafetyService _dataSafetyService;
  late final ReminderNotificationScheduler _notificationScheduler;
  late final LocalNotificationClient _notificationClient;
  final List<NotificationTarget> _notificationTargets = [];
  String? notificationSyncError;
  String? notificationTimezoneWarning;
  int notificationFailureCount = 0;
  DateTime? lastNotificationSync;
  Future<void>? _environmentRefresh;
  String? _environmentZone;
  String? get reminderTimezone => _environmentZone;
  String? _environmentDate;
  bool _launchTargetRead = false;
  List<NotificationTarget> takeNotificationTargets() {
    final result = [..._notificationTargets];
    _notificationTargets.clear();
    return result;
  }

  void receiveNotificationTarget(NotificationTarget target) {
    if (_disposed) return;
    _notificationTargets.add(target);
    notifyListeners();
  }

  Future<bool> openAndroidNotificationSettings() async =>
      _notificationClient is NotificationInteractionClient
      ? (_notificationClient as NotificationInteractionClient)
            .openNotificationSettings()
      : false;
  String get notificationHealthLabel {
    if (!localNotificationsSupported) {
      return 'Notifications are available on Android.';
    }
    if (notificationSyncError != null) {
      return 'Notification synchronization failed. In-app reminders still work.';
    }
    if (localNotificationPermissionStatus ==
        LocalNotificationPermissionStatus.denied) {
      return 'Android notification permission is denied. In-app reminders still work.';
    }
    if (!localReminderNotificationsPreferred) {
      return 'Android notifications are off. In-app reminders still work.';
    }
    if (notificationFailureCount > 0 || notificationTimezoneWarning != null) {
      return 'Some notifications could not be synchronized. Retry.';
    }
    if (localNotificationPermissionStatus !=
        LocalNotificationPermissionStatus.granted) {
      return 'Notification initialization is not ready. Retry.';
    }
    return 'Date notifications target local 09:00; Android delivery may be later.';
  }

  /// One or two words for the Vehicles & data "Notifications" row.
  String get notificationHealthShortLabel {
    if (!localNotificationsSupported) return 'Android only';
    if (notificationSyncError != null) return 'Needs attention';
    if (localNotificationPermissionStatus ==
        LocalNotificationPermissionStatus.denied) {
      return 'Permission off';
    }
    if (!localReminderNotificationsPreferred) return 'Off';
    if (notificationFailureCount > 0 || notificationTimezoneWarning != null) {
      return 'Needs attention';
    }
    if (localNotificationPermissionStatus !=
        LocalNotificationPermissionStatus.granted) {
      return 'Not ready';
    }
    return 'Working';
  }

  Future<void> refreshReminderEnvironment({bool force = false}) {
    if (_environmentRefresh != null) return _environmentRefresh!;
    final now = _clock();
    final day = '${now.year}-${now.month}-${now.day}';
    if (!force &&
        lastNotificationSync != null &&
        now.difference(lastNotificationSync!).inMilliseconds.abs() < 2000 &&
        _environmentDate == day) {
      return Future.value();
    }
    return _environmentRefresh = _refreshReminderEnvironment(day)
        .whenComplete(() => _environmentRefresh = null);
  }

  Future<void> _refreshReminderEnvironment(String day) async {
    try {
      String? zone;
      if (_notificationClient is NotificationInteractionClient) {
        final client = _notificationClient as NotificationInteractionClient;
        zone = await client.refreshTimezone();
        notificationTimezoneWarning = client.timezoneWarning;
      }
      await _refreshNotificationStatus();
      if (_disposed) return;
      // A real resume is bounded/coalesced; reloading also refreshes derived Home state.
      _environmentZone = zone ?? _clock().timeZoneName;
      _environmentDate = day;
      await _reloadData();
      await _reconcileNotificationsBestEffort();
    } catch (_) {
      notificationSyncError = 'Could not refresh reminder state.';
    }
    if (!_disposed) notifyListeners();
  }

  bool _initialized = false;
  bool _disposed = false;
  bool _postStartupNotificationSyncStarted = false;
  Future<void> _notificationReconciliation = Future<void>.value();
  bool _busy = false;
  String? _errorMessage;
  ThemeMode _themeMode = ThemeMode.system;
  bool _localReminderNotificationsEnabled = false;
  LocalNotificationPermissionStatus _localNotificationPermissionStatus =
      LocalNotificationPermissionStatus.unsupported;
  List<Vehicle> _activeVehicles = const [];
  List<Vehicle> _archivedVehicles = const [];
  VehicleDashboard? _dashboard;

  bool get initialized => _initialized;
  bool get isBusy => _busy;
  String? get errorMessage => _errorMessage;
  ThemeMode get themeMode => _themeMode;
  DateTime get currentTime => _clock();
  List<Vehicle> get activeVehicles => List.unmodifiable(_activeVehicles);
  List<Vehicle> get archivedVehicles => List.unmodifiable(_archivedVehicles);
  bool get hasAnyVehicles =>
      _activeVehicles.isNotEmpty || _archivedVehicles.isNotEmpty;
  bool get hasActiveVehicles => _activeVehicles.isNotEmpty;
  bool get localNotificationsSupported => _notificationScheduler.isSupported;
  bool get localReminderNotificationsEnabled =>
      _localReminderNotificationsEnabled &&
      _localNotificationPermissionStatus ==
          LocalNotificationPermissionStatus.granted;
  bool get localReminderNotificationsPreferred =>
      _localReminderNotificationsEnabled;
  LocalNotificationPermissionStatus get localNotificationPermissionStatus {
    return _localNotificationPermissionStatus;
  }

  void clearError() {
    if (_errorMessage == null) {
      return;
    }
    _errorMessage = null;
    notifyListeners();
  }

  Vehicle? get selectedVehicle => _dashboard?.vehicle;
  int? get currentOdometer => _dashboard?.currentOdometer;
  List<OdometerEntry> get recentOdometerEntries {
    return List.unmodifiable(_dashboard?.recentOdometerEntries ?? const []);
  }

  int get monthSpendMinor => _dashboard?.monthSpendMinor ?? 0;
  OdometerEntry? get latestOdometerReading => _dashboard?.latestOdometerReading;
  MonthSpend? get monthSpend => _dashboard?.monthSpend;
  FuelEconomySummary? get economySummary => _dashboard?.economySummary;
  List<ComingUpItem> get comingUp =>
      List.unmodifiable(_dashboard?.comingUp ?? const <ComingUpItem>[]);
  Refuel? get latestRefuelForSelected => _dashboard?.latestRefuel;
  Income? get latestTemplatedIncomeForSelected =>
      _dashboard?.latestTemplatedIncome;
  bool get selectedVehicleHasRecords => _dashboard?.hasRecords ?? false;
  int? get latestFuelPriceMicrosPerLitre {
    return _dashboard?.latestFuelPriceMicrosPerLitre;
  }

  FuelEconomyInterval? get latestFuelEconomyInterval {
    return _dashboard?.latestFuelEconomyInterval;
  }

  VehicleFuelDefaults get vehicleFuelDefaults {
    return VehicleFuelDefaults.fromDashboard(
      vehicle: selectedVehicle,
      latestFuelEconomyInterval: latestFuelEconomyInterval,
      latestFuelPriceMicrosPerLitre: latestFuelPriceMicrosPerLitre,
    );
  }

  List<DailyActivity> get recentActivity {
    return List.unmodifiable(_dashboard?.recentActivity ?? const []);
  }

  bool get showDocumentAttention => _dashboard?.showDocumentAttention ?? false;

  DocumentExpiryReminder? get nextDocumentAttention =>
      _dashboard?.nextDocumentAttention;

  MaintenanceReminder? get nextMaintenanceAttention {
    return _dashboard?.nextMaintenanceAttention;
  }

  List<MonthlySpending> get spendingTrend {
    return List.unmodifiable(_dashboard?.spendingTrend ?? const []);
  }

  Future<int?> currentOdometerForVehicle(String vehicleId) {
    return _odometerRepository.currentOdometerForVehicle(vehicleId);
  }

  Future<OdometerEntry?> odometerEntryById(String id) {
    return _odometerRepository.getById(id);
  }

  Future<List<OdometerEntry>> odometerEntriesForVehicle(String vehicleId) {
    return _odometerRepository.recentForVehicle(vehicleId, limit: 20);
  }

  Future<List<OdometerEntry>> odometerHistoryForVehicle(String vehicleId) {
    return _odometerRepository.allForVehicle(vehicleId);
  }

  Future<List<RecordCategory>> categoriesFor(
    RecordCategoryType type, {
    bool includeArchived = false,
  }) {
    return _categoryRepository.listByType(
      type,
      includeArchived: includeArchived,
    );
  }

  Future<RecordCategory?> categoryById(String id) =>
      _categoryRepository.getById(id);

  Future<List<RecordCategory>> categoryChoices(
    RecordCategoryType type, {
    String? originalCategoryId,
  }) async {
    final active = await categoriesFor(type);
    if (originalCategoryId != null &&
        !active.any((c) => c.id == originalCategoryId)) {
      final original = await categoryById(originalCategoryId);
      if (original != null && original.type == type) active.add(original);
    }
    return active;
  }

  Future<void> renameCategory(String id, String name) =>
      _runMutation(() => _categoryService.rename(id, name));
  Future<void> archiveCategory(String id, bool archived) =>
      _runMutation(() => _categoryService.setArchived(id, archived));
  Future<void> deleteCategory(String id) =>
      _runMutation(() => _categoryService.delete(id));
  Future<void> reorderCategories(RecordCategoryType type, List<String> ids) =>
      _runMutation(() => _categoryService.reorder(type, ids));

  Future<List<DailyActivity>> historyForSelectedVehicle({
    DailyActivityType type = DailyActivityType.all,
  }) {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      return Future.value(const []);
    }
    return _activityRepository.listForVehicle(
      vehicle.id,
      type: type,
      limit: 100,
    );
  }

  int _historyRevision = 0;
  int get historyRevision => _historyRevision;

  Future<HistoryPage> historyPage(
    HistoryFilter filter, {
    HistoryCursor? after,
  }) => _activityRepository.page(filter, after: after, now: _clock());

  Future<List<DailyActivity>> history(HistoryFilter filter) {
    return _activityRepository.search(filter, now: _clock());
  }

  Future<VehicleInsights> insightsFor({
    required String? vehicleId,
    required AnalyticsDateRange range,
  }) {
    return _insightsRepository.loadInsights(
      vehicleId: vehicleId,
      range: range,
      now: _clock(),
    );
  }

  Future<Refuel?> refuelById(String id) => _refuelRepository.getById(id);
  Future<Expense?> expenseById(String id) => _expenseRepository.getById(id);
  Future<List<Expense>> incomeExpenseChoices(
    String vehicleId,
    String? incomeId,
  ) =>
      IncomeActivityExpenseRepository(_database).available(vehicleId, incomeId);
  Future<List<Expense>> incomeExpenses(String incomeId) =>
      IncomeActivityExpenseRepository(_database).linked(incomeId);
  Future<IncomeEarnings> incomeEarnings(Income income) =>
      IncomeActivityExpenseRepository(_database).earnings(income);
  Future<Income?> incomeById(String id) => _incomeRepository.getById(id);
  Future<MaintenanceItem?> maintenanceItemById(String id) {
    return _maintenanceItemRepository.getById(id);
  }

  Future<ServiceRecordWithItems?> serviceRecordById(String id) {
    return _serviceRecordRepository.getWithItems(id);
  }

  Future<VehicleDocument?> documentById(String id) {
    return _documentRepository.getById(id);
  }

  Future<List<VehicleDocument>> documentsForSelectedVehicle({
    bool includeArchived = false,
  }) {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      return Future.value(const []);
    }
    return _documentRepository.listForVehicle(
      vehicle.id,
      includeArchived: includeArchived,
    );
  }

  Future<List<VehicleDocument>> documentsForVehicle(
    String vehicleId, {
    bool includeArchived = false,
  }) {
    return _documentRepository.listForVehicle(
      vehicleId,
      includeArchived: includeArchived,
    );
  }

  Future<List<Attachment>> attachmentsForParent(
    AttachmentParentType parentType,
    String parentId,
  ) {
    return _attachmentService.listForParent(parentType, parentId);
  }

  Future<List<MaintenanceItem>> maintenanceItemsForSelectedVehicle({
    bool includeArchived = false,
  }) {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      return Future.value(const []);
    }
    return _maintenanceItemRepository.listForVehicle(
      vehicle.id,
      includeArchived: includeArchived,
    );
  }

  Future<List<MaintenanceItem>> maintenanceItemsForVehicle(
    String vehicleId, {
    bool includeArchived = false,
  }) {
    return _maintenanceItemRepository.listForVehicle(
      vehicleId,
      includeArchived: includeArchived,
    );
  }

  Future<List<MaintenanceReminder>> maintenanceRemindersForVehicle(
    String id,
  ) async => _maintenanceItemService.remindersForVehicle(
    id,
    currentOdometer: await currentOdometerForVehicle(id),
    asOf: _clock(),
  );
  Future<List<DocumentExpiryReminder>> documentRemindersForVehicle(String id) =>
      _documentService.remindersForVehicle(id, asOf: _clock());
  Future<bool> hasMotConflict(String vehicleId) async {
    final documents = await _documentRepository.listForVehicle(vehicleId);
    final maintenance = await _maintenanceItemRepository.listForVehicle(
      vehicleId,
    );
    return VehicleDocumentOverview(
      vehicleId: vehicleId,
      documents: documents,
      maintenance: maintenance,
    ).motNeedsReview;
  }

  Future<List<MaintenanceReminder>> maintenanceRemindersForSelectedVehicle() {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      return Future.value(const []);
    }
    return _maintenanceItemService.remindersForVehicle(
      vehicle.id,
      currentOdometer: currentOdometer,
      asOf: _clock(),
    );
  }

  Future<List<DocumentExpiryReminder>> documentRemindersForSelectedVehicle() {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      return Future.value(const []);
    }
    return _documentService.remindersForVehicle(vehicle.id, asOf: _clock());
  }

  Future<MaintenanceReminder?> maintenanceReminderForItem(
    MaintenanceItem item,
  ) async {
    final current = await currentOdometerForVehicle(item.vehicleId);
    return _maintenanceItemService.reminderForItem(
      item,
      currentOdometer: current,
    );
  }

  Future<List<MaintenanceCompletion>> maintenanceHistoryForItem(
    MaintenanceItem item,
  ) {
    return _maintenanceItemService.completionHistoryForItem(
      item.vehicleId,
      item.id,
    );
  }

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }

    _busy = true;
    notifyListeners();

    try {
      await _loadStoredPreferences(refreshNotificationStatus: false);
      await _reloadData();
      _errorMessage = null;
    } catch (_) {
      _errorMessage = '${ProductIdentity.name} could not load your local data.';
    } finally {
      _initialized = true;
      _busy = false;
      if (!_disposed) {
        notifyListeners();
      }
    }

    if (!_disposed && _errorMessage == null) {
      _startPostStartupNotificationSync();
    }
  }

  @override
  void dispose() {
    if (_notificationClient is NotificationInteractionClient) {
      (_notificationClient as NotificationInteractionClient).onNotificationTap =
          null;
    }
    _disposed = true;
    super.dispose();
  }

  Future<Vehicle> addVehicle(VehicleDraft draft) async {
    return _runMutation(() async {
      final vehicle = await _vehicleService.addVehicle(draft);
      await _reloadData(preferredVehicleId: vehicle.id);
      return vehicle;
    });
  }

  Future<Vehicle> updateVehicle(String vehicleId, VehicleDraft draft) async {
    return _runMutation(() async {
      final vehicle = await _vehicleService.updateVehicle(vehicleId, draft);
      await _reloadData(preferredVehicleId: vehicle.id);
      return vehicle;
    });
  }

  Future<Vehicle> updateVehicleDistanceUnit(
    String vehicleId,
    DistanceUnit distanceUnit,
  ) async {
    return _runMutation(() async {
      final currentVehicleId = selectedVehicle?.id;
      final vehicle = await _vehicleService.updateVehicleDistanceUnit(
        vehicleId,
        distanceUnit,
      );
      await _reloadData(
        preferredVehicleId: vehicle.isArchived ? currentVehicleId : vehicle.id,
      );
      return vehicle;
    });
  }

  Future<void> archiveVehicle(String vehicleId) async {
    return _runMutation(() async {
      await _vehicleService.archiveVehicle(vehicleId);
      await _reloadData();
    });
  }

  Future<void> restoreVehicle(String vehicleId) async {
    return _runMutation(() async {
      await _vehicleService.restoreVehicle(vehicleId);
      await _reloadData(preferredVehicleId: vehicleId);
    });
  }

  Future<void> selectVehicle(String vehicleId) async {
    return _runMutation(() async {
      final canSelect = _activeVehicles.any(
        (vehicle) => vehicle.id == vehicleId,
      );
      if (!canSelect) {
        throw const ValidationException(['Vehicle is not available.']);
      }
      await _settingsRepository.setSelectedVehicleId(vehicleId);
      await _reloadData(preferredVehicleId: vehicleId);
    });
  }

  OdometerAssessment assessOdometerUpdate(int reading) {
    return _odometerService.assessManualReading(
      currentOdometer: currentOdometer,
      newOdometer: reading,
    );
  }

  Future<OdometerEntry> updateOdometer(
    int reading, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    final vehicle = selectedVehicle;
    if (vehicle == null) {
      throw const ValidationException([
        'Select a vehicle before updating mileage.',
      ]);
    }

    return _runMutation(() async {
      final entry = await _odometerService.recordManualReading(
        vehicleId: vehicle.id,
        odometer: reading,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: vehicle.id);
      return entry;
    });
  }

  Future<OdometerEntry> updateOdometerEntry(
    String entryId, {
    required int odometer,
    required DateTime eventDateTime,
    bool confirmUnusualSequence = false,
  }) async {
    return _runMutation(() async {
      final entry = await _odometerService.updateManualReading(
        entryId: entryId,
        odometer: odometer,
        eventDateTime: eventDateTime,
        confirmUnusualSequence: confirmUnusualSequence,
      );
      await _reloadData(preferredVehicleId: entry.vehicleId);
      return entry;
    });
  }

  Future<RecordCategory> addCustomCategory({
    required RecordCategoryType type,
    required String name,
  }) async {
    return _runMutation(() {
      return _categoryService.createCustomCategory(type: type, name: name);
    });
  }

  Future<Refuel> addRefuel(
    RefuelDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final refuel = await _refuelService.createRefuel(
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: refuel.vehicleId);
      return refuel;
    });
  }

  Future<Refuel> updateRefuel(
    String refuelId,
    RefuelDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final refuel = await _refuelService.updateRefuel(
        refuelId,
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: refuel.vehicleId);
      return refuel;
    });
  }

  Future<void> deleteRefuel(String refuelId) async {
    return _runMutation(() async {
      final currentVehicleId = selectedVehicle?.id;
      await _refuelService.deleteRefuel(refuelId);
      await _reloadData(preferredVehicleId: currentVehicleId);
    });
  }

  Future<Expense> addExpense(
    ExpenseDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final expense = await _expenseService.createExpense(
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: expense.vehicleId);
      return expense;
    });
  }

  Future<Expense> updateExpense(
    String expenseId,
    ExpenseDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final expense = await _expenseService.updateExpense(
        expenseId,
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: expense.vehicleId);
      return expense;
    });
  }

  Future<void> deleteExpense(String expenseId) async {
    return _runMutation(() async {
      final currentVehicleId = selectedVehicle?.id;
      await _expenseService.deleteExpense(expenseId);
      await _reloadData(preferredVehicleId: currentVehicleId);
    });
  }

  Future<Income> addIncome(
    IncomeDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final income = await _incomeService.createIncome(
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: income.vehicleId);
      return income;
    });
  }

  Future<Income> updateIncome(
    String incomeId,
    IncomeDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final income = await _incomeService.updateIncome(
        incomeId,
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: income.vehicleId);
      return income;
    });
  }

  Future<void> deleteIncome(String incomeId) async {
    return _runMutation(() async {
      final currentVehicleId = selectedVehicle?.id;
      await _incomeService.deleteIncome(incomeId);
      await _reloadData(preferredVehicleId: currentVehicleId);
    });
  }

  Future<MaintenanceItem> addMaintenanceItem(
    MaintenanceItemDraft draft, {
    DateTime? baselineDateTime,
    int? baselineOdometer,
  }) async {
    return _runMutation(() async {
      final item = await _maintenanceItemService.createMaintenanceItem(draft);
      if (!item.isExpiry &&
          (baselineDateTime != null || baselineOdometer != null)) {
        await _serviceRecordService.createBaselineCompletion(
          item: item,
          eventDateTime: baselineDateTime ?? _clock(),
          odometer: baselineOdometer,
        );
      }
      await _reloadData(preferredVehicleId: item.vehicleId);
      return item;
    });
  }

  Future<MaintenanceItem> updateMaintenanceItem(
    String itemId,
    MaintenanceItemDraft draft,
  ) async {
    return _runMutation(() async {
      final item = await _maintenanceItemService.updateMaintenanceItem(
        itemId,
        draft,
      );
      await _reloadData(preferredVehicleId: item.vehicleId);
      return item;
    });
  }

  Future<void> archiveMaintenanceItem(String itemId) async {
    return _runMutation(() async {
      final item = await _maintenanceItemRepository.getById(itemId);
      await _maintenanceItemService.archiveMaintenanceItem(itemId);
      await _reloadData(preferredVehicleId: item?.vehicleId);
    });
  }

  Future<ServiceRecordWithItems> addServiceRecord(
    ServiceRecordDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final service = await _serviceRecordService.createServiceRecord(
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: service.record.vehicleId);
      return service;
    });
  }

  Future<ServiceRecordWithItems> updateServiceRecord(
    String serviceId,
    ServiceRecordDraft draft, {
    bool allowHistorical = false,
    bool confirmLargeIncrease = false,
  }) async {
    return _runMutation(() async {
      final service = await _serviceRecordService.updateServiceRecord(
        serviceId,
        draft,
        allowHistorical: allowHistorical,
        confirmLargeIncrease: confirmLargeIncrease,
      );
      await _reloadData(preferredVehicleId: service.record.vehicleId);
      return service;
    });
  }

  Future<void> deleteServiceRecord(String serviceId) async {
    return _runMutation(() async {
      final currentVehicleId = selectedVehicle?.id;
      await _serviceRecordService.deleteServiceRecord(serviceId);
      await _reloadData(preferredVehicleId: currentVehicleId);
    });
  }

  Future<VehicleDocument> addDocument(VehicleDocumentDraft draft) async {
    return _runMutation(() async {
      final document = await _documentService.createDocument(draft);
      await _reloadData(preferredVehicleId: document.vehicleId);
      return document;
    });
  }

  Future<VehicleDocument> updateDocument(
    String documentId,
    VehicleDocumentDraft draft,
  ) async {
    return _runMutation(() async {
      final document = await _documentService.updateDocument(documentId, draft);
      await _reloadData(preferredVehicleId: document.vehicleId);
      return document;
    });
  }

  Future<void> archiveDocument(String documentId) async {
    return _runMutation(() async {
      final document = await _documentRepository.getById(documentId);
      await _documentService.archiveDocument(documentId);
      await _reloadData(preferredVehicleId: document?.vehicleId);
    });
  }

  Future<VehicleDocument> renewDocument(
    String documentId,
    VehicleDocumentDraft draft,
  ) async {
    return _runMutation(() async {
      final document = await _documentService.renewDocument(documentId, draft);
      await _reloadData(preferredVehicleId: document.vehicleId);
      return document;
    });
  }

  Future<void> deleteDocumentPermanently(String documentId) async {
    return _runMutation(() async {
      final document = await _documentRepository.getById(documentId);
      await _documentService.deleteDocumentPermanently(documentId);
      await _reloadData(preferredVehicleId: document?.vehicleId);
    });
  }

  Future<Attachment?> pickAndAttach({
    required AttachmentParentType parentType,
    required String parentId,
  }) async {
    return _runMutation(() async {
      final attachment = await _attachmentService.pickAndAttach(
        parentType: parentType,
        parentId: parentId,
      );
      notifyListeners();
      return attachment;
    });
  }

  Future<Attachment> addAttachment({
    required AttachmentParentType parentType,
    required String parentId,
    required AttachmentSource source,
  }) async {
    return _runMutation(() async {
      final attachment = await _attachmentService.addAttachment(
        parentType: parentType,
        parentId: parentId,
        source: source,
      );
      notifyListeners();
      return attachment;
    });
  }

  Future<void> removeAttachment(String attachmentId) async {
    return _runMutation(() async {
      await _attachmentService.removeAttachment(attachmentId);
      notifyListeners();
    });
  }

  Future<AttachmentOpenResult> openAttachment(Attachment attachment) {
    return _attachmentService.openAttachment(attachment);
  }

  Future<bool> attachmentFileExists(Attachment attachment) {
    return _attachmentService.attachmentFileExists(attachment);
  }

  Future<DataStorageSummary> dataStorageSummary() {
    return _dataSafetyService.storageSummary();
  }

  Future<DataSafetyFileSaveResult> createAndSaveBackup() {
    return _runMutation(_dataSafetyService.createAndSaveBackup);
  }

  Future<DataSafetyFileSaveResult> createAndSaveCsvExport() {
    return _runMutation(_dataSafetyService.createAndSaveCsvExport);
  }

  Future<BackupInspection?> pickAndInspectBackup() {
    return _dataSafetyService.pickAndInspectBackup();
  }

  Future<DataSafetyRestoreResult> restoreBackupFromFile(
    String path, {
    String? fileName,
  }) {
    return _runMutation(() async {
      try {
        final result = await _dataSafetyService.restoreBackupFromFile(
          path,
          fileName: fileName,
        );
        await _loadStoredPreferences();
        await _reloadData();
        _homeNavigationRequests += 1;
        return result;
      } on DataSafetyException {
        try {
          await _loadStoredPreferences();
          await _reloadData();
          await _reconcileNotificationsBestEffort();
        } catch (_) {
          // Preserve the restore failure as the user-facing error.
        }
        rethrow;
      }
    });
  }

  /// The pre-restore snapshot that "Undo restore" would bring back, if any.
  Future<PreRestoreSnapshot?> undoableRestore() {
    return _dataSafetyService.latestPreRestoreSnapshot();
  }

  /// Brings back the data from before the last restore, then reloads state
  /// and rebuilds the reminder schedule exactly like a restore does.
  Future<void> undoLastRestore() {
    return _runMutation(() async {
      try {
        await _dataSafetyService.undoLastRestore();
        _homeNavigationRequests += 1;
      } finally {
        try {
          await _loadStoredPreferences();
          await _reloadData();
          await _reconcileNotificationsBestEffort();
        } catch (_) {
          // Preserve the original outcome for the caller.
        }
      }
    });
  }

  Future<BackupStatus> backupStatus() => _dataSafetyService.backupStatus();

  Future<void> setThemeMode(ThemeMode mode) async {
    return _runMutation(() async {
      _themeMode = mode;
      await _settingsRepository.setThemeMode(_themeModeToStorage(mode));
    });
  }

  Future<void> setLocalReminderNotificationsEnabled(bool enabled) async {
    return _runMutation(() async {
      if (!enabled) {
        _localReminderNotificationsEnabled = false;
        await _settingsRepository.setLocalReminderNotificationsEnabled(false);
        return;
      }

      LocalNotificationPermissionStatus permission;
      try {
        permission = await _notificationScheduler.requestPermission();
      } catch (_) {
        notificationSyncError = 'Notification initialization failed. Retry.';
        return;
      }
      _localNotificationPermissionStatus = permission;
      final granted = permission == LocalNotificationPermissionStatus.granted;
      _localReminderNotificationsEnabled = granted;
      await _settingsRepository.setLocalReminderNotificationsEnabled(granted);
    });
  }

  Future<T> _runMutation<T>(Future<T> Function() action) async {
    _busy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await action();
      await _reconcileNotificationsBestEffort();
      return result;
    } on ValidationException catch (error) {
      _errorMessage = error.message;
      rethrow;
    } on DataSafetyException catch (error) {
      _errorMessage = error.message;
      rethrow;
    } catch (_) {
      _errorMessage = 'Something went wrong. Please try again.';
      rethrow;
    } finally {
      _historyRevision++;
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _loadStoredPreferences({
    bool refreshNotificationStatus = true,
  }) async {
    _themeMode = _themeModeFromStorage(
      await _settingsRepository.getThemeMode(),
    );
    _localReminderNotificationsEnabled = await _settingsRepository
        .getLocalReminderNotificationsEnabled();
    if (refreshNotificationStatus) {
      await _refreshNotificationStatus();
    }
  }

  Future<void> _refreshNotificationStatus() async {
    try {
      final status = await _notificationScheduler.permissionStatus();
      if (_disposed) {
        return;
      }
      _localNotificationPermissionStatus = status;
    } catch (_) {
      if (_disposed) {
        return;
      }
      notificationSyncError = 'Notification initialization failed. Retry.';
    }
  }

  Future<void> _reconcileNotificationsBestEffort() {
    // Startup and user mutations must not cancel/schedule concurrently.
    return _notificationReconciliation = _notificationReconciliation.then<void>(
      (_) async {
        if (_disposed) {
          return;
        }
        await _performNotificationReconciliation();
      },
    );
  }

  Future<void> _performNotificationReconciliation() async {
    try {
      final result = await _notificationScheduler.reconcile(
        enabled: _localReminderNotificationsEnabled,
      );
      await _readNotificationLaunchTarget();
      notificationSyncError = null;
      notificationFailureCount = result.failures.length;
      lastNotificationSync = _clock();
      if (_notificationClient is NotificationInteractionClient) {
        notificationTimezoneWarning =
            (_notificationClient as NotificationInteractionClient)
                .timezoneWarning;
      }
      if (result.scheduled.isNotEmpty ||
          result.cancelledIds.isNotEmpty ||
          _localReminderNotificationsEnabled) {
        await _refreshNotificationStatus();
      }
    } catch (_) {
      if (_disposed) {
        return;
      }
      notificationSyncError = 'Could not synchronize notifications. In-app reminders remain available.';
    }
  }

  Future<void> _readNotificationLaunchTarget() async {
    if (_disposed ||
        _launchTargetRead ||
        _notificationClient is! NotificationInteractionClient) {
      return;
    }
    final target = await (_notificationClient as NotificationInteractionClient)
        .launchTarget();
    _launchTargetRead = true;
    if (target != null && !_disposed) receiveNotificationTarget(target);
  }

  void _startPostStartupNotificationSync() {
    if (_postStartupNotificationSyncStarted) {
      return;
    }
    _postStartupNotificationSyncStarted = true;
    unawaited(() async {
      await _refreshNotificationStatus();
      if (_disposed) {
        return;
      }
      await _reconcileNotificationsBestEffort();
      if (!_disposed) {
        try {
          await _readNotificationLaunchTarget();
        } catch (_) {
          notificationSyncError = 'Notification initialization failed. Retry.';
        }
      }
      if (!_disposed) {
        notifyListeners();
      }
    }());
  }

  int _dataRevision = 0;
  int get dataRevision => _dataRevision;

  /// Bumped after a restore or undo so the shell returns to Home.
  int _homeNavigationRequests = 0;
  int get homeNavigationRequests => _homeNavigationRequests;

  Future<void> _reloadData({String? preferredVehicleId}) async {
    _activeVehicles = await _vehicleRepository.listActive();
    _archivedVehicles = await _vehicleRepository.listArchived();

    final selectedId =
        preferredVehicleId ?? await _settingsRepository.getSelectedVehicleId();
    final selected =
        _findActiveVehicle(selectedId) ??
        (_activeVehicles.isEmpty ? null : _activeVehicles.first);

    if (selected == null) {
      await _settingsRepository.setSelectedVehicleId(null);
      _dashboard = null;
      _dataRevision += 1;
      return;
    }

    if (selected.id != selectedId) {
      await _settingsRepository.setSelectedVehicleId(selected.id);
    }
    _dashboard = await _homeRepository.getVehicleDashboard(
      selected.id,
      now: _clock(),
    );
    _dataRevision += 1;
  }

  Vehicle? _findActiveVehicle(String? vehicleId) {
    if (vehicleId == null) {
      return null;
    }
    for (final vehicle in _activeVehicles) {
      if (vehicle.id == vehicleId) {
        return vehicle;
      }
    }
    return null;
  }

  ThemeMode _themeModeFromStorage(String? value) {
    switch (value) {
      case _themeLight:
        return ThemeMode.light;
      case _themeDark:
        return ThemeMode.dark;
      case _themeSystem:
      default:
        return ThemeMode.system;
    }
  }

  String _themeModeToStorage(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return _themeLight;
      case ThemeMode.dark:
        return _themeDark;
      case ThemeMode.system:
        return _themeSystem;
    }
  }

  Future<bool> _attachmentParentExists(
    AttachmentParentType parentType,
    String parentId,
  ) async {
    return switch (parentType) {
      AttachmentParentType.document =>
        await _documentRepository.getById(parentId) != null,
      AttachmentParentType.refuel =>
        await _refuelRepository.getById(parentId) != null,
      AttachmentParentType.service =>
        await _serviceRecordRepository.getById(parentId) != null,
      AttachmentParentType.expense =>
        await _expenseRepository.getById(parentId) != null,
      AttachmentParentType.income =>
        await _incomeRepository.getById(parentId) != null,
      AttachmentParentType.vehicle =>
        await _vehicleRepository.getById(parentId) != null,
    };
  }
}

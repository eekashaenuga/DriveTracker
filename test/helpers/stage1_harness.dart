import 'package:drivetracker/app/app.dart';
import 'package:drivetracker/app/app_controller.dart';
import 'package:drivetracker/features/attachments/domain/attachment_io.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_services.dart';

/// "Now" for Stage 1 tests: late November, matching the design mock-ups.
final stage1Now = DateTime(2026, 11, 26, 12);

const fiestaDraft = VehicleDraft(
  name: 'Ford Fiesta',
  make: 'Ford',
  model: 'Fiesta',
  registration: 'AB12 CDE',
  fuelType: FuelType.petrol,
  distanceUnit: DistanceUnit.miles,
  currentOdometer: 47000,
);

const jazzDraft = VehicleDraft(
  name: 'Honda Jazz',
  make: 'Honda',
  model: 'Jazz',
  registration: 'CD34 EFG',
  fuelType: FuelType.hybrid,
  distanceUnit: DistanceUnit.miles,
  currentOdometer: 12000,
);

/// Builds the real app on a fresh database seeded by [seed].
class Stage1App {
  Stage1App._(this.services, this.controller);

  final TestServices services;
  final DriveTrackerController controller;

  static Future<Stage1App> pump(
    WidgetTester tester, {
    Future<void> Function(TestServices services)? seed,
    DateTime? now,
    Size size = const Size(390, 844),
    double textScale = 1.0,
    ThemeMode themeMode = ThemeMode.light,
    bool disableAnimations = false,
    double devicePixelRatio = 3,
    Finder? ready,
  }) async {
    tester.view.physicalSize = size * devicePixelRatio;
    tester.view.devicePixelRatio = devicePixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    if (disableAnimations) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
    }
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });
    final services = createTestServices();
    if (seed != null) await tester.runAsync(() => seed(services));
    final clock = now ?? stage1Now;
    final controller = DriveTrackerController(
      database: services.database,
      clock: () => clock,
      attachmentStorage: ManagedAttachmentStorage(
        rootDirectory: () async => services.attachmentRoot,
      ),
      attachmentPicker: services.attachmentPicker,
      attachmentOpener: services.attachmentOpener,
    );
    await tester.runAsync(controller.initialize);
    if (themeMode != ThemeMode.system) {
      await tester.runAsync(() => controller.setThemeMode(themeMode));
    }
    await tester.pumpWidget(
      DriveTrackerApp(database: services.database, controller: controller),
    );
    await pumpUntil(
      tester,
      ready ?? find.byKey(const Key('homeDashboardList')),
    );
    return Stage1App._(services, controller);
  }
}

/// Pumps (letting real async work run) until [finder] matches.
Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = waitTimeout,
}) async {
  final clock = Stopwatch()..start();
  while (clock.elapsed < timeout) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

/// Real time a wait helper allows before failing. Database work uses real
/// I/O, so a busy machine needs a wall-clock budget, not a fixed poll count.
const waitTimeout = Duration(seconds: 15);

/// Lets queued database work finish so no timer is pending at test end.
Future<void> drainAsync(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Pumps until [condition] holds (for controller state after async work).
Future<void> pumpUntilTrue(
  WidgetTester tester,
  bool Function() condition, {
  Duration timeout = waitTimeout,
}) async {
  final clock = Stopwatch()..start();
  while (clock.elapsed < timeout) {
    if (condition()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(condition(), isTrue);
}

/// Taps and lets the resulting route or sheet settle.
Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await pumpUntil(tester, finder.hitTestable());
  await tester.tap(finder.hitTestable().first);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 20)),
  );
  await tester.pump(const Duration(milliseconds: 100));
}

/// A refuel draft at [odometer] on [day] (November 2026 unless [month]).
RefuelDraft refuelDraft(
  String vehicleId, {
  required int odometer,
  required int day,
  int month = 11,
  int litresMl = 40000,
  int totalMinor = 5596,
  int priceMicros = 1399000,
  bool full = true,
  bool missed = false,
  String? station = 'Tesco Extra',
}) => RefuelDraft(
  vehicleId: vehicleId,
  eventDateTime: DateTime(2026, month, day, 9),
  odometer: odometer,
  fuelType: FuelType.petrol,
  totalCostMinor: totalMinor,
  volumeMillilitres: litresMl,
  unitPriceMicrosPerLitre: priceMicros,
  isFullTank: full,
  missedPreviousRefuel: missed,
  station: station,
);

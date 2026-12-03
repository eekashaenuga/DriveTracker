import 'package:drivetracker/app/shell/shell_controller.dart';
import 'package:drivetracker/features/care/presentation/care_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/history_screen.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/insights/presentation/insights_detail_screen.dart';
import 'package:drivetracker/features/reminders/presentation/reminders_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'helpers/stage1_harness.dart';
import 'helpers/test_services.dart';

/// Sends Android's system back through the real binding.
Future<void> systemBack(WidgetTester t) async {
  await t.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(const MethodCall('popRoute')),
    (_) {},
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 400));
  await t.pump(const Duration(milliseconds: 600));
}

ShellController shellOf(WidgetTester t) => Provider.of<ShellController>(
  t.element(find.byKey(const Key('shellNavigationBar'))),
  listen: false,
);

Future<void> seedTwoVehicles(TestServices s) async {
  final fiesta = await s.vehicleService.addVehicle(fiestaDraft);
  await s.refuelService.createRefuel(
    refuelDraft(fiesta.id, odometer: 47100, day: 10),
  );
  // Added last, so the Jazz starts selected.
  final jazz = await s.vehicleService.addVehicle(jazzDraft);
  await s.refuelService.createRefuel(
    refuelDraft(jazz.id, odometer: 12100, day: 12),
  );
}

void main() {
  testWidgets('four destinations; add button on Home and History only', (
    t,
  ) async {
    await Stage1App.pump(
      t,
      seed: (s) => s.vehicleService.addVehicle(fiestaDraft),
    );
    final bar = find.byKey(const Key('shellNavigationBar'));
    for (final label in ['Home', 'History', 'Care', 'Insights']) {
      expect(
        find.descendant(of: bar, matching: find.text(label)),
        findsOneWidget,
      );
    }
    expect(find.byKey(const Key('mainActionButton')), findsOneWidget);
    expect(find.byTooltip('Add record'), findsOneWidget);

    await tapAndSettle(t, find.byKey(const Key('navHistory')));
    expect(find.byType(HistoryScreen), findsOneWidget);
    expect(find.byKey(const Key('mainActionButton')), findsOneWidget);

    await tapAndSettle(t, find.byKey(const Key('navCare')));
    expect(find.byType(CareScreen), findsOneWidget);
    expect(find.byKey(const Key('mainActionButton')), findsNothing);

    await tapAndSettle(t, find.byKey(const Key('navInsights')));
    expect(find.byKey(const Key('mainActionButton')), findsNothing);

    await tapAndSettle(t, find.byKey(const Key('navHome')));
    final size = t.getSize(find.byKey(const Key('mainActionButton')));
    expect(size, const Size(60, 60));
  });

  testWidgets('each tab keeps its own stack and choices', (t) async {
    await Stage1App.pump(t, seed: seedTwoVehicles);

    // Care: pick a segment, leave, come back.
    await tapAndSettle(t, find.byKey(const Key('navCare')));
    await tapAndSettle(t, find.byKey(const Key('careSegment_maintenance')));
    await tapAndSettle(t, find.byKey(const Key('navHome')));
    await tapAndSettle(t, find.byKey(const Key('navCare')));
    expect(shellOf(t).careSegment, CareSegment.maintenance);
    expect(find.byKey(const Key('maintenanceAddButton')), findsWidgets);

    // Insights: a detail page opened inside the tab survives a tab switch.
    await tapAndSettle(t, find.byKey(const Key('navHome')));
    await tapAndSettle(t, find.byKey(const Key('homeFuelEconomyMetric')));
    await pumpUntil(t, find.byType(InsightsDetailScreen));
    expect(shellOf(t).tab, ShellTab.insights);
    // The bar stays visible: the detail lives in the Insights tab.
    expect(find.byKey(const Key('shellNavigationBar')), findsOneWidget);
    await tapAndSettle(t, find.byKey(const Key('navHistory')));
    await tapAndSettle(t, find.byKey(const Key('navInsights')));
    expect(find.byType(InsightsDetailScreen), findsOneWidget);

    // Re-selecting the current tab returns it to its root.
    await tapAndSettle(t, find.byKey(const Key('navInsights')));
    expect(find.byType(InsightsDetailScreen), findsNothing);
  });

  testWidgets('back: inside the tab first, then Home, then exit', (t) async {
    final exits = <MethodCall>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exits.add(call);
        return null;
      },
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await Stage1App.pump(t, seed: seedTwoVehicles);

    // Insights detail → back → Insights root → back → Home.
    await tapAndSettle(t, find.byKey(const Key('homeMonthSpendMetric')));
    await pumpUntil(t, find.byType(InsightsDetailScreen));
    await systemBack(t);
    expect(find.byType(InsightsDetailScreen), findsNothing);
    expect(shellOf(t).tab, ShellTab.insights);
    await systemBack(t);
    expect(shellOf(t).tab, ShellTab.home);
    expect(exits, isEmpty);

    // Care root → back → Home.
    await tapAndSettle(t, find.byKey(const Key('navCare')));
    await systemBack(t);
    expect(shellOf(t).tab, ShellTab.home);
    expect(exits, isEmpty);

    // A pushed screen pops before anything else.
    await tapAndSettle(t, find.byKey(const Key('homeVehiclesDataButton')));
    expect(find.text('Vehicles & data'), findsOneWidget);
    await systemBack(t);
    expect(find.text('Vehicles & data'), findsNothing);
    expect(exits, isEmpty);

    // Home root → back exits the app.
    await systemBack(t);
    expect(exits, hasLength(1));
    await drainAsync(t);
  });

  testWidgets('a vehicle switch on Home applies to every tab', (t) async {
    final app = await Stage1App.pump(t, seed: seedTwoVehicles);
    expect(app.controller.selectedVehicle!.name, 'Honda Jazz');

    await tapAndSettle(t, find.byKey(const Key('navCare')));
    final care = find.byType(CareScreen);
    expect(
      find.descendant(of: care, matching: find.text('Honda Jazz')),
      findsWidgets,
    );
    await tapAndSettle(t, find.byKey(const Key('navInsights')));
    await pumpUntil(t, find.byKey(const Key('insightsVehicleSelector')));
    expect(
      find.descendant(
        of: find.byKey(const Key('insightsVehicleSelector')),
        matching: find.text('Honda Jazz'),
      ),
      findsOneWidget,
    );

    await tapAndSettle(t, find.byKey(const Key('navHome')));
    await tapAndSettle(t, find.byKey(const Key('selectedVehicleButton')));
    await pumpUntil(t, find.text('Select vehicle'));
    expect(find.text('Add vehicle'), findsOneWidget);
    await tapAndSettle(t, find.text('Ford Fiesta').last);
    await pumpUntilTrue(
      t,
      () => app.controller.selectedVehicle?.name == 'Ford Fiesta',
    );
    await drainAsync(t);
    expect(
      find.descendant(
        of: find.byKey(const Key('selectedVehicleButton')),
        matching: find.text('AB12 CDE'),
      ),
      findsOneWidget,
    );

    await tapAndSettle(t, find.byKey(const Key('navCare')));
    expect(
      find.descendant(of: care, matching: find.text('Ford Fiesta')),
      findsWidgets,
    );
    await tapAndSettle(t, find.byKey(const Key('navInsights')));
    await pumpUntil(
      t,
      find.descendant(
        of: find.byKey(const Key('insightsVehicleSelector')),
        matching: find.text('Ford Fiesta'),
      ),
    );
  });

  testWidgets('"See all" opens Care → Due for the selected vehicle', (t) async {
    await Stage1App.pump(t, seed: seedTwoVehicles);
    await tapAndSettle(t, find.byKey(const Key('homeComingUpSeeAll')));
    expect(shellOf(t).tab, ShellTab.care);
    expect(shellOf(t).careSegment, CareSegment.due);
    await pumpUntil(t, find.byType(RemindersScreen));
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await t.pump();
  });

  testWidgets('Care routing scopes Due and Documents to a vehicle', (t) async {
    late String fiestaId;
    late String docId;
    final app = await Stage1App.pump(
      t,
      seed: (s) async {
        final fiesta = await s.vehicleService.addVehicle(fiestaDraft);
        fiestaId = fiesta.id;
        docId = (await s.documentService.createDocument(
          VehicleDocumentDraft(
            vehicleId: fiesta.id,
            category: 'Insurance',
            title: 'Fiesta policy',
            expiryDate: DateTime(2026, 12, 20),
          ),
        )).id;
        await s.vehicleService.addVehicle(jazzDraft);
      },
    );
    expect(app.controller.selectedVehicle!.name, 'Honda Jazz');

    shellOf(t).openCare(segment: CareSegment.due, vehicleId: fiestaId);
    await t.pump();
    await pumpUntil(t, find.byKey(Key('documentReminder_$docId')));
    final reminders = t.widget<RemindersScreen>(find.byType(RemindersScreen));
    expect(reminders.initialVehicleId, fiestaId);
    expect(reminders.embedded, isTrue);
    // Home's selection is untouched.
    expect(app.controller.selectedVehicle!.name, 'Honda Jazz');

    shellOf(t).openCare(segment: CareSegment.documents, vehicleId: fiestaId);
    await t.pump();
    await pumpUntil(t, find.byKey(const Key('documentsLoaded')));
    expect(find.text('Fiesta policy'), findsWidgets);
    await drainAsync(t);
  });

  testWidgets('reduced motion: routes and sheets appear without animation', (
    t,
  ) async {
    await Stage1App.pump(
      t,
      seed: (s) => s.vehicleService.addVehicle(fiestaDraft),
      disableAnimations: true,
    );
    await t.tap(find.byKey(const Key('mainActionButton')));
    await t.pump();
    await t.pump();
    expect(
      find.byKey(const Key('actionRefuelTile')).hitTestable(),
      findsOneWidget,
    );
    await t.tap(find.byKey(const Key('addRecordSheetClose')));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('homeVehiclesDataButton')));
    await t.pump();
    await t.pump();
    expect(find.text('Vehicles & data').hitTestable(), findsOneWidget);
  });
}

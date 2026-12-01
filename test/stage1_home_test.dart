import 'package:drivetracker/features/daily_records/domain/expense.dart';
import 'package:drivetracker/features/daily_records/domain/income.dart';
import 'package:drivetracker/features/daily_records/domain/income_activity.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_item.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle_draft.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/stage1_harness.dart';
import 'helpers/test_services.dart';

/// The design's "full" Home: two valid intervals, spend, Coming up items and
/// recent earnings.
Future<void> seedFullHome(TestServices s) async {
  final v = await s.vehicleService.addVehicle(fiestaDraft);
  await s.refuelService.createRefuel(refuelDraft(v.id, odometer: 47100, day: 10));
  await s.refuelService.createRefuel(refuelDraft(v.id, odometer: 47500, day: 17));
  await s.refuelService.createRefuel(
    refuelDraft(v.id, odometer: 47950, day: 24, totalMinor: 5820, litresMl: 41601),
  );
  await s.expenseService.createExpense(
    ExpenseDraft(
      vehicleId: v.id,
      categoryId: 'cat_expense_parking',
      eventDateTime: DateTime(2026, 11, 20, 9),
      amountMinor: 4430,
      merchant: 'Car park',
    ),
  );
  await s.incomeService.createIncome(
    IncomeDraft(
      vehicleId: v.id,
      categoryId: 'cat_income_delivery',
      eventDateTime: DateTime(2026, 11, 25, 18),
      amountMinor: 7150,
      activity: const IncomeActivity(type: IncomeActivityType.delivery),
    ),
  );
  final oil = await s.maintenanceItemService.createMaintenanceItem(
    MaintenanceItemDraft(
      vehicleId: v.id,
      name: 'Oil & filter',
      mileageInterval: 6000,
    ),
  );
  await s.serviceRecordService.createBaselineCompletion(
    item: oil,
    eventDateTime: DateTime(2026, 5, 1, 9),
    odometer: 42850,
  );
  await s.documentService.createDocument(
    VehicleDocumentDraft(
      vehicleId: v.id,
      category: 'MOT',
      title: 'MOT',
      expiryDate: DateTime(2026, 12, 14),
    ),
  );
  await s.documentService.createDocument(
    VehicleDocumentDraft(vehicleId: v.id, category: 'Tax', title: 'Vehicle tax'),
  );
}

Finder _inCard(String key, Finder finder) =>
    find.descendant(of: find.byKey(Key(key)), matching: finder);

void main() {
  testWidgets('full data: odometer, Coming up, stats and Recent', (t) async {
    await Stage1App.pump(t, seed: seedFullHome);

    // Header.
    expect(find.text('Ford Fiesta'), findsOneWidget);
    expect(find.text('AB12 CDE'), findsOneWidget);
    expect(find.byTooltip('Vehicles, data and settings'), findsOneWidget);

    // Odometer with its source and age.
    expect(find.text('47,950 mi'), findsOneWidget);
    expect(find.text('From refuel · 2 days ago'), findsOneWidget);

    // Coming up: MOT and oil are both "upcoming"; dated before mileage-only
    // within a severity, then undated tax.
    final rows = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('homeComingUp_'),
    );
    expect(rows, findsNWidgets(3));
    expect(find.text('Oil & filter'), findsOneWidget);
    expect(find.text('Due at 48,850 mi'), findsOneWidget);
    expect(find.text('900 mi'), findsOneWidget);
    expect(find.text('MOT expires'), findsOneWidget);
    expect(find.text('14 Dec 2026'), findsOneWidget);
    expect(find.text('18 days'), findsOneWidget);
    expect(find.text('Vehicle tax'), findsOneWidget);
    expect(find.text('No due date recorded'), findsOneWidget);
    expect(find.text('Add date'), findsOneWidget);
    expect(
      t.getTopLeft(find.text('MOT expires')).dy,
      lessThan(t.getTopLeft(find.text('Oil & filter')).dy),
    );
    expect(
      t.getTopLeft(find.text('Oil & filter')).dy,
      lessThan(t.getTopLeft(find.text('Vehicle tax')).dy),
    );

    // Spend this month: three refuels and the car park.
    expect(find.text('Spent · November'), findsOneWidget);
    expect(_inCard('homeMonthSpendMetric', find.text('£214.42')), findsOneWidget);
    expect(find.text('Fuel £170.12 · Other £44.30'), findsOneWidget);

    // Economy: latest interval, delta against two intervals, fills.
    expect(_inCard('homeFuelEconomyMetric', find.text('49.2 mpg')), findsOneWidget);
    expect(find.text('▲ 1.8 vs your average'), findsOneWidget);
    expect(find.text('From 2 fills, 450 mi'), findsOneWidget);

    // Recent: the last two records, earnings with "+".
    await t.scrollUntilVisible(
      find.byKey(const Key('homeRecentActivityList')),
      200,
      scrollable: find.descendant(
        of: find.byKey(const Key('homeDashboardList')),
        matching: find.byType(Scrollable),
      ),
    );
    final recent = find.byKey(const Key('homeRecentActivityList'));
    expect(
      find.descendant(of: recent, matching: find.text('+£71.50')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: recent, matching: find.text('£58.20')),
      findsOneWidget,
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('no records: the first-refuel card replaces stats and Recent', (
    t,
  ) async {
    // A new vehicle has only its starting odometer reading.
    await Stage1App.pump(t, seed: (s) => s.vehicleService.addVehicle(fiestaDraft));
    expect(find.text('47,000 mi'), findsOneWidget);
    expect(find.textContaining('Manual reading · '), findsOneWidget);
    expect(find.byKey(const Key('homeUpdateOdometerButton')), findsOneWidget);
    expect(
      find.text('Add your first refuel to start tracking costs and economy'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('homeFirstRefuelButton')), findsOneWidget);
    expect(find.byKey(const Key('homeMonthSpendMetric')), findsNothing);
    expect(find.byKey(const Key('homeFuelEconomyMetric')), findsNothing);
    expect(find.byKey(const Key('homeRecentActivityList')), findsNothing);
    expect(
      find.text('Nothing due — add your MOT, insurance or tax dates'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('homeComingUpAdd')), findsOneWidget);
  });

  testWidgets('records but no odometer reading', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.expenseService.createExpense(
          ExpenseDraft(
            vehicleId: v.id,
            categoryId: 'cat_expense_parking',
            eventDateTime: DateTime(2026, 11, 3, 9),
            amountMinor: 350,
          ),
        );
        // Legacy data can lack any reading; unknown stays unknown.
        final db = await s.database.database;
        await db.delete(
          'odometer_entries',
          where: 'vehicle_id = ?',
          whereArgs: [v.id],
        );
      },
    );
    expect(find.text('No odometer reading yet'), findsOneWidget);
    expect(find.byKey(const Key('homeOdometerSource')), findsNothing);
    expect(find.text('Fuel £0.00 · Other £3.50'), findsOneWidget);
  });

  testWidgets('no valid interval yet: helper text and no number', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47100, day: 10),
        );
      },
    );
    expect(
      _inCard('homeFuelEconomyMetric', find.text('Needs two full fills')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('homeEconomyValue')), findsNothing);
    expect(find.byKey(const Key('homeEconomyDelta')), findsNothing);
    expect(find.textContaining('mpg'), findsNothing);
  });

  testWidgets('exactly one interval: number but no delta line', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47100, day: 10),
        );
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47500, day: 17),
        );
      },
    );
    expect(find.text('45.5 mpg'), findsOneWidget);
    expect(find.text('From 2 fills, 400 mi'), findsOneWidget);
    expect(find.byKey(const Key('homeEconomyDelta')), findsNothing);
    expect(find.textContaining('vs your average'), findsNothing);
  });

  testWidgets('economy follows the vehicle unit (L/100 km)', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        // No UI sets this until Stage 5; write the V7 column directly.
        final db = await s.database.database;
        await db.update(
          'vehicles',
          {'economy_unit': EconomyUnit.litresPer100Km.storageValue},
          where: 'id = ?',
          whereArgs: [v.id],
        );
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47100, day: 10),
        );
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47500, day: 17),
        );
      },
    );
    // 400 mi on 40 L = 6.2 L/100 km; never shown as mpg.
    expect(find.text('6.2 L/100 km'), findsOneWidget);
    expect(find.textContaining('mpg'), findsNothing);
  });

  testWidgets('undated tax is never shown as overdue', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.documentService.createDocument(
          VehicleDocumentDraft(
            vehicleId: v.id,
            category: 'Tax',
            title: 'Vehicle tax',
          ),
        );
      },
    );
    expect(find.text('No due date recorded'), findsOneWidget);
    expect(find.text('Add date'), findsOneWidget);
    expect(find.textContaining('verdue'), findsNothing);
    expect(find.textContaining('xpired'), findsNothing);
    final semantics = t.getSemantics(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'homeComingUp_document_',
            ),
      ),
    );
    expect(semantics.label, isNot(contains('overdue')));
  });

  testWidgets('overdue item uses the error wording', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.documentService.createDocument(
          VehicleDocumentDraft(
            vehicleId: v.id,
            category: 'Insurance',
            title: 'Insurance policy',
            expiryDate: DateTime(2026, 11, 23),
          ),
        );
      },
    );
    expect(find.text('Insurance renews'), findsOneWidget);
    expect(find.text('Expired 3 days ago'), findsOneWidget);
  });

  testWidgets('mileage-only item shows distance left', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        final tyres = await s.maintenanceItemService.createMaintenanceItem(
          MaintenanceItemDraft(
            vehicleId: v.id,
            name: 'Tyres — rotate',
            mileageInterval: 6000,
          ),
        );
        await s.serviceRecordService.createBaselineCompletion(
          item: tyres,
          eventDateTime: DateTime(2026, 3, 1, 9),
          odometer: 44900,
        );
      },
    );
    expect(find.text('Tyres — rotate'), findsOneWidget);
    expect(find.text('Due at 50,900 mi'), findsOneWidget);
    expect(find.text('3,900 mi'), findsOneWidget);
  });

  testWidgets('a month with zero spend shows a known £0.00', (t) async {
    await Stage1App.pump(
      t,
      seed: (s) async {
        final v = await s.vehicleService.addVehicle(fiestaDraft);
        await s.refuelService.createRefuel(
          refuelDraft(v.id, odometer: 47100, day: 10, month: 10),
        );
      },
    );
    expect(_inCard('homeMonthSpendMetric', find.text('£0.00')), findsOneWidget);
    expect(find.text('Fuel £0.00 · Other £0.00'), findsOneWidget);
  });

  testWidgets('Coming up rows read as one sentence', (t) async {
    final handle = t.ensureSemantics();
    await Stage1App.pump(t, seed: seedFullHome);
    expect(
      find.bySemanticsLabel('MOT expires 14 December 2026, 18 days left'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Oil & filter, due at 48,850 miles, 900 miles left',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('Home works at text scale 2.0 and in landscape', (t) async {
    for (final size in [const Size(390, 844), const Size(844, 390)]) {
      await Stage1App.pump(t, seed: seedFullHome, size: size, textScale: 2);
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(
        find.byKey(const Key('homeMonthSpendValue')),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('homeDashboardList')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(t.takeException(), isNull);
      // Money is never truncated with an ellipsis.
      final spend = t.widget<Text>(find.byKey(const Key('homeMonthSpendValue')));
      expect(spend.overflow, isNot(TextOverflow.ellipsis));
      await t.pumpWidget(const SizedBox());
    }
  });
}

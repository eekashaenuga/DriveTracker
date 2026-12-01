import 'package:drivetracker/features/daily_records/domain/income.dart';
import 'package:drivetracker/features/daily_records/domain/income_activity.dart';
import 'package:drivetracker/features/daily_records/presentation/refuel_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/stage1_harness.dart';
import 'helpers/test_services.dart';

String _fieldText(WidgetTester t, String key) =>
    t.widget<TextFormField>(find.byKey(Key(key))).controller!.text;

Future<void> openSheet(WidgetTester t) async {
  await tapAndSettle(t, find.byKey(const Key('mainActionButton')));
  await pumpUntil(t, find.byKey(const Key('addRecordSheet')));
}

Future<void> seedRepeatable(TestServices s) async {
  final v = await s.vehicleService.addVehicle(fiestaDraft);
  await s.refuelService.createRefuel(
    refuelDraft(
      v.id,
      odometer: 47410,
      day: 24,
      totalMinor: 5820,
      litresMl: 41601,
      priceMicros: 1399000,
    ),
  );
  await s.incomeService.createIncome(
    IncomeDraft(
      vehicleId: v.id,
      categoryId: 'cat_income_delivery',
      eventDateTime: DateTime(2026, 11, 22, 18),
      amountMinor: 7150,
      activity: const IncomeActivity(type: IncomeActivityType.delivery),
    ),
  );
}

void main() {
  testWidgets('sheet shows the design header, tiles and calculator', (t) async {
    await Stage1App.pump(t, seed: (s) => s.vehicleService.addVehicle(fiestaDraft));
    await openSheet(t);
    expect(find.text('Add a record'), findsOneWidget);
    expect(find.text('to Ford Fiesta · AB12 CDE'), findsOneWidget);
    expect(find.byTooltip('Close'), findsOneWidget);
    for (final label in [
      'Refuel',
      'Expense',
      'Service',
      'Earnings',
      'Document',
      'Odometer',
    ]) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    // 3×2 grid on a 390 dp phone.
    final refuel = t.getTopLeft(find.byKey(const Key('actionRefuelTile')));
    final service = t.getTopLeft(find.byKey(const Key('actionServiceTile')));
    final earnings = t.getTopLeft(find.byKey(const Key('actionIncomeTile')));
    expect(service.dy, refuel.dy);
    expect(earnings.dy, greaterThan(refuel.dy));
    expect(earnings.dx, refuel.dx);
    // Nothing to repeat yet.
    expect(find.text('Repeat a recent one'), findsNothing);
    expect(find.text('Fuel calculator'), findsOneWidget);
    await tapAndSettle(t, find.byKey(const Key('addRecordSheetClose')));
    expect(find.byKey(const Key('addRecordSheet')), findsNothing);
  });

  final routes = <(String, String, String)>[
    ('actionRefuelTile', 'Add refuel', 'refuelVehicleField'),
    ('actionExpenseTile', 'Add expense', 'expenseVehicleField'),
    ('actionServiceTile', 'Add service', 'serviceVehicleField'),
    ('actionIncomeTile', 'Add income', 'incomeVehicleField'),
    ('actionDocumentTile', 'Add document', 'documentVehicleField'),
  ];
  for (final (tile, title, vehicleField) in routes) {
    testWidgets('$tile opens "$title" for the selected vehicle', (t) async {
      final app = await Stage1App.pump(
        t,
        seed: (s) async {
          await s.vehicleService.addVehicle(fiestaDraft);
          await s.vehicleService.addVehicle(jazzDraft);
        },
      );
      expect(app.controller.selectedVehicle!.name, 'Honda Jazz');
      await openSheet(t);
      await tapAndSettle(t, find.byKey(Key(tile)));
      await pumpUntil(t, find.byKey(Key(vehicleField)));
      expect(find.text(title), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(Key(vehicleField)),
          matching: find.text('Honda Jazz'),
        ),
        findsWidgets,
      );
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await t.pump();
    });
  }

  testWidgets('Odometer and calculator open their screens', (t) async {
    await Stage1App.pump(t, seed: (s) => s.vehicleService.addVehicle(fiestaDraft));
    await openSheet(t);
    await tapAndSettle(t, find.byKey(const Key('actionOdometerTile')));
    await pumpUntil(t, find.text('Update odometer'));
    await tapAndSettle(t, find.byTooltip('Back'));
    await openSheet(t);
    await tapAndSettle(t, find.byKey(const Key('addRecordSheetCalculator')));
    await pumpUntil(t, find.byKey(const Key('fuelCalculatorScreen')));
  });

  testWidgets('repeat refuel pre-fills only station, fuel, tank and price', (
    t,
  ) async {
    final app = await Stage1App.pump(t, seed: seedRepeatable);
    await openSheet(t);
    expect(find.text('Repeat a recent one'), findsOneWidget);
    expect(find.text('Refuel at Tesco Extra'), findsOneWidget);
    expect(find.text('Full tank · Petrol · last 139.9p/L'), findsOneWidget);

    await tapAndSettle(t, find.byKey(const Key('repeatRefuelRow')));
    await pumpUntil(t, find.byKey(const Key('refuelVehicleField')));
    expect(find.text('Add refuel'), findsOneWidget);
    expect(_fieldText(t, 'refuelUnitPriceField'), '139.9');
    final station = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == 'Tesco Extra',
    );
    await t.scrollUntilVisible(
      station,
      300,
      scrollable: find
          .descendant(
            of: find.byType(RefuelFormScreen),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(station, findsOneWidget);
    // Never pre-filled: odometer, litres, total, date.
    expect(_fieldText(t, 'refuelOdometerField'), isEmpty);
    expect(_fieldText(t, 'refuelVolumeField'), isEmpty);
    expect(_fieldText(t, 'refuelTotalCostField'), isEmpty);
    expect(find.textContaining('2026-11-24'), findsNothing);
    final fullTank = t.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'Full tank'),
    );
    expect(fullTank.value, isTrue);

    // Leaving without Save creates nothing.
    await tapAndSettle(t, find.byTooltip('Back'));
    final refuels = await t.runAsync(
      () => app.services.refuels.listForVehicle(
        app.controller.selectedVehicle!.id,
      ),
    );
    expect(refuels, hasLength(1));
  });

  testWidgets('repeat earnings opens the form with the template selected', (
    t,
  ) async {
    final app = await Stage1App.pump(t, seed: seedRepeatable);
    await openSheet(t);
    expect(find.text('Delivery shift'), findsOneWidget);
    expect(find.textContaining('Template · last used'), findsOneWidget);
    await tapAndSettle(t, find.byKey(const Key('repeatIncomeRow')));
    await pumpUntil(t, find.byKey(const Key('incomeVehicleField')));
    expect(find.text('Add income'), findsOneWidget);
    await pumpUntil(t, find.byKey(const ValueKey('activityTemplate_delivery')));
    // Money is never copied.
    expect(find.text('71.50'), findsNothing);
    await tapAndSettle(t, find.byTooltip('Back'));
    final incomes = await t.runAsync(
      () => app.services.incomes.listForVehicle(
        app.controller.selectedVehicle!.id,
      ),
    );
    expect(incomes, hasLength(1));
  });

  testWidgets('sheet works at text scale 2.0 and in landscape', (t) async {
    for (final size in [const Size(390, 844), const Size(844, 390)]) {
      await Stage1App.pump(t, seed: seedRepeatable, size: size, textScale: 2);
      await openSheet(t);
      expect(t.takeException(), isNull);
      await t.scrollUntilVisible(
        find.byKey(const Key('addRecordSheetCalculator')),
        200,
        scrollable: find.descendant(
          of: find.byKey(const Key('addRecordSheet')),
          matching: find.byType(Scrollable),
        ),
      );
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });
}

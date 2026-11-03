import 'package:drivetracker/app/app_controller.dart';
import 'package:drivetracker/app/theme/dt_theme.dart';
import 'package:drivetracker/features/attachments/domain/attachment.dart';
import 'package:drivetracker/features/documents/presentation/documents_screen.dart';
import 'package:drivetracker/features/documents/presentation/vehicle_documents_overview.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicles_screen.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_details_screen.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_selector_sheet.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_form_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/refuel_form_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/expense_form_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/income_form_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/history_record_row.dart';
import 'package:drivetracker/features/daily_records/domain/daily_activity.dart';
import 'package:drivetracker/features/maintenance/presentation/service_form_screen.dart';
import 'package:drivetracker/features/documents/presentation/document_form_screen.dart';
import 'package:drivetracker/shared/widgets/dt_vehicle_card.dart';
import 'package:drivetracker/shared/widgets/dt_activity_row.dart';
import 'package:drivetracker/shared/widgets/dt_load_error.dart';
import 'package:drivetracker/shared/widgets/dt_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'helpers/report_fixture.dart';
import 'm7_reliability_test.dart' show waitFor;

class QueryProbe extends DriveTrackerController {
  QueryProbe({required super.database}) : super(clock: () => reportNow);
  int odometerCalls = 0, attachmentCalls = 0, revision = 0;
  void rebuild() => notifyListeners();
  void invalidate() {
    revision++;
    notifyListeners();
  }

  @override
  int get dataRevision => super.dataRevision + revision;
  @override
  Future<int?> currentOdometerForVehicle(String id) {
    odometerCalls++;
    return super.currentOdometerForVehicle(id);
  }

  @override
  Future<List<Attachment>> attachmentsForParent(
    AttachmentParentType type,
    String id,
  ) {
    attachmentCalls++;
    return super.attachmentsForParent(type, id);
  }
}

Future<QueryProbe> controller(WidgetTester t) async {
  late QueryProbe c;
  await t.runAsync(() async {
    final (s, _) = await reportFixture();
    c = QueryProbe(database: s.database);
    await c.initialize();
  });
  addTearDown(c.dispose);
  return c;
}

Future<void> mount(
  WidgetTester t,
  Widget child, {
  QueryProbe? c,
  Size size = const Size(320, 700),
  double scale = 1,
  bool dark = false,
  double keyboard = 0,
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  Widget app = MaterialApp(
    theme: dark ? DTTheme.dark() : DTTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(scale),
        viewInsets: EdgeInsets.only(bottom: keyboard),
        disableAnimations: true,
      ),
      child: child!,
    ),
    home: child,
  );
  if (c != null) {
    app = ChangeNotifierProvider<DriveTrackerController>.value(
      value: c,
      child: app,
    );
  }
  await t.pumpWidget(app);
  await t.pump();
}

Future<void> databaseIdle(WidgetTester t) async {
  await t.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await t.pump();
}

void main() {
  for (final scale in [1.0, 1.3, 1.5, 2.0]) {
    for (final landscape in [false, true]) {
      testWidgets(
        'selector reachable ${landscape ? 'landscape' : 'compact'} scale=$scale',
        (t) async {
          final c = await controller(t);
          await mount(
            t,
            Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showVehicleSelectorSheet(context),
                  child: const Text('Open'),
                ),
              ),
            ),
            c: c,
            size: landscape ? const Size(640, 320) : const Size(320, 640),
            scale: scale,
            dark: scale >= 1.5,
          );
          await t.tap(find.text('Open'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 400));
          expect(t.takeException(), isNull);
          final add = find.byKey(const Key('selectorAddVehicleButton'));
          if (!add.hitTestable().evaluate().isNotEmpty) {
            await t.scrollUntilVisible(
              add,
              180,
              scrollable: find.byType(Scrollable).last,
            );
          }
          await Scrollable.ensureVisible(t.element(add), alignment: 1);
          await t.pump();
          expect(add.hitTestable(), findsOneWidget);
          expect(find.text('My Fiesta'), findsWidgets);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
  for (final scale in [1.0, 1.5, 2.0]) {
    testWidgets(
      'vehicle title badge actions and full mileage at scale=$scale',
      (t) async {
        final v = Vehicle(
          id: 'v',
          name: 'My Fiesta family vehicle',
          make: 'Ford',
          model: 'Fiesta',
          fuelType: FuelType.petrol,
          distanceUnit: DistanceUnit.miles,
          isArchived: false,
          createdAt: reportNow,
          updatedAt: reportNow,
        );
        await mount(
          t,
          Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: DTVehicleCard(
                vehicle: v,
                isSelected: true,
                currentOdometerLabel: '123,456,789 mi',
                onTap: () {},
                trailing: IconButton(
                  tooltip: 'Vehicle actions',
                  onPressed: () {},
                  icon: const Icon(Icons.more_vert),
                ),
              ),
            ),
          ),
          scale: scale,
          dark: scale == 2,
        );
        expect(t.takeException(), isNull);
        final paragraph = t.renderObject<RenderParagraph>(
          find.text('123,456,789 mi'),
        );
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: 'Current mileage must remain readable',
        );
        expect(t.getSize(find.text(v.name)).width, greaterThan(60));
        expect(find.byTooltip('Vehicle actions').hitTestable(), findsOneWidget);
      },
    );
    testWidgets(
      'activity amount and useful title remain readable scale=$scale',
      (t) async {
        await mount(
          t,
          const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: DTActivityRow(
                icon: Icons.payments,
                title: 'Airport parking',
                subtitle: 'Long merchant and category description',
                trailing: Text('£1,234,567.89'),
              ),
            ),
          ),
          scale: scale,
          dark: scale == 2,
        );
        expect(t.takeException(), isNull);
        expect(
          t
              .renderObject<RenderParagraph>(find.text('Airport parking'))
              .didExceedMaxLines,
          isFalse,
        );
      },
    );
  }
  testWidgets('History row already reflows long content at 2x', (t) async {
    final record = DailyActivity(
      type: DailyActivityType.expense,
      recordId: 'e',
      vehicleId: 'v',
      eventDateTime: reportNow,
      createdAt: reportNow,
      title: 'Airport parking with an unusually long category',
      subtitle: 'Long merchant and source',
      amountMinor: 123456789,
      vehicleName: 'A long family vehicle name',
      odometer: 123456789,
      vehicleDistanceUnit: DistanceUnit.miles,
    );
    await mount(
      t,
      Scaffold(
        body: SingleChildScrollView(
          child: HistoryRecordRow(
            record: record,
            showVehicle: true,
            onTap: () {},
          ),
        ),
      ),
      scale: 2,
      dark: true,
    );
    expect(t.takeException(), isNull);
  });
  for (final kind in [
    'vehicle',
    'refuel',
    'service',
    'expense',
    'income',
    'document',
  ]) {
    testWidgets('$kind keyboard validation and retained input', (t) async {
      final c = await controller(t);
      final screen = switch (kind) {
        'vehicle' => const VehicleFormScreen(),
        'refuel' => const RefuelFormScreen(),
        'service' => const ServiceFormScreen(),
        'expense' => const ExpenseFormScreen(),
        'income' => const IncomeFormScreen(),
        _ => const DocumentFormScreen(),
      };
      final saveKey = switch (kind) {
        'vehicle' => 'saveVehicleButton',
        'refuel' => 'saveRefuelButton',
        'service' => 'saveServiceButton',
        'expense' => 'saveExpenseButton',
        'income' => 'saveIncomeButton',
        _ => 'saveDocumentButton',
      };
      await mount(
        t,
        screen,
        c: c,
        size: const Size(360, 740),
        scale: 1.5,
        dark: true,
        keyboard: 260,
      );
      await databaseIdle(t);
      final save = find.byKey(Key(saveKey));
      expect(save, findsOneWidget);
      expect(
        t.getBottomLeft(save).dy,
        lessThanOrEqualTo(480),
        reason: 'Save must be above keyboard',
      );
      final input = kind == 'vehicle'
          ? find.byKey(const Key('vehicleNameField'))
          : find.byWidgetPredicate(
              (w) => w is TextField && w.decoration?.labelText == 'Notes',
            );
      await t.scrollUntilVisible(
        input,
        120,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      await t.enterText(input, 'QA retained $kind');
      final entered = kind == 'vehicle'
          ? t.widget<TextFormField>(input).controller!
          : t.widget<TextField>(input).controller!;
      await t.tap(save);
      await t.pump();
      await databaseIdle(t);
      expect(entered.text, 'QA retained $kind');
      if (kind == 'refuel' || kind == 'expense') {
        final error = find.text(
          kind == 'refuel' ? 'Total cost is required.' : 'Amount is required.',
        );
        await t.scrollUntilVisible(
          error,
          100,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await Scrollable.ensureVisible(t.element(error), alignment: 1);
        await t.pump();
        final viewport = t
            .getRect(
              find
                  .byWidgetPredicate(
                    (w) =>
                        w is Scrollable &&
                        w.axisDirection == AxisDirection.down,
                  )
                  .first,
            )
            .inflate(1);
        final errorRect = t.getRect(error);
        expect(viewport.contains(errorRect.topLeft), isTrue);
        expect(viewport.contains(errorRect.bottomRight), isTrue);
      }
      expect(t.takeException(), isNull);
      await databaseIdle(t);
    });
  }
  for (final area in ['vehicles', 'details', 'documents', 'overview']) {
    testWidgets('$area unrelated rebuild does not repeat repository calls', (
      t,
    ) async {
      final c = await controller(t);
      final screen = switch (area) {
        'vehicles' => const VehiclesScreen(),
        'details' => VehicleDetailsScreen(vehicleId: c.selectedVehicle!.id),
        'documents' => const DocumentsScreen(),
        _ => Scaffold(
          body: SingleChildScrollView(
            child: VehicleDocumentsOverview(vehicleId: c.selectedVehicle!.id),
          ),
        ),
      };
      await mount(t, screen, c: c, size: const Size(420, 1200));
      await waitFor(
        t,
        () =>
            find.byType(CircularProgressIndicator).evaluate().isEmpty &&
            find.byType(LinearProgressIndicator).evaluate().isEmpty,
      );
      await databaseIdle(t);
      final before = (c.odometerCalls, c.attachmentCalls);
      c.rebuild();
      await t.pump();
      await databaseIdle(t);
      c.rebuild();
      await t.pump();
      await databaseIdle(t);
      final after = (c.odometerCalls, c.attachmentCalls);
      debugPrint(
        'QUERY $area initial=$before after-two-unrelated-rebuilds=$after',
      );
      expect(after, before);
      c.invalidate();
      await t.pump();
      await waitFor(
        t,
        () => c.odometerCalls + c.attachmentCalls > after.$1 + after.$2,
      );
      await databaseIdle(t);
      final refreshed = (c.odometerCalls, c.attachmentCalls);
      debugPrint('QUERY $area after-revision=$refreshed');
      expect(refreshed.$1 + refreshed.$2, greaterThan(after.$1 + after.$2));
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    'error Retry and icon control meet practical labeled tap sizing in both themes',
    (t) async {
      final handle = t.ensureSemantics();
      try {
        for (final dark in [false, true]) {
          await mount(
            t,
            Scaffold(
              body: Column(
                children: [
                  DTLoadError(
                    message: 'Could not load records.',
                    onRetry: () {},
                  ),
                  IconButton(
                    tooltip: 'Delete record',
                    onPressed: () {},
                    icon: const Icon(Icons.delete_outline),
                  ),
                ],
              ),
            ),
            scale: 1.5,
            dark: dark,
          );
          await expectLater(t, meetsGuideline(androidTapTargetGuideline));
          await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        }
      } finally {
        handle.dispose();
      }
    },
  );
  testWidgets('shared sheet already removes transitions for reduced motion', (
    t,
  ) async {
    await mount(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showDTBottomSheet<void>(
              context: context,
              builder: (_) =>
                  const SizedBox(height: 100, child: Text('Sheet content')),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pump();
    final sheet = t.widget<BottomSheet>(find.byType(BottomSheet));
    expect(sheet.animationController!.duration, Duration.zero);
    expect(t.takeException(), isNull);
  });
}

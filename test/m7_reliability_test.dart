import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:drivetracker/features/daily_records/domain/record_category.dart';
import 'package:drivetracker/features/daily_records/presentation/expense_form_screen.dart';
import 'package:drivetracker/features/daily_records/presentation/income_form_screen.dart';

import 'package:drivetracker/core/database/app_database.dart';

import 'package:drivetracker/app/app_controller.dart';
import 'package:drivetracker/app/theme/dt_theme.dart';
import 'package:drivetracker/features/attachments/domain/attachment.dart';
import 'package:drivetracker/features/attachments/presentation/attachment_panel.dart';
import 'package:drivetracker/features/data_safety/domain/data_safety_service.dart';
import 'package:drivetracker/features/data_safety/presentation/data_storage_screen.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/documents/presentation/documents_screen.dart';
import 'package:drivetracker/features/documents/presentation/document_details_screen.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_item.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_reminder.dart';
import 'package:drivetracker/features/maintenance/presentation/maintenance_screen.dart';
import 'package:drivetracker/features/maintenance/presentation/maintenance_item_details_screen.dart';
import 'package:drivetracker/features/maintenance/presentation/service_form_screen.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_details_screen.dart';
import 'package:drivetracker/shared/widgets/dt_primary_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'helpers/report_fixture.dart';

class FaultController extends DriveTrackerController {
  FaultController({required super.database})
    : db = database,
      super(clock: () => reportNow);
  final AppDatabase db;
  void rebuild() => notifyListeners();
  final failures = <String>{};
  final queries = <String, int>{};
  final mutations = <String, int>{};
  Completer<void>? mutationGate;
  bool missing = false;
  List<Attachment> cachedAttachments = [];
  int revision = 0;
  void revise() {
    revision++;
    notifyListeners();
  }

  @override
  int get dataRevision => super.dataRevision + revision;
  void check(String key) {
    queries.update(key, (n) => n + 1, ifAbsent: () => 1);
    if (failures.contains(key)) throw StateError('PRIVATE query details');
  }

  Future<void> mutate(String key) async {
    mutations.update(key, (n) => n + 1, ifAbsent: () => 1);
    await mutationGate?.future;
    throw StateError('PRIVATE mutation details');
  }

  @override
  Future<List<RecordCategory>> categoriesFor(
    RecordCategoryType type, {
    bool includeArchived = false,
  }) async {
    check('categories');
    return super.categoriesFor(type, includeArchived: includeArchived);
  }

  @override
  Future<DataStorageSummary> dataStorageSummary() async {
    check('storage');
    return super.dataStorageSummary();
  }

  @override
  Future<List<MaintenanceReminder>>
  maintenanceRemindersForSelectedVehicle() async {
    check('maintenance');
    return super.maintenanceRemindersForSelectedVehicle();
  }

  @override
  Future<MaintenanceItem?> maintenanceItemById(String id) async {
    check('item');
    return missing ? null : super.maintenanceItemById(id);
  }

  @override
  Future<List<MaintenanceItem>> maintenanceItemsForVehicle(
    String id, {
    bool includeArchived = false,
  }) async {
    check('items');
    return super.maintenanceItemsForVehicle(
      id,
      includeArchived: includeArchived,
    );
  }

  @override
  Future<List<VehicleDocument>> documentsForVehicle(
    String id, {
    bool includeArchived = false,
  }) async {
    check('documents');
    return super.documentsForVehicle(id, includeArchived: includeArchived);
  }

  @override
  Future<VehicleDocument?> documentById(String id) async {
    check('document');
    return missing ? null : super.documentById(id);
  }

  @override
  Future<List<Attachment>> attachmentsForParent(
    AttachmentParentType type,
    String id,
  ) async {
    check('attachments');
    return cachedAttachments
        .where((a) => a.parentType == type && a.parentId == id)
        .toList();
  }

  @override
  Future<bool> attachmentFileExists(Attachment attachment) async => false;
  @override
  Future<int?> currentOdometerForVehicle(String id) async {
    check('vehicle');
    return super.currentOdometerForVehicle(id);
  }

  @override
  Future<void> deleteServiceRecord(String id) => mutate('service');
  @override
  Future<void> archiveDocument(String id) => mutate('archive');
  @override
  Future<void> deleteDocumentPermanently(String id) => mutate('document');
  @override
  Future<void> removeAttachment(String id) => mutate('attachment');
  @override
  Future<void> archiveMaintenanceItem(String id) => mutate('item');
}

Future<void> waitFor(WidgetTester t, bool Function() ready) async {
  for (var i = 0; i < 250 && !ready(); i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await t.pump(const Duration(milliseconds: 20));
  }
  expect(ready(), isTrue);
}

Future<FaultController> setup(WidgetTester t) async {
  late FaultController c;
  await t.runAsync(() async {
    final (s, id) = await reportFixture();
    await (await s.database.database).insert(
      'maintenance_items',
      MaintenanceItem(
        id: 'item',
        vehicleId: id,
        name: 'Annual inspection',
        kind: MaintenanceRecordKind.expiry,
        expiryDate: DateTime(2026, 10, 30),
        mileageWarning: 1000,
        dateWarningDays: 30,
        reminderEnabled: true,
        isArchived: false,
        createdAt: reportNow,
        updatedAt: reportNow,
      ).toMap(),
    );
    await s.attachments.insert(
      Attachment(
        id: 'file',
        parentType: AttachmentParentType.document,
        parentId: 'tax',
        fileName: 'Policy.pdf',
        storedPath: 'attachments/test.pdf',
        createdAt: reportNow,
        updatedAt: reportNow,
      ),
    );
    c = FaultController(database: s.database);
    await c.initialize();
    c.cachedAttachments = await s.attachments.listForParent(
      AttachmentParentType.document,
      'tax',
    );
  });
  addTearDown(c.dispose);
  return c;
}

Future<void> show(
  WidgetTester t,
  FaultController c,
  Widget child, {
  double scale = 1,
}) async {
  await t.pumpWidget(
    ChangeNotifierProvider<DriveTrackerController>.value(
      value: c,
      child: MaterialApp(
        theme: DTTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            disableAnimations: true,
          ),
          child: child!,
        ),
        home: child,
      ),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets(
    'primary button long action wraps at large text without clipping',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => t.binding.setSurfaceSize(null));
      const label =
          'Save vehicle information and return to the previous screen';
      await t.pumpWidget(
        MaterialApp(
          theme: DTTheme.light(),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(16),
                child: DTPrimaryButton(label: label, onPressed: () {}),
              ),
            ),
          ),
        ),
      );
      expect(t.takeException(), isNull);
      expect(
        t.widget<Text>(find.text(label)).overflow,
        isNot(TextOverflow.ellipsis),
      );
      expect(t.getSize(find.byType(FilledButton)).height, greaterThan(52));
    },
  );
  for (final income in [false, true]) {
    testWidgets(
      'category Retry preserves ${income ? 'income' : 'expense'} form input',
      (t) async {
        final c = await setup(t);
        c.failures.add('categories');
        await show(
          t,
          c,
          income ? const IncomeFormScreen() : const ExpenseFormScreen(),
        );
        await waitFor(t, () => find.text('Retry').evaluate().isNotEmpty);
        final amount = find.byKey(
          Key(income ? 'incomeAmountField' : 'expenseAmountField'),
        );
        await t.ensureVisible(amount);
        await t.enterText(amount, '23.45');
        final amountController = t.widget<TextFormField>(amount).controller!;
        c.failures.remove('categories');
        await t.scrollUntilVisible(
          find.text('Retry'),
          -200,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await t.tap(find.text('Retry'));
        await waitFor(t, () => find.text('Retry').evaluate().isEmpty);
        expect(amountController.text, '23.45');
        expect(t.takeException(), isNull);
      },
    );
  }
  for (final kind in ['documents', 'attachments', 'maintenance']) {
    testWidgets('$kind genuinely empty remains an empty state', (t) async {
      final c = await setup(t);
      await t.runAsync(() async {
        final db = await c.db.database;
        await db.delete('documents');
        await db.delete('maintenance_items');
      });
      c.cachedAttachments = [];
      await show(
        t,
        c,
        kind == 'documents'
            ? const DocumentsScreen()
            : kind == 'maintenance'
            ? const MaintenanceScreen()
            : const Scaffold(
                body: AttachmentPanel(
                  parentType: AttachmentParentType.document,
                  parentId: 'tax',
                ),
              ),
      );
      final label = kind == 'documents'
          ? 'No documents yet'
          : kind == 'maintenance'
          ? 'No maintenance items have been added yet.'
          : 'No attachments';
      await waitFor(t, () => find.text(label).evaluate().isNotEmpty);
      expect(find.text('Retry'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  for (final kind in [
    'storage',
    'maintenance',
    'item',
    'items',
    'documents',
    'document',
    'attachments',
    'vehicle',
  ]) {
    testWidgets(
      '$kind failure Retry succeeds without pretending empty/missing',
      (t) async {
        final c = await setup(t);
        c.failures.add(kind);
        final screen = switch (kind) {
          'storage' => const DataStorageScreen(),
          'maintenance' => const MaintenanceScreen(),
          'item' => const MaintenanceItemDetailsScreen(itemId: 'item'),
          'items' => const ServiceFormScreen(),
          'documents' => const DocumentsScreen(),
          'document' => const DocumentDetailsScreen(documentId: 'tax'),
          'attachments' => const Scaffold(
            body: SingleChildScrollView(
              child: AttachmentPanel(
                parentType: AttachmentParentType.document,
                parentId: 'tax',
              ),
            ),
          ),
          _ => VehicleDetailsScreen(vehicleId: c.selectedVehicle!.id),
        };
        await show(t, c, screen);
        final retry = find.text('Retry');
        if (kind == 'items') {
          await t.scrollUntilVisible(
            find.byKey(const Key('serviceGarageField')),
            250,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          );
          await t.enterText(
            find.byKey(const Key('serviceGarageField')),
            'Preserved garage',
          );
          await t.scrollUntilVisible(
            retry,
            250,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          );
        }
        await waitFor(t, () => retry.evaluate().isNotEmpty);
        expect(find.textContaining('PRIVATE query details'), findsNothing);
        expect(find.textContaining('PRIVATE mutation details'), findsNothing);
        expect(find.text('Maintenance item not found'), findsNothing);
        expect(find.text('Document unavailable'), findsNothing);
        c.failures.remove(kind);
        await t.ensureVisible(retry.first);
        await t.tap(retry.first);
        await waitFor(t, () => retry.evaluate().isEmpty);
        await waitFor(
          t,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        expect(t.takeException(), isNull);
        if (kind == 'items') {
          await t.scrollUntilVisible(
            find.byKey(const Key('serviceGarageField')),
            -250,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          );
          expect(find.text('Preserved garage'), findsOneWidget);
        }
        if (kind == 'document') {
          expect(find.text('Vehicle tax record'), findsWidgets);
        }
        if (kind == 'item') {
          expect(find.text('Annual inspection'), findsWidgets);
        }
      },
    );
  }
  for (final kind in ['item', 'document']) {
    testWidgets('$kind genuinely missing is not a query failure', (t) async {
      final c = await setup(t);
      c.missing = true;
      await show(
        t,
        c,
        kind == 'item'
            ? const MaintenanceItemDetailsScreen(itemId: 'missing')
            : const DocumentDetailsScreen(documentId: 'missing'),
      );
      await waitFor(
        t,
        () => find
            .text(
              kind == 'item'
                  ? 'Maintenance item not found'
                  : 'Document unavailable',
            )
            .evaluate()
            .isNotEmpty,
      );
      expect(find.text('Retry'), findsNothing);
    });
  }
  testWidgets(
    'Maintenance Details reloads on revision, not ordinary notification rebuilds',
    (t) async {
      final c = await setup(t);
      await show(t, c, const MaintenanceItemDetailsScreen(itemId: 'item'));
      await waitFor(
        t,
        () => find.textContaining('2026-10-30').evaluate().isNotEmpty,
      );
      final before = c.queries['item'];
      c.rebuild();
      await t.pump();
      expect(c.queries['item'], before);
      await t.runAsync(() async {
        await (await c.db.database).update(
          'maintenance_items',
          {'expiry_date': '2026-10-20'},
          where: 'id = ?',
          whereArgs: ['item'],
        );
      });
      c.revise();
      await t.pump();
      await waitFor(t, () => find.text('Overdue').evaluate().isNotEmpty);
      expect(c.queries['item'], before! + 1);
    },
  );
  for (final kind in ['archive', 'document', 'service', 'attachment', 'item']) {
    testWidgets(
      '$kind failed destructive action retains content and blocks repeated taps',
      (t) async {
        final c = await setup(t);
        c.mutationGate = Completer<void>();
        Widget screen;
        if (kind == 'service') {
          final service = await t.runAsync(
            () => c.serviceRecordById('service'),
          );
          screen = ServiceFormScreen(service: service);
        } else if (kind == 'attachment') {
          screen = const Scaffold(
            body: SingleChildScrollView(
              child: AttachmentPanel(
                parentType: AttachmentParentType.document,
                parentId: 'tax',
              ),
            ),
          );
        } else if (kind == 'item') {
          screen = const MaintenanceItemDetailsScreen(itemId: 'item');
        } else {
          screen = const DocumentDetailsScreen(documentId: 'tax');
        }
        await show(t, c, screen);
        final Finder action;
        late VoidCallback repeat;
        if (kind == 'archive' || kind == 'document') {
          await waitFor(
            t,
            () => find.byTooltip('Document actions').evaluate().isNotEmpty,
          );
          final menuFinder = find.byWidgetPredicate(
            (w) => w is PopupMenuButton && w.tooltip == 'Document actions',
          );
          final dynamic menu = t.widget(menuFinder);
          final value = menu
              .itemBuilder(t.element(menuFinder))
              .whereType<PopupMenuItem>()
              .singleWhere(
                (i) =>
                    i.child is Text &&
                    (i.child as Text).data ==
                        (kind == 'archive' ? 'Archive' : 'Delete permanently'),
              )
              .value;
          repeat = () => menu.onSelected!(value);
          await t.tap(find.byTooltip('Document actions'));
          await t.pump();
          await t.pump(const Duration(milliseconds: 350));
          action = find.text(
            kind == 'archive' ? 'Archive' : 'Delete permanently',
          );
        } else {
          action = kind == 'service'
              ? find.byTooltip('Delete service')
              : kind == 'item'
              ? find.byKey(const Key('archiveMaintenanceItemButton'))
              : find.byTooltip('Remove Policy.pdf');
          await waitFor(t, () => action.evaluate().isNotEmpty);
          await t.ensureVisible(action);
          repeat = kind == 'item'
              ? t.widget<OutlinedButton>(action).onPressed!
              : t
                    .widget<IconButton>(
                      find
                          .ancestor(
                            of: action,
                            matching: find.byType(IconButton),
                          )
                          .first,
                    )
                    .onPressed!;
        }
        await t.tap(action);
        await t.pump();
        await t.pump(const Duration(milliseconds: 350));
        if (kind != 'archive') {
          final confirm = find.byKey(
            Key(switch (kind) {
              'service' => 'confirmDeleteServiceButton',
              'document' => 'confirmDeleteDocumentButton',
              'item' => 'confirmArchiveMaintenanceItemButton',
              _ => 'confirmRemoveAttachment_file',
            }),
          );
          await t.tap(confirm);
          await t.pump();
        }
        await waitFor(t, () => c.mutations[kind] == 1);
        repeat();
        repeat();
        await t.pump();
        if (kind == 'service') {
          await t.tap(find.byTooltip('Delete service'));
          await t.pump();
        }
        if (kind == 'attachment') {
          await t.tap(find.byTooltip('Remove Policy.pdf'));
          await t.pump();
        }
        expect(c.mutations[kind], 1);
        c.mutationGate!.complete();
        await waitFor(
          t,
          () => find.textContaining('Could not').evaluate().isNotEmpty,
        );
        expect(find.textContaining('PRIVATE query details'), findsNothing);
        expect(find.textContaining('PRIVATE mutation details'), findsNothing);
        expect(c.mutations[kind], 1);
        expect(t.takeException(), isNull);
        if (kind == 'document' || kind == 'archive') {
          expect(await t.runAsync(() => c.documentById('tax')), isNotNull);
        }
        if (kind == 'service') {
          expect(
            await t.runAsync(() => c.serviceRecordById('service')),
            isNotNull,
          );
        }
        if (kind == 'attachment') {
          expect(find.text('Policy.pdf'), findsOneWidget);
        }
      },
    );
  }
  testWidgets(
    'busy primary button retains action identity and disabled progress semantics',
    (t) async {
      final handle = t.ensureSemantics();

      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DTPrimaryButton(
              label: 'Save service',
              isLoading: true,
              onPressed: () => calls++,
            ),
          ),
        ),
      );
      final node = t.getSemantics(find.byType(DTPrimaryButton));
      expect(node.label, contains('Save service'));
      expect(node.value, contains('In progress'));
      expect(node.flagsCollection.isEnabled, Tristate.isFalse);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      await t.tap(find.byType(FilledButton));
      expect(calls, 0);
      handle.dispose();
    },
  );
}

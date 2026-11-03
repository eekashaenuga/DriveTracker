import 'dart:async';

import 'package:drivetracker/app/app_controller.dart';
import 'package:drivetracker/features/attachments/domain/attachment.dart';
import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/documents/presentation/documents_screen.dart';
import 'package:drivetracker/features/maintenance/presentation/maintenance_screen.dart';
import 'package:drivetracker/features/vehicles/presentation/vehicle_selector_sheet.dart';
import 'package:drivetracker/features/attachments/presentation/attachment_panel.dart';
import 'package:drivetracker/features/data_safety/presentation/data_storage_screen.dart';
import 'package:drivetracker/features/documents/presentation/document_form_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'm7_reliability_test.dart' show setup, show, waitFor;
import 'm7_pass2_test.dart' show mount;

class CountPresentationController extends DriveTrackerController {
  CountPresentationController({required super.database})
    : super(clock: () => DateTime(2026, 10, 24));
  Completer<List<Attachment>>? gate;
  bool fail = false;
  int revision = 0;
  @override
  int get dataRevision => super.dataRevision + revision;
  void refreshCount() {
    revision++;
    notifyListeners();
  }

  @override
  Future<List<Attachment>> attachmentsForParent(
    AttachmentParentType type,
    String id,
  ) async {
    if (fail) throw StateError('private count failure');
    if (gate != null) return gate!.future;
    return [];
  }
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('document missing-date wording respects type dark=$dark', (
      t,
    ) async {
      final c = await setup(t);
      await t.runAsync(() async {
        final db = await c.db.database;
        await db.delete('documents');
        for (final category in [
          'Vehicle tax',
          'MOT',
          'Insurance',
          'V5C / Logbook',
          'Receipt / Invoice',
          'Other',
        ]) {
          await db.insert(
            'documents',
            VehicleDocument(
              id: category,
              vehicleId: c.selectedVehicle!.id,
              category: category,
              title: 'Record $category',
              isArchived: false,
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ).toMap(),
          );
        }
      });
      await mount(
        t,
        ChangeNotifierProvider<DriveTrackerController>.value(
          value: c,
          child: const DocumentsScreen(),
        ),
        size: const Size(420, 1600),
        scale: 1.5,
        dark: dark,
      );
      await waitFor(
        t,
        () => find.byKey(const Key('documentsLoaded')).evaluate().isNotEmpty,
      );
      final list = find.byKey(const Key('documentsLoaded'));
      await t.drag(list, const Offset(0, -700));
      await t.pump();
      await waitFor(
        t,
        () => find
            .byKey(const Key('documentCard_Vehicle tax'))
            .evaluate()
            .isNotEmpty,
      );
      final tax = find.descendant(
        of: find.byKey(const Key('documentCard_Vehicle tax')),
        matching: find.textContaining('No due date recorded'),
      );
      expect(tax, findsOneWidget);
      expect(find.text('No expiry recorded'), findsNothing);
      for (final category in ['V5C / Logbook', 'Receipt / Invoice', 'Other']) {
        expect(
          find.descendant(
            of: find.byKey(Key('documentCard_$category')),
            matching: find.textContaining('No expiry date required'),
          ),
          findsOneWidget,
        );
      }
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
    'attachment count unknown and failed are distinct from genuine zero',
    (t) async {
      final seed = await setup(t);
      final c = CountPresentationController(database: seed.db);
      await t.runAsync(c.initialize);
      addTearDown(c.dispose);
      c.gate = Completer<List<Attachment>>();
      await mount(
        t,
        ChangeNotifierProvider<DriveTrackerController>.value(
          value: c,
          child: const DocumentsScreen(),
        ),
        size: const Size(420, 1400),
      );
      await waitFor(
        t,
        () => find.byKey(const Key('documentCard_tax')).evaluate().isNotEmpty,
      );
      final card = find.byKey(const Key('documentCard_tax'));
      expect(
        find.descendant(
          of: card,
          matching: find.text('Loading attachment count…'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text('0 attachments')),
        findsNothing,
      );
      c.gate!.complete([]);
      c.gate = null;
      await waitFor(
        t,
        () => find
            .descendant(of: card, matching: find.text('0 attachments'))
            .evaluate()
            .isNotEmpty,
      );
      c.fail = true;
      c.refreshCount();
      await t.pump();
      await waitFor(
        t,
        () => find
            .descendant(
              of: card,
              matching: find.text('Attachment count unavailable'),
            )
            .evaluate()
            .isNotEmpty,
      );
      expect(
        find.descendant(of: card, matching: find.text('0 attachments')),
        findsNothing,
      );
      expect(find.textContaining('private count failure'), findsNothing);
    },
  );
  for (final area in [
    'maintenance',
    'selector',
    'attachments',
    'storage',
    'document',
  ]) {
    testWidgets(
      '$area utility text uses restrained weight and existing hierarchy',
      (t) async {
        final c = await setup(t);
        final screen = switch (area) {
          'maintenance' => const MaintenanceScreen(),
          'selector' => Builder(
            builder: (context) =>
                Scaffold(body: VehicleSelectorSheet(parentContext: context)),
          ),
          'attachments' => const Scaffold(
            body: AttachmentPanel(
              parentType: AttachmentParentType.document,
              parentId: 'tax',
            ),
          ),
          'storage' => const DataStorageScreen(),
          _ => const DocumentFormScreen(),
        };
        await show(t, c, screen);
        await waitFor(
          t,
          () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
        );
        final heavy = t
            .widgetList<Text>(find.byType(Text))
            .where(
              (w) =>
                  w.style?.fontWeight == FontWeight.w800 ||
                  w.style?.fontWeight == FontWeight.w900,
            );
        expect(heavy, isEmpty);
        expect(t.takeException(), isNull);
      },
    );
  }
}

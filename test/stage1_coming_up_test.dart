import 'package:drivetracker/features/documents/domain/vehicle_document.dart';
import 'package:drivetracker/features/home/domain/coming_up.dart';
import 'package:drivetracker/features/home/presentation/home_screen.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_item.dart';
import 'package:drivetracker/features/maintenance/domain/maintenance_reminder.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

final _asOf = DateTime(2026, 11, 26, 12);
final _created = DateTime(2026);

VehicleDocument _doc(
  String id,
  String category, {
  DateTime? expiry,
  bool archived = false,
}) => VehicleDocument(
  id: id,
  vehicleId: 'v1',
  category: category,
  title: category == 'Other' ? 'Breakdown cover' : category,
  expiryDate: expiry,
  isArchived: archived,
  createdAt: _created,
  updatedAt: _created,
);

MaintenanceItem _item(String id, String name, {bool enabled = true}) =>
    MaintenanceItem(
      id: id,
      vehicleId: 'v1',
      name: name,
      mileageWarning: 1000,
      dateWarningDays: 30,
      reminderEnabled: enabled,
      isArchived: false,
      createdAt: _created,
      updatedAt: _created,
    );

MaintenanceReminder _mileage(
  String id,
  String name, {
  required int left,
  required MaintenanceReminderState state,
  int due = 48850,
  DateTime? dateDue,
  bool enabled = true,
}) => MaintenanceReminder(
  item: _item(id, name, enabled: enabled),
  state: state,
  primaryBasis: MaintenanceReminderBasis.mileage,
  completions: const [],
  nextMileageDue: due,
  nextDateDue: dateDue,
  milesRemaining: left,
  daysRemaining: dateDue == null ? null : dateDue.difference(_asOf).inDays,
);

MaintenanceReminder _dated(
  String id,
  String name, {
  required int days,
  required MaintenanceReminderState state,
}) => MaintenanceReminder(
  item: _item(id, name),
  state: state,
  primaryBasis: MaintenanceReminderBasis.date,
  completions: const [],
  nextDateDue: DateTime(2026, 11, 26).add(Duration(days: days)),
  daysRemaining: days,
);

void main() {
  group('ordering', () {
    test('overdue first, mixed date and mileage, at most three', () {
      final items = ComingUpItem.build(
        asOf: _asOf,
        reminders: [
          _mileage(
            'oil',
            'Oil & filter',
            left: 636,
            state: MaintenanceReminderState.dueSoon,
          ),
          _mileage(
            'tyres',
            'Tyres',
            left: -120,
            state: MaintenanceReminderState.overdue,
          ),
          _dated(
            'coolant',
            'Coolant',
            days: 200,
            state: MaintenanceReminderState.normal,
          ),
        ],
        datedDocuments: [
          _doc('mot', 'MOT', expiry: DateTime(2026, 12, 14)),
          _doc('ins', 'Insurance', expiry: DateTime(2026, 11, 20)),
        ],
        undatedDocuments: [_doc('tax', 'Vehicle tax')],
      );
      expect(items, hasLength(3));
      // Both overdue items lead (dated before mileage-only), then the
      // due-soon oil change ahead of the MOT that is merely upcoming.
      expect(items.map((i) => i.recordId), ['ins', 'tyres', 'oil']);
      expect(items[0].isOverdue, isTrue);
      expect(items[1].isOverdue, isTrue);
    });

    test('within a severity, soonest first; dated before mileage', () {
      final items = ComingUpItem.build(
        asOf: _asOf,
        limit: 10,
        reminders: [
          _mileage(
            'a',
            'A',
            left: 400,
            state: MaintenanceReminderState.upcoming,
          ),
          _mileage(
            'b',
            'B',
            left: 100,
            state: MaintenanceReminderState.upcoming,
          ),
          _dated('c', 'C', days: 25, state: MaintenanceReminderState.upcoming),
          _dated('d', 'D', days: 10, state: MaintenanceReminderState.upcoming),
        ],
        datedDocuments: const [],
        undatedDocuments: const [],
      );
      expect(items.map((i) => i.recordId), ['d', 'c', 'b', 'a']);
    });

    test('undated tax comes after attention items and before later ones', () {
      final items = ComingUpItem.build(
        asOf: _asOf,
        limit: 10,
        reminders: [
          _dated(
            'far',
            'Far',
            days: 300,
            state: MaintenanceReminderState.normal,
          ),
        ],
        datedDocuments: [_doc('mot', 'MOT', expiry: DateTime(2026, 12, 14))],
        undatedDocuments: [_doc('tax', 'Tax')],
      );
      expect(items.map((i) => i.recordId), ['mot', 'tax', 'far']);
    });

    test('skips archived, disabled, setup-needed and undated non-tax', () {
      final items = ComingUpItem.build(
        asOf: _asOf,
        limit: 10,
        reminders: [
          _mileage(
            'off',
            'Off',
            left: 10,
            state: MaintenanceReminderState.dueSoon,
            enabled: false,
          ),
          MaintenanceReminder(
            item: _item('setup', 'Setup'),
            state: MaintenanceReminderState.setupNeeded,
            primaryBasis: MaintenanceReminderBasis.none,
            completions: const [],
          ),
        ],
        datedDocuments: [
          _doc('old', 'MOT', expiry: DateTime(2026, 12, 1), archived: true),
        ],
        undatedDocuments: [_doc('ins', 'Insurance')],
      );
      expect(items, isEmpty);
    });
  });

  group('texts', () {
    test('undated tax: "No due date recorded", never overdue', () {
      final item = ComingUpItem.build(
        asOf: _asOf,
        reminders: const [],
        datedDocuments: const [],
        undatedDocuments: [_doc('tax', 'Vehicle tax')],
      ).single;
      expect(item.measure, ComingUpMeasure.undated);
      expect(item.isOverdue, isFalse);
      final texts = ComingUpTexts.of(item, DistanceUnit.miles);
      expect(texts.detail, 'No due date recorded');
      expect(texts.value, isNull);
      expect(texts.sentence(item.title), isNot(contains('overdue')));
      expect(texts.sentence(item.title), contains('no due date recorded'));
    });

    test('date rows read as one sentence', () {
      final item = ComingUpItem.build(
        asOf: _asOf,
        reminders: const [],
        datedDocuments: [_doc('mot', 'MOT', expiry: DateTime(2026, 12, 14))],
        undatedDocuments: const [],
      ).single;
      final texts = ComingUpTexts.of(item, DistanceUnit.miles);
      expect(item.title, 'MOT expires');
      expect(texts.detail, '14 Dec 2026');
      expect(texts.value, '18 days');
      expect(
        texts.sentence(item.title),
        'MOT expires 14 December 2026, 18 days left',
      );
    });

    test('expired documents and overdue tax are worded differently', () {
      final expired = ComingUpItem.build(
        asOf: _asOf,
        reminders: const [],
        datedDocuments: [
          _doc('ins', 'Insurance', expiry: DateTime(2026, 11, 23)),
        ],
        undatedDocuments: const [],
      ).single;
      expect(
        ComingUpTexts.of(expired, DistanceUnit.miles).value,
        'Expired 3 days ago',
      );
      final tax = ComingUpItem.build(
        asOf: _asOf,
        reminders: const [],
        datedDocuments: [_doc('tax', 'Tax', expiry: DateTime(2026, 11, 25))],
        undatedDocuments: const [],
      ).single;
      expect(ComingUpTexts.of(tax, DistanceUnit.miles).value, 'Overdue 1 day');
    });

    test('dual schedule shows mileage and date; value is miles left', () {
      final item = ComingUpItem.build(
        asOf: _asOf,
        reminders: [
          _mileage(
            'oil',
            'Oil & filter',
            left: 636,
            state: MaintenanceReminderState.dueSoon,
            dateDue: DateTime(2027, 2, 2),
          ),
        ],
        datedDocuments: const [],
        undatedDocuments: const [],
      ).single;
      final texts = ComingUpTexts.of(item, DistanceUnit.miles);
      expect(item.measure, ComingUpMeasure.mileage);
      expect(texts.detail, 'Due at 48,850 mi or 2 Feb 2027');
      expect(texts.value, '636 mi');
      expect(
        texts.sentence(item.title),
        'Oil & filter, due at 48,850 miles or 2 February 2027, 636 miles left',
      );
    });

    test('mileage overdue reads as distance over', () {
      final item = ComingUpItem.build(
        asOf: _asOf,
        reminders: [
          _mileage(
            't',
            'Tyres',
            left: -120,
            state: MaintenanceReminderState.overdue,
          ),
        ],
        datedDocuments: const [],
        undatedDocuments: const [],
      ).single;
      expect(ComingUpTexts.of(item, DistanceUnit.kilometers).value, '120 km over');
    });
  });
}

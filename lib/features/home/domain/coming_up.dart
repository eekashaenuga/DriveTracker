import '../../documents/domain/document_type.dart';
import '../../documents/domain/vehicle_document.dart';
import '../../maintenance/domain/maintenance_reminder.dart';

/// What Home's "Coming up" row is about.
enum ComingUpSource { document, maintenance }

/// The text tile (MOT / TAX / INS) or icon shown at the start of a row.
enum ComingUpBadge { mot, tax, insurance, document, maintenance }

/// How the right-hand value of a row is measured.
enum ComingUpMeasure { date, mileage, undated }

/// One row of Home's "Coming up" card. Built only from recorded values:
/// a missing date stays [ComingUpMeasure.undated] and is never "overdue".
class ComingUpItem {
  const ComingUpItem({
    required this.source,
    required this.badge,
    required this.measure,
    required this.recordId,
    required this.title,
    required this.state,
    this.document,
    this.reminder,
    this.dueDate,
    this.dueMileage,
    this.daysRemaining,
    this.distanceRemaining,
  });

  final ComingUpSource source;
  final ComingUpBadge badge;
  final ComingUpMeasure measure;

  /// The document id or maintenance item id the row opens.
  final String recordId;
  final String title;

  /// Urgency as the reminder engine (or the document rule) sees it.
  final MaintenanceReminderState state;
  final VehicleDocument? document;
  final MaintenanceReminder? reminder;
  final DateTime? dueDate;
  final int? dueMileage;
  final int? daysRemaining;
  final int? distanceRemaining;

  bool get isOverdue => switch (measure) {
    ComingUpMeasure.date => (daysRemaining ?? 0) < 0,
    ComingUpMeasure.mileage => (distanceRemaining ?? 0) < 0,
    ComingUpMeasure.undated => false,
  };

  bool get isTax => badge == ComingUpBadge.tax;

  /// Maximum rows on Home.
  static const homeLimit = 3;

  /// Builds and orders Home's rows.
  ///
  /// Order: items needing attention (upcoming or worse) by severity, dated
  /// before mileage-only within a severity, soonest first; then undated
  /// vehicle tax ("No due date recorded"); then everything else, soonest
  /// first. At most [limit] rows.
  static List<ComingUpItem> build({
    required Iterable<MaintenanceReminder> reminders,
    required Iterable<VehicleDocument> datedDocuments,
    required Iterable<VehicleDocument> undatedDocuments,
    required DateTime asOf,
    int limit = homeLimit,
  }) {
    final items = <ComingUpItem>[
      for (final document in datedDocuments)
        if (!document.isArchived && document.expiryDate != null)
          _fromDocument(document, asOf),
      for (final reminder in reminders)
        if (reminder.shouldShowAsReminder &&
            reminder.state != MaintenanceReminderState.setupNeeded &&
            (reminder.nextMileageDue != null || reminder.nextDateDue != null))
          _fromReminder(reminder),
      for (final document in undatedDocuments)
        if (!document.isArchived &&
            document.expiryDate == null &&
            document.type == DocumentType.tax)
          ComingUpItem(
            source: ComingUpSource.document,
            badge: ComingUpBadge.tax,
            measure: ComingUpMeasure.undated,
            recordId: document.id,
            title: 'Vehicle tax',
            state: MaintenanceReminderState.normal,
            document: document,
          ),
    ];
    items.sort(compare);
    return items.take(limit).toList();
  }

  static int _group(ComingUpItem item) {
    if (item.measure == ComingUpMeasure.undated) return 1;
    return item.state.severity >= MaintenanceReminderState.upcoming.severity
        ? 0
        : 2;
  }

  static int compare(ComingUpItem a, ComingUpItem b) {
    final group = _group(a).compareTo(_group(b));
    if (group != 0) return group;
    final severity = b.state.severity.compareTo(a.state.severity);
    if (severity != 0) return severity;
    final dated = (a.measure == ComingUpMeasure.date ? 0 : 1).compareTo(
      b.measure == ComingUpMeasure.date ? 0 : 1,
    );
    if (dated != 0) return dated;
    final value = switch (a.measure) {
      ComingUpMeasure.date => (a.daysRemaining ?? 0).compareTo(
        b.daysRemaining ?? 0,
      ),
      ComingUpMeasure.mileage => (a.distanceRemaining ?? 0).compareTo(
        b.distanceRemaining ?? 0,
      ),
      ComingUpMeasure.undated => 0,
    };
    if (value != 0) return value;
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  static ComingUpItem _fromDocument(VehicleDocument document, DateTime asOf) {
    final reminder = DocumentExpiryReminder.evaluate(
      document: document,
      asOf: asOf,
    );
    final type = document.type;
    final (badge, title) = switch (type) {
      DocumentType.mot => (ComingUpBadge.mot, 'MOT expires'),
      DocumentType.insurance => (ComingUpBadge.insurance, 'Insurance renews'),
      DocumentType.tax => (ComingUpBadge.tax, 'Vehicle tax due'),
      _ => (ComingUpBadge.document, '${document.title} expires'),
    };
    return ComingUpItem(
      source: ComingUpSource.document,
      badge: badge,
      measure: ComingUpMeasure.date,
      recordId: document.id,
      title: title,
      state: reminder.state,
      document: document,
      dueDate: document.expiryDate,
      daysRemaining: reminder.daysRemaining,
    );
  }

  static ComingUpItem _fromReminder(MaintenanceReminder reminder) {
    final item = reminder.item;
    final mot =
        DocumentType.classify(item.category ?? item.name) == DocumentType.mot;
    final byMileage =
        reminder.primaryBasis == MaintenanceReminderBasis.mileage &&
        reminder.milesRemaining != null;
    final byDate = reminder.daysRemaining != null;
    return ComingUpItem(
      source: ComingUpSource.maintenance,
      badge: mot ? ComingUpBadge.mot : ComingUpBadge.maintenance,
      measure: byMileage
          ? ComingUpMeasure.mileage
          : byDate
          ? ComingUpMeasure.date
          : ComingUpMeasure.mileage,
      recordId: item.id,
      title: item.name,
      state: reminder.state,
      reminder: reminder,
      dueDate: reminder.nextDateDue,
      dueMileage: reminder.nextMileageDue,
      daysRemaining: reminder.daysRemaining,
      distanceRemaining: reminder.milesRemaining,
    );
  }
}

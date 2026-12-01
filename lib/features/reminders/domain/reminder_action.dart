/// A user decision about one reminder target (schema V7 `reminder_actions`).
///
/// Nothing writes these until the Stage 4 Care UI; the notification scheduler
/// already respects them.
enum ReminderTargetType {
  document('document'),
  maintenanceItem('maintenance_item');

  const ReminderTargetType(this.storageValue);

  final String storageValue;

  static ReminderTargetType fromStorage(String value) =>
      values.firstWhere((type) => type.storageValue == value);
}

enum ReminderActionKind {
  snoozed('snoozed'),
  dismissed('dismissed');

  const ReminderActionKind(this.storageValue);

  final String storageValue;

  static ReminderActionKind fromStorage(String value) =>
      values.firstWhere((kind) => kind.storageValue == value);
}

/// Local calendar dates stored as days since 1970-01-01.
class EpochDay {
  const EpochDay._();

  static const _msPerDay = 86400000;

  static int fromLocalDate(DateTime value) {
    final local = value.isUtc ? value.toLocal() : value;
    return DateTime.utc(
          local.year,
          local.month,
          local.day,
        ).millisecondsSinceEpoch ~/
        _msPerDay;
  }

  /// Midnight local time at the start of [epochDay].
  static DateTime toLocalDate(int epochDay) {
    final utc = DateTime.fromMillisecondsSinceEpoch(
      epochDay * _msPerDay,
      isUtc: true,
    );
    return DateTime(utc.year, utc.month, utc.day);
  }
}

class ReminderAction {
  const ReminderAction({
    required this.id,
    required this.vehicleId,
    required this.targetType,
    required this.targetId,
    required this.action,
    required this.createdAt,
    this.snoozeUntilEpochDay,
  }) : assert(
         action != ReminderActionKind.snoozed || snoozeUntilEpochDay != null,
         'A snooze needs a snooze_until date.',
       );

  final String id;
  final String vehicleId;
  final ReminderTargetType targetType;
  final String targetId;
  final ReminderActionKind action;

  /// Local date (epoch day). Required when [action] is snoozed.
  final int? snoozeUntilEpochDay;

  /// UTC instant the action was taken.
  final DateTime createdAt;

  String get targetKey => targetKeyFor(targetType, targetId);

  static String targetKeyFor(ReminderTargetType type, String id) =>
      '${type.storageValue}:$id';

  /// Whether a notification for this target at [scheduledAt] must be skipped.
  ///
  /// - snoozed: skip notifications dated before `snooze_until`; the normal
  ///   schedule resumes from that date.
  /// - dismissed: skip until the target is edited or renewed after the
  ///   dismissal (see docs/stage0/OPEN_QUESTIONS.md Q6).
  bool suppresses({
    required DateTime scheduledAt,
    required DateTime targetUpdatedAt,
  }) {
    switch (action) {
      case ReminderActionKind.snoozed:
        return EpochDay.fromLocalDate(scheduledAt.toLocal()) <
            snoozeUntilEpochDay!;
      case ReminderActionKind.dismissed:
        return !targetUpdatedAt.toUtc().isAfter(createdAt.toUtc());
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'vehicle_id': vehicleId,
    'target_type': targetType.storageValue,
    'target_id': targetId,
    'action': action.storageValue,
    'snooze_until': snoozeUntilEpochDay,
    'created_at': createdAt.toUtc().millisecondsSinceEpoch,
  };

  factory ReminderAction.fromMap(Map<String, Object?> map) => ReminderAction(
    id: map['id'] as String,
    vehicleId: map['vehicle_id'] as String,
    targetType: ReminderTargetType.fromStorage(map['target_type'] as String),
    targetId: map['target_id'] as String,
    action: ReminderActionKind.fromStorage(map['action'] as String),
    snoozeUntilEpochDay: map['snooze_until'] as int?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      map['created_at'] as int,
      isUtc: true,
    ),
  );
}

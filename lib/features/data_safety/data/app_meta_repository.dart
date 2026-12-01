import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../core/database/app_database.dart';

enum BackupReminderInterval {
  weekly('weekly'),
  monthly('monthly'),
  quarterly('quarterly'),
  never('never');

  const BackupReminderInterval(this.storageValue);

  final String storageValue;

  static BackupReminderInterval fromStorage(String? value) {
    for (final interval in values) {
      if (interval.storageValue == value) return interval;
    }
    return BackupReminderInterval.monthly;
  }
}

/// Data-safety state for the backup nudge.
class BackupStatus {
  const BackupStatus({
    required this.lastBackupAt,
    required this.lastBackupRecordCount,
    required this.recordsChangedSinceBackup,
    required this.reminderInterval,
  });

  /// `null` = no backup made with this version yet (unknown, not "never").
  final DateTime? lastBackupAt;
  final int? lastBackupRecordCount;

  /// `null` whenever [lastBackupAt] is unknown. Counts rows added or edited
  /// since the backup; deletions are not visible (see OPEN_QUESTIONS Q3).
  final int? recordsChangedSinceBackup;
  final BackupReminderInterval reminderInterval;

  bool get hasBackup => lastBackupAt != null;

  String get changedLabel {
    final changed = recordsChangedSinceBackup;
    if (changed == null) return 'No backup made with this version yet';
    if (changed == 0) return 'No changes since your last backup';
    return changed == 1
        ? '1 record changed since your last backup'
        : '$changed records changed since your last backup';
  }
}

/// Key-value store for app metadata (schema V7 `app_meta`).
class AppMetaRepository {
  AppMetaRepository(this._database, {DateTime Function()? clock})
    : _clock = clock ?? (() => DateTime.now().toUtc());

  static const lastBackupAtKey = 'last_backup_at';
  static const lastBackupRecordCountKey = 'last_backup_record_count';
  static const backupReminderIntervalKey = 'backup_reminder_interval';
  static const onboardingCompletedAtKey = 'onboarding_completed_at';

  /// Tables whose rows count as user records for the "changed since backup"
  /// figure. Every one has an ISO-8601 UTC `updated_at`.
  static const trackedTables = [
    'vehicles',
    'refuels',
    'expenses',
    'income_records',
    'services',
    'service_items',
    'odometer_entries',
    'documents',
    'maintenance_items',
    'attachments',
  ];

  final AppDatabase _database;
  final DateTime Function() _clock;

  Future<String?> getString(
    String key, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    final rows = await db.query(
      'app_meta',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setString(
    String key,
    String? value, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    if (value == null) {
      await db.delete('app_meta', where: 'key = ?', whereArgs: [key]);
      return;
    }
    await db.insert('app_meta', {
      'key': key,
      'value': value,
      'updated_at': _clock().toUtc().millisecondsSinceEpoch,
    }, conflictAlgorithm: sqflite.ConflictAlgorithm.replace);
  }

  Future<int> totalRecordCount({sqflite.DatabaseExecutor? executor}) async {
    final db = executor ?? await _database.database;
    var total = 0;
    for (final table in trackedTables) {
      final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM $table');
      total += rows.first['c'] as int;
    }
    return total;
  }

  /// Call only after the user saved or shared the backup file.
  Future<void> recordSuccessfulBackup(
    DateTime at, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    final count = await totalRecordCount(executor: db);
    await setString(
      lastBackupAtKey,
      at.toUtc().toIso8601String(),
      executor: db,
    );
    await setString(lastBackupRecordCountKey, '$count', executor: db);
  }

  Future<void> setBackupReminderInterval(BackupReminderInterval interval) {
    return setString(backupReminderIntervalKey, interval.storageValue);
  }

  Future<BackupStatus> backupStatus({
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    final lastText = await getString(lastBackupAtKey, executor: db);
    final last = lastText == null ? null : DateTime.tryParse(lastText);
    final countText = await getString(lastBackupRecordCountKey, executor: db);
    int? changed;
    if (last != null) {
      changed = 0;
      final since = last.toUtc().toIso8601String();
      for (final table in trackedTables) {
        final rows = await db.rawQuery(
          'SELECT COUNT(*) AS c FROM $table WHERE updated_at > ?',
          [since],
        );
        changed = changed! + (rows.first['c'] as int);
      }
    }
    return BackupStatus(
      lastBackupAt: last,
      lastBackupRecordCount: countText == null ? null : int.tryParse(countText),
      recordsChangedSinceBackup: changed,
      reminderInterval: BackupReminderInterval.fromStorage(
        await getString(backupReminderIntervalKey, executor: db),
      ),
    );
  }

  Future<DateTime?> onboardingCompletedAt() async {
    final value = await getString(onboardingCompletedAtKey);
    return value == null ? null : DateTime.tryParse(value);
  }

  Future<void> markOnboardingCompleted(DateTime at) {
    return setString(onboardingCompletedAtKey, at.toUtc().toIso8601String());
  }
}

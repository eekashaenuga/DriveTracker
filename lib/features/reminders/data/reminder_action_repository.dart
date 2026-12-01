import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../core/database/app_database.dart';
import '../domain/reminder_action.dart';

class ReminderActionRepository {
  ReminderActionRepository(this._database);

  final AppDatabase _database;

  Future<void> insert(
    ReminderAction action, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    await db.insert('reminder_actions', action.toMap());
  }

  /// The most recent action per target for one vehicle, keyed by
  /// [ReminderAction.targetKey]. Ties on `created_at` resolve by id.
  Future<Map<String, ReminderAction>> latestForVehicle(
    String vehicleId, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    final rows = await db.query(
      'reminder_actions',
      where: 'vehicle_id = ?',
      whereArgs: [vehicleId],
      orderBy: 'created_at ASC, id ASC',
    );
    final latest = <String, ReminderAction>{};
    for (final row in rows) {
      final action = ReminderAction.fromMap(row);
      latest[action.targetKey] = action;
    }
    return latest;
  }

  Future<List<ReminderAction>> historyForTarget(
    ReminderTargetType type,
    String targetId, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = executor ?? await _database.database;
    final rows = await db.query(
      'reminder_actions',
      where: 'target_type = ? AND target_id = ?',
      whereArgs: [type.storageValue, targetId],
      orderBy: 'created_at DESC, id DESC',
    );
    return rows.map(ReminderAction.fromMap).toList();
  }
}

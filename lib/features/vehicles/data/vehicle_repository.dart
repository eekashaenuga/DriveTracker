import 'package:sqflite/sqflite.dart' as sqflite;

import '../../../core/database/app_database.dart';
import '../../../core/utilities/validation_exception.dart';
import '../domain/vehicle.dart';

class VehicleRepository {
  VehicleRepository(this._database);

  final AppDatabase _database;

  Future<void> insert(
    Vehicle vehicle, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    await db.insert('vehicles', vehicle.toMap());
  }

  Future<void> update(
    Vehicle vehicle, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    await _guardCurrencyChange(db, vehicle.id, vehicle.currencyCode);
    await db.update(
      'vehicles',
      vehicle.toMap(),
      where: 'id = ?',
      whereArgs: [vehicle.id],
    );
  }

  static const currencyLockedMessage =
      "Currency can't change after records exist";

  /// Sets the currency, enforcing the lock rule at the repository boundary.
  Future<void> setCurrency(
    String vehicleId,
    String currencyCode,
    DateTime updatedAt, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    await _guardCurrencyChange(db, vehicleId, currencyCode);
    await db.update(
      'vehicles',
      {
        'currency_code': currencyCode,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [vehicleId],
    );
  }

  /// True when the vehicle has any record that carries an amount of money.
  Future<bool> hasMoneyRecords(
    String vehicleId, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    final rows = await db.rawQuery(
      '''
      SELECT
        EXISTS (SELECT 1 FROM refuels WHERE vehicle_id = ?1)
        OR EXISTS (SELECT 1 FROM expenses WHERE vehicle_id = ?1)
        OR EXISTS (SELECT 1 FROM income_records WHERE vehicle_id = ?1)
        OR EXISTS (SELECT 1 FROM services WHERE vehicle_id = ?1 AND is_baseline = 0)
        AS has_money
      ''',
      [vehicleId],
    );
    return rows.first['has_money'] == 1;
  }

  Future<void> _guardCurrencyChange(
    sqflite.DatabaseExecutor db,
    String vehicleId,
    String currencyCode,
  ) async {
    final rows = await db.query(
      'vehicles',
      columns: ['currency_code'],
      where: 'id = ?',
      whereArgs: [vehicleId],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['currency_code'] == currencyCode) return;
    if (await hasMoneyRecords(vehicleId, executor: db)) {
      throw const ValidationException([currencyLockedMessage]);
    }
  }

  Future<void> archive(
    String vehicleId,
    DateTime updatedAt, {
    sqflite.DatabaseExecutor? executor,
  }) {
    return setArchived(vehicleId, true, updatedAt, executor: executor);
  }

  Future<void> restore(
    String vehicleId,
    DateTime updatedAt, {
    sqflite.DatabaseExecutor? executor,
  }) {
    return setArchived(vehicleId, false, updatedAt, executor: executor);
  }

  Future<void> setArchived(
    String vehicleId,
    bool isArchived,
    DateTime updatedAt, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    await db.update(
      'vehicles',
      {
        'is_archived': isArchived ? 1 : 0,
        'updated_at': updatedAt.toUtc().toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [vehicleId],
    );
  }

  Future<Vehicle?> getById(
    String id, {
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    final rows = await db.query(
      'vehicles',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return Vehicle.fromMap(rows.first);
  }

  Future<List<Vehicle>> listActive({sqflite.DatabaseExecutor? executor}) async {
    final db = await _executor(executor);
    final rows = await db.query(
      'vehicles',
      where: 'is_archived = ?',
      whereArgs: [0],
      orderBy: 'created_at DESC',
    );
    return rows.map(Vehicle.fromMap).toList();
  }

  Future<List<Vehicle>> listArchived({
    sqflite.DatabaseExecutor? executor,
  }) async {
    final db = await _executor(executor);
    final rows = await db.query(
      'vehicles',
      where: 'is_archived = ?',
      whereArgs: [1],
      orderBy: 'updated_at DESC',
    );
    return rows.map(Vehicle.fromMap).toList();
  }

  Future<bool> hasAnyVehicles({sqflite.DatabaseExecutor? executor}) async {
    final db = await _executor(executor);
    final rows = await db.query('vehicles', columns: ['id'], limit: 1);
    return rows.isNotEmpty;
  }

  Future<sqflite.DatabaseExecutor> _executor(
    sqflite.DatabaseExecutor? executor,
  ) async {
    return executor ?? await _database.database;
  }
}

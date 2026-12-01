import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart' as sqflite;

class DatabaseMigrations {
  const DatabaseMigrations._();

  static const schemaVersion = 7;

  /// Test-only hook called between V7 migration steps. Throwing from it
  /// simulates an interrupted upgrade; sqflite runs version changes in a
  /// transaction, so the database must stay at its previous version.
  @visibleForTesting
  static void Function(int step)? debugV7StepHook;

  /// Allowed `vehicles.volume_unit` values (V7).
  static const volumeUnits = ['L', 'gal_uk', 'gal_us'];

  /// Allowed `vehicles.economy_unit` values (V7).
  static const economyUnits = ['mpg_uk', 'mpg_us', 'l_per_100km', 'km_per_l'];

  /// Allowed `refuels.entry_mode` values (V7): which pair the user typed.
  static const refuelEntryModes = [
    'litres_price',
    'litres_total',
    'price_total',
  ];

  static const _v7Indexes = [
    'idx_refuels_vehicle_event_id',
    'idx_refuels_vehicle_full_event',
    'idx_expenses_vehicle_event_id',
    'idx_income_vehicle_event_id',
    'idx_services_vehicle_event_id',
    'idx_odometer_vehicle_event_id',
    'idx_reminder_actions_target',
    'idx_reminder_actions_vehicle',
  ];

  static const _allTables = [
    'vehicles',
    'odometer_entries',
    'app_settings',
    'record_categories',
    'refuels',
    'expenses',
    'income_records',
    'maintenance_items',
    'services',
    'service_items',
    'documents',
    'attachments',
    'income_activity_expenses',
    'reminder_actions',
    'app_meta',
  ];

  static const _requiredColumnsByTable = <String, List<String>>{
    'reminder_actions': [
      'id',
      'vehicle_id',
      'target_type',
      'target_id',
      'action',
      'snooze_until',
      'created_at',
    ],
    'app_meta': ['key', 'value', 'updated_at'],
    'income_activity_expenses': ['income_id', 'expense_id', 'created_at'],
    'vehicles': [
      'id',
      'name',
      'make',
      'model',
      'year',
      'registration',
      'fuel_type',
      'distance_unit',
      'photo_path',
      'trim',
      'engine',
      'transmission',
      'vin',
      'colour',
      'purchase_date',
      'purchase_mileage',
      'purchase_price',
      'seller',
      'notes',
      'is_archived',
      'created_at',
      'updated_at',
    ],
    'odometer_entries': [
      'id',
      'vehicle_id',
      'odometer',
      'event_datetime',
      'source_type',
      'source_record_id',
      'created_at',
      'updated_at',
    ],
    'app_settings': ['key', 'value', 'updated_at'],
    'record_categories': [
      'id',
      'type',
      'name',
      'icon_identifier',
      'sort_order',
      'system_category',
      'is_archived',
      'created_at',
      'updated_at',
    ],
    'refuels': [
      'id',
      'vehicle_id',
      'event_datetime',
      'odometer',
      'fuel_type',
      'total_cost_minor',
      'volume_millilitres',
      'unit_price_micros_per_litre',
      'is_full_tank',
      'missed_previous_refuel',
      'station',
      'notes',
      'created_at',
      'updated_at',
    ],
    'expenses': [
      'id',
      'vehicle_id',
      'category_id',
      'event_datetime',
      'odometer',
      'amount_minor',
      'merchant',
      'payment_method',
      'notes',
      'created_at',
      'updated_at',
    ],
    'income_records': [
      'id',
      'vehicle_id',
      'category_id',
      'event_datetime',
      'odometer',
      'amount_minor',
      'source',
      'notes',
      'created_at',
      'updated_at',
    ],
    'maintenance_items': [
      'id',
      'vehicle_id',
      'name',
      'category',
      'mileage_interval',
      'time_interval_days',
      'mileage_warning',
      'date_warning_days',
      'reminder_enabled',
      'is_archived',
      'created_at',
      'updated_at',
    ],
    'services': [
      'id',
      'vehicle_id',
      'event_datetime',
      'odometer',
      'total_cost_minor',
      'garage',
      'notes',
      'is_baseline',
      'created_at',
      'updated_at',
    ],
    'service_items': [
      'id',
      'service_id',
      'maintenance_item_id',
      'item_name',
      'allocated_cost_minor',
      'notes',
      'created_at',
      'updated_at',
    ],
    'documents': [
      'id',
      'vehicle_id',
      'category',
      'title',
      'issue_date',
      'expiry_date',
      'reference_number',
      'provider',
      'notes',
      'reminder_id',
      'is_archived',
      'archived_at',
      'created_at',
      'updated_at',
    ],
    'attachments': [
      'id',
      'parent_type',
      'parent_id',
      'file_name',
      'stored_path',
      'mime_type',
      'file_size',
      'created_at',
      'updated_at',
    ],
  };

  static const _allIndexes = [
    'idx_vehicles_archived',
    'idx_odometer_vehicle_reading',
    'idx_odometer_vehicle_event',
    'idx_odometer_source_record',
    'idx_categories_type_archived',
    'idx_refuels_vehicle_event',
    'idx_refuels_vehicle_odometer',
    'idx_expenses_vehicle_event',
    'idx_expenses_category',
    'idx_income_vehicle_event',
    'idx_income_category',
    'idx_maintenance_items_vehicle_active',
    'idx_maintenance_items_active_name',
    'idx_services_vehicle_event',
    'idx_services_vehicle_odometer',
    'idx_service_items_service',
    'idx_service_items_maintenance_item',
    'idx_documents_vehicle_active_expiry',
    'idx_documents_vehicle_category',
    'idx_attachments_parent',
    'idx_attachments_stored_path',
  ];

  static List<String> requiredTablesFor(int version) {
    _checkSupportedVersion(version);
    if (version >= 7) return _allTables;
    if (version == 6) return _allTables.take(13).toList();
    if (version >= 4) {
      return _allTables.take(12).toList();
    }
    if (version == 3) {
      return _allTables.take(10).toList();
    }
    if (version == 2) {
      return _allTables.take(7).toList();
    }
    return _allTables.take(3).toList();
  }

  static List<String> requiredIndexesFor(int version) {
    _checkSupportedVersion(version);
    if (version >= 4) {
      return [
        ..._allIndexes,
        if (version >= 6) 'idx_income_activity_expenses_income',
        if (version >= 7) ..._v7Indexes,
      ];
    }
    if (version == 3) {
      return _allIndexes.take(17).toList();
    }
    if (version == 2) {
      return _allIndexes.take(11).toList();
    }
    return _allIndexes.take(3).toList();
  }

  static Future<int> readSchemaVersion(sqflite.DatabaseExecutor db) async {
    final rows = await db.rawQuery('PRAGMA user_version');
    if (rows.isEmpty) {
      throw StateError('SQLite schema version could not be read.');
    }
    final value = rows.first.values.first;
    if (value is! int) {
      throw StateError('SQLite schema version is invalid.');
    }
    return value;
  }

  static Future<int> validateSchema(
    sqflite.DatabaseExecutor db, {
    int? expectedVersion,
  }) async {
    final version = await readSchemaVersion(db);
    if (expectedVersion != null && version != expectedVersion) {
      throw StateError(
        'SQLite schema version $version does not match expected version '
        '$expectedVersion.',
      );
    }
    _checkSupportedVersion(version);

    final tableRows = await db.query(
      'sqlite_master',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: ['table'],
    );
    final tableNames = tableRows.map((row) => row['name'] as String).toSet();
    for (final table in requiredTablesFor(version)) {
      if (!tableNames.contains(table)) {
        throw StateError('SQLite schema is missing table "$table".');
      }
      await _validateColumns(db, table, version);
    }

    final indexRows = await db.query(
      'sqlite_master',
      columns: ['name'],
      where: 'type = ?',
      whereArgs: ['index'],
    );
    final indexNames = indexRows.map((row) => row['name'] as String).toSet();
    for (final index in requiredIndexesFor(version)) {
      if (!indexNames.contains(index)) {
        throw StateError('SQLite schema is missing index "$index".');
      }
    }

    return version;
  }

  static Future<void> createSchema(
    sqflite.DatabaseExecutor db,
    int version,
  ) async {
    _checkSupportedVersion(version);

    await _createV1(db);
    if (version >= 2) {
      await _createV2(db);
    }
    if (version >= 3) {
      await _createV3(db);
    }
    if (version >= 4) {
      await _createV4(db);
    }
    if (version >= 5) {
      await _createV5(db);
    }
    if (version >= 6) await _createV6(db);
    if (version >= 7) await _createV7(db, createdAtMillis: _nowMillis());
  }

  static Future<void> migrate(
    sqflite.Database db,
    int oldVersion,
    int newVersion,
  ) async {
    for (var version = oldVersion + 1; version <= newVersion; version += 1) {
      switch (version) {
        case 2:
          await _createV2(db);
          break;
        case 3:
          await _createV3(db);
          break;
        case 4:
          await _createV4(db);
          break;
        case 5:
          await _createV5(db);
          break;
        case 6:
          await _createV6(db);
          break;
        case 7:
          await _createV7(db, createdAtMillis: _nowMillis());
          break;
        default:
          throw StateError(
            'No migration registered for schema version $version.',
          );
      }
    }
  }

  static Future<void> _createV1(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE vehicles (
        id TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        make TEXT NOT NULL,
        model TEXT NOT NULL,
        year INTEGER,
        registration TEXT,
        fuel_type TEXT NOT NULL,
        distance_unit TEXT NOT NULL,
        photo_path TEXT,
        trim TEXT,
        engine TEXT,
        transmission TEXT,
        vin TEXT,
        colour TEXT,
        purchase_date TEXT,
        purchase_mileage INTEGER CHECK (purchase_mileage IS NULL OR purchase_mileage >= 0),
        purchase_price REAL CHECK (purchase_price IS NULL OR purchase_price >= 0),
        seller TEXT,
        notes TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE odometer_entries (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        odometer INTEGER NOT NULL CHECK (odometer >= 0),
        event_datetime TEXT NOT NULL,
        source_type TEXT NOT NULL,
        source_record_id TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE app_settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_vehicles_archived ON vehicles (is_archived)',
    );
    await db.execute('''
      CREATE INDEX idx_odometer_vehicle_reading
      ON odometer_entries (vehicle_id, odometer DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_odometer_vehicle_event
      ON odometer_entries (vehicle_id, event_datetime DESC)
    ''');
  }

  static Future<void> _createV2(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE record_categories (
        id TEXT PRIMARY KEY,
        type TEXT NOT NULL CHECK (type IN ('EXPENSE', 'INCOME', 'MAINTENANCE')),
        name TEXT NOT NULL,
        icon_identifier TEXT,
        sort_order INTEGER NOT NULL DEFAULT 0,
        system_category INTEGER NOT NULL DEFAULT 0 CHECK (system_category IN (0, 1)),
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        UNIQUE (type, name)
      )
    ''');

    await db.execute('''
      CREATE TABLE refuels (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        event_datetime TEXT NOT NULL,
        odometer INTEGER NOT NULL CHECK (odometer >= 0),
        fuel_type TEXT NOT NULL,
        total_cost_minor INTEGER NOT NULL CHECK (total_cost_minor > 0),
        volume_millilitres INTEGER NOT NULL CHECK (volume_millilitres > 0),
        unit_price_micros_per_litre INTEGER NOT NULL CHECK (unit_price_micros_per_litre > 0),
        is_full_tank INTEGER NOT NULL CHECK (is_full_tank IN (0, 1)),
        missed_previous_refuel INTEGER NOT NULL CHECK (missed_previous_refuel IN (0, 1)),
        station TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE expenses (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        event_datetime TEXT NOT NULL,
        odometer INTEGER CHECK (odometer IS NULL OR odometer >= 0),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        merchant TEXT,
        payment_method TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT,
        FOREIGN KEY (category_id) REFERENCES record_categories (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE income_records (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        category_id TEXT NOT NULL,
        event_datetime TEXT NOT NULL,
        odometer INTEGER CHECK (odometer IS NULL OR odometer >= 0),
        amount_minor INTEGER NOT NULL CHECK (amount_minor > 0),
        source TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT,
        FOREIGN KEY (category_id) REFERENCES record_categories (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE UNIQUE INDEX idx_odometer_source_record
      ON odometer_entries (source_type, source_record_id)
      WHERE source_record_id IS NOT NULL
    ''');
    await db.execute('''
      CREATE INDEX idx_categories_type_archived
      ON record_categories (type, is_archived, sort_order)
    ''');
    await db.execute('''
      CREATE INDEX idx_refuels_vehicle_event
      ON refuels (vehicle_id, event_datetime DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_refuels_vehicle_odometer
      ON refuels (vehicle_id, odometer)
    ''');
    await db.execute('''
      CREATE INDEX idx_expenses_vehicle_event
      ON expenses (vehicle_id, event_datetime DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_expenses_category
      ON expenses (category_id)
    ''');
    await db.execute('''
      CREATE INDEX idx_income_vehicle_event
      ON income_records (vehicle_id, event_datetime DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_income_category
      ON income_records (category_id)
    ''');

    await _seedDefaultCategories(db);
  }

  static Future<void> _seedDefaultCategories(
    sqflite.DatabaseExecutor db,
  ) async {
    const timestamp = '2026-01-01T00:00:00.000Z';
    const categories = [
      ('cat_expense_insurance', 'EXPENSE', 'Insurance', 'shield', 10),
      ('cat_expense_tax', 'EXPENSE', 'Tax', 'receipt_long', 20),
      ('cat_expense_mot', 'EXPENSE', 'MOT', 'verified', 30),
      ('cat_expense_parking', 'EXPENSE', 'Parking', 'local_parking', 40),
      ('cat_expense_toll', 'EXPENSE', 'Toll', 'toll', 50),
      ('cat_expense_repair', 'EXPENSE', 'Repair', 'build', 60),
      ('cat_expense_parts', 'EXPENSE', 'Parts', 'car_repair', 70),
      ('cat_expense_cleaning', 'EXPENSE', 'Cleaning', 'local_car_wash', 80),
      ('cat_expense_fine', 'EXPENSE', 'Fine', 'gavel', 90),
      ('cat_expense_subscription', 'EXPENSE', 'Subscription', 'payments', 100),
      ('cat_expense_other', 'EXPENSE', 'Other', 'more_horiz', 110),
      ('cat_income_rideshare', 'INCOME', 'Rideshare', 'hail', 10),
      ('cat_income_delivery', 'INCOME', 'Delivery', 'delivery_dining', 20),
      (
        'cat_income_mileage_reimbursement',
        'INCOME',
        'Mileage reimbursement',
        'route',
        30,
      ),
      ('cat_income_rental', 'INCOME', 'Rental', 'key', 40),
      ('cat_income_vehicle_sale', 'INCOME', 'Vehicle sale', 'sell', 50),
      ('cat_income_other', 'INCOME', 'Other', 'more_horiz', 60),
    ];

    for (final category in categories) {
      await db.insert('record_categories', {
        'id': category.$1,
        'type': category.$2,
        'name': category.$3,
        'icon_identifier': category.$4,
        'sort_order': category.$5,
        'system_category': 1,
        'is_archived': 0,
        'created_at': timestamp,
        'updated_at': timestamp,
      }, conflictAlgorithm: sqflite.ConflictAlgorithm.ignore);
    }
  }

  static Future<void> _createV3(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE maintenance_items (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        name TEXT NOT NULL,
        category TEXT,
        mileage_interval INTEGER CHECK (mileage_interval IS NULL OR mileage_interval > 0),
        time_interval_days INTEGER CHECK (time_interval_days IS NULL OR time_interval_days > 0),
        mileage_warning INTEGER NOT NULL DEFAULT 1000 CHECK (mileage_warning >= 0),
        date_warning_days INTEGER NOT NULL DEFAULT 30 CHECK (date_warning_days >= 0),
        reminder_enabled INTEGER NOT NULL DEFAULT 1 CHECK (reminder_enabled IN (0, 1)),
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE services (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        event_datetime TEXT NOT NULL,
        odometer INTEGER CHECK (odometer IS NULL OR odometer >= 0),
        total_cost_minor INTEGER NOT NULL DEFAULT 0 CHECK (total_cost_minor >= 0),
        garage TEXT,
        notes TEXT,
        is_baseline INTEGER NOT NULL DEFAULT 0 CHECK (is_baseline IN (0, 1)),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE service_items (
        id TEXT PRIMARY KEY,
        service_id TEXT NOT NULL,
        maintenance_item_id TEXT,
        item_name TEXT NOT NULL,
        allocated_cost_minor INTEGER CHECK (allocated_cost_minor IS NULL OR allocated_cost_minor >= 0),
        notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (service_id) REFERENCES services (id)
          ON UPDATE CASCADE
          ON DELETE CASCADE,
        FOREIGN KEY (maintenance_item_id) REFERENCES maintenance_items (id)
          ON UPDATE CASCADE
          ON DELETE SET NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_maintenance_items_vehicle_active
      ON maintenance_items (vehicle_id, is_archived, name COLLATE NOCASE)
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX idx_maintenance_items_active_name
      ON maintenance_items (vehicle_id, name COLLATE NOCASE)
      WHERE is_archived = 0
    ''');
    await db.execute('''
      CREATE INDEX idx_services_vehicle_event
      ON services (vehicle_id, event_datetime DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_services_vehicle_odometer
      ON services (vehicle_id, odometer)
    ''');
    await db.execute('''
      CREATE INDEX idx_service_items_service
      ON service_items (service_id)
    ''');
    await db.execute('''
      CREATE INDEX idx_service_items_maintenance_item
      ON service_items (maintenance_item_id)
    ''');
  }

  static Future<void> _createV4(sqflite.DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE documents (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL,
        category TEXT NOT NULL,
        title TEXT NOT NULL,
        issue_date TEXT,
        expiry_date TEXT,
        reference_number TEXT,
        provider TEXT,
        notes TEXT,
        reminder_id TEXT,
        is_archived INTEGER NOT NULL DEFAULT 0 CHECK (is_archived IN (0, 1)),
        archived_at TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL,
        FOREIGN KEY (vehicle_id) REFERENCES vehicles (id)
          ON UPDATE CASCADE
          ON DELETE RESTRICT
      )
    ''');

    await db.execute('''
      CREATE TABLE attachments (
        id TEXT PRIMARY KEY,
        parent_type TEXT NOT NULL CHECK (parent_type IN ('DOCUMENT', 'REFUEL', 'SERVICE', 'EXPENSE', 'INCOME', 'VEHICLE')),
        parent_id TEXT NOT NULL,
        file_name TEXT NOT NULL,
        stored_path TEXT NOT NULL,
        mime_type TEXT,
        file_size INTEGER CHECK (file_size IS NULL OR file_size >= 0),
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_documents_vehicle_active_expiry
      ON documents (vehicle_id, is_archived, expiry_date)
    ''');
    await db.execute('''
      CREATE INDEX idx_documents_vehicle_category
      ON documents (vehicle_id, category COLLATE NOCASE)
    ''');
    await db.execute('''
      CREATE INDEX idx_attachments_parent
      ON attachments (parent_type, parent_id)
    ''');
    await db.execute('''
      CREATE UNIQUE INDEX idx_attachments_stored_path
      ON attachments (stored_path)
    ''');
  }

  static Future<void> _createV5(sqflite.DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE maintenance_items ADD COLUMN record_kind TEXT NOT NULL DEFAULT 'scheduled' CHECK (record_kind IN ('scheduled', 'expiry'))",
    );
    await db.execute(
      'ALTER TABLE maintenance_items ADD COLUMN expiry_date TEXT',
    );
    await db.execute('ALTER TABLE maintenance_items ADD COLUMN notes TEXT');
    await db.execute(
      'ALTER TABLE maintenance_items ADD COLUMN reminder_schedule TEXT',
    );
    await db.execute('ALTER TABLE documents ADD COLUMN reminder_schedule TEXT');
    // Keep the existing index contract, but scope names to the two distinct
    // record types. No records or linked service history are modified.
    await db.execute('DROP INDEX idx_maintenance_items_active_name');
    await db.execute(
      "CREATE UNIQUE INDEX idx_maintenance_items_active_name ON maintenance_items (vehicle_id, record_kind, name COLLATE NOCASE) WHERE is_archived = 0",
    );
  }

  static Future<void> _createV6(sqflite.DatabaseExecutor db) async {
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN activity_type TEXT NOT NULL DEFAULT 'simple' CHECK (activity_type IN ('simple','rideshare','delivery','work','reimbursement'))",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN base_amount_minor INTEGER CHECK (base_amount_minor IS NULL OR base_amount_minor >= 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN tips_minor INTEGER CHECK (tips_minor IS NULL OR tips_minor >= 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN travel_compensation_minor INTEGER CHECK (travel_compensation_minor IS NULL OR travel_compensation_minor >= 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN other_income_minor INTEGER CHECK (other_income_minor IS NULL OR other_income_minor >= 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN activity_distance_mm INTEGER CHECK (activity_distance_mm IS NULL OR activity_distance_mm > 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN duration_minutes INTEGER CHECK (duration_minutes IS NULL OR duration_minutes > 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN delivery_count INTEGER CHECK (delivery_count IS NULL OR delivery_count > 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN reimbursement_rate_micros INTEGER CHECK (reimbursement_rate_micros IS NULL OR reimbursement_rate_micros > 0)",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN reimbursement_rate_unit TEXT CHECK (reimbursement_rate_unit IS NULL OR reimbursement_rate_unit IN ('MILES','KILOMETERS'))",
    );
    await db.execute(
      "ALTER TABLE income_records ADD COLUMN direct_costs_complete INTEGER NOT NULL DEFAULT 0 CHECK (direct_costs_complete IN (0,1))",
    );
    await db.execute('''
      CREATE TABLE income_activity_expenses (
        income_id TEXT NOT NULL REFERENCES income_records(id) ON DELETE CASCADE,
        expense_id TEXT NOT NULL PRIMARY KEY REFERENCES expenses(id) ON DELETE RESTRICT,
        created_at TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX idx_income_activity_expenses_income ON income_activity_expenses(income_id)',
    );
    await db.execute(
      "CREATE TRIGGER income_activity_vehicle_insert BEFORE INSERT ON income_activity_expenses WHEN (SELECT vehicle_id FROM income_records WHERE id=NEW.income_id) != (SELECT vehicle_id FROM expenses WHERE id=NEW.expense_id) BEGIN SELECT RAISE(ABORT, 'Activity expenses must belong to the same vehicle'); END",
    );
    await db.execute(
      "CREATE TRIGGER income_activity_vehicle_update BEFORE UPDATE ON income_activity_expenses WHEN (SELECT vehicle_id FROM income_records WHERE id=NEW.income_id) != (SELECT vehicle_id FROM expenses WHERE id=NEW.expense_id) BEGIN SELECT RAISE(ABORT, 'Activity expenses must belong to the same vehicle'); END",
    );
    for (final table in ['income_records', 'expenses']) {
      final idColumn = table == 'income_records' ? 'income_id' : 'expense_id';
      final otherTable = table == 'income_records'
          ? 'expenses'
          : 'income_records';
      final otherId = table == 'income_records' ? 'expense_id' : 'income_id';
      await db.execute(
        "CREATE TRIGGER ${table}_activity_vehicle BEFORE UPDATE OF vehicle_id ON $table WHEN EXISTS (SELECT 1 FROM income_activity_expenses l JOIN $otherTable o ON o.id=l.$otherId WHERE l.$idColumn=OLD.id AND o.vehicle_id != NEW.vehicle_id) BEGIN SELECT RAISE(ABORT, 'Unlink activity expenses before changing vehicle'); END",
      );
    }
    for (final operation in ['INSERT', 'UPDATE']) {
      await db.execute(
        "CREATE TRIGGER income_breakdown_${operation.toLowerCase()} BEFORE $operation ON income_records WHEN NOT ((NEW.base_amount_minor IS NULL AND NEW.tips_minor IS NULL AND NEW.travel_compensation_minor IS NULL AND NEW.other_income_minor IS NULL) OR (NEW.base_amount_minor IS NOT NULL AND NEW.tips_minor IS NOT NULL AND NEW.travel_compensation_minor IS NOT NULL AND NEW.other_income_minor IS NOT NULL AND NEW.base_amount_minor+NEW.tips_minor+NEW.travel_compensation_minor+NEW.other_income_minor=NEW.amount_minor)) BEGIN SELECT RAISE(ABORT, 'Income breakdown must equal gross received'); END",
      );
    }
  }

  static int _nowMillis() => DateTime.now().toUtc().millisecondsSinceEpoch;

  /// V1.3 schema. Additive only: new nullable/defaulted columns, two new
  /// tables and new indexes. No existing column, value or index is altered,
  /// except filling the two brand-new unit columns (see OPEN_QUESTIONS Q2).
  static Future<void> _createV7(
    sqflite.DatabaseExecutor db, {
    required int createdAtMillis,
  }) async {
    void step(int value) => debugV7StepHook?.call(value);

    // 2.1 Per-vehicle currency and units. V1.2 only supported GBP, litres and
    // UK MPG, so these are facts for existing vehicles, not guesses.
    await db.execute(
      "ALTER TABLE vehicles ADD COLUMN currency_code TEXT NOT NULL DEFAULT 'GBP' CHECK (length(currency_code) = 3 AND currency_code = upper(currency_code))",
    );
    await db.execute(
      "ALTER TABLE vehicles ADD COLUMN volume_unit TEXT CHECK (volume_unit IS NULL OR volume_unit IN ('L','gal_uk','gal_us'))",
    );
    await db.execute(
      "ALTER TABLE vehicles ADD COLUMN economy_unit TEXT CHECK (economy_unit IS NULL OR economy_unit IN ('mpg_uk','mpg_us','l_per_100km','km_per_l'))",
    );
    step(1);
    await db.execute(
      "UPDATE vehicles SET volume_unit = 'L', economy_unit = 'mpg_uk' WHERE volume_unit IS NULL AND economy_unit IS NULL",
    );
    step(2);

    // 2.6 Refuel "enter any two": which pair was typed. Legacy rows: NULL.
    await db.execute(
      "ALTER TABLE refuels ADD COLUMN entry_mode TEXT CHECK (entry_mode IS NULL OR entry_mode IN ('litres_price','litres_total','price_total'))",
    );
    step(3);

    // 2.3 Reminder actions (written from Stage 4).
    await db.execute('''
      CREATE TABLE reminder_actions (
        id TEXT PRIMARY KEY,
        vehicle_id TEXT NOT NULL REFERENCES vehicles (id) ON UPDATE CASCADE ON DELETE CASCADE,
        target_type TEXT NOT NULL CHECK (target_type IN ('document', 'maintenance_item')),
        target_id TEXT NOT NULL,
        action TEXT NOT NULL CHECK (action IN ('snoozed', 'dismissed')),
        snooze_until INTEGER CHECK (snooze_until IS NULL OR snooze_until >= 0),
        created_at INTEGER NOT NULL,
        CHECK (action != 'snoozed' OR snooze_until IS NOT NULL)
      )
    ''');
    await db.execute('''
      CREATE INDEX idx_reminder_actions_target
      ON reminder_actions (target_type, target_id, created_at DESC)
    ''');
    await db.execute('''
      CREATE INDEX idx_reminder_actions_vehicle
      ON reminder_actions (vehicle_id)
    ''');
    step(4);

    // 2.4 App metadata / data-safety state.
    await db.execute('''
      CREATE TABLE app_meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.rawInsert(
      'INSERT INTO app_meta (key, value, updated_at) '
      "SELECT 'onboarding_completed_at', ?, ? "
      'WHERE EXISTS (SELECT 1 FROM vehicles)',
      [
        DateTime.fromMillisecondsSinceEpoch(
          createdAtMillis,
          isUtc: true,
        ).toIso8601String(),
        createdAtMillis,
      ],
    );
    step(5);

    // 2.5 Indexes matching History keyset order and fuel-chain lookups.
    for (final (name, table) in const [
      ('idx_refuels_vehicle_event_id', 'refuels'),
      ('idx_expenses_vehicle_event_id', 'expenses'),
      ('idx_income_vehicle_event_id', 'income_records'),
      ('idx_services_vehicle_event_id', 'services'),
      ('idx_odometer_vehicle_event_id', 'odometer_entries'),
    ]) {
      await db.execute(
        'CREATE INDEX $name ON $table (vehicle_id, event_datetime DESC, id DESC)',
      );
    }
    await db.execute('''
      CREATE INDEX idx_refuels_vehicle_full_event
      ON refuels (vehicle_id, is_full_tank, event_datetime DESC)
    ''');
    step(6);
  }

  static Future<void> _validateColumns(
    sqflite.DatabaseExecutor db,
    String table,
    int version,
  ) async {
    final baseColumns = _requiredColumnsByTable[table];
    final expectedColumns = baseColumns == null
        ? null
        : [
            ...baseColumns,
            if (version >= 5 && table == 'maintenance_items') ...[
              'record_kind',
              'expiry_date',
              'notes',
              'reminder_schedule',
            ],
            if (version >= 5 && table == 'documents') 'reminder_schedule',
            if (version >= 6 && table == 'income_records') ...[
              'activity_type',
              'base_amount_minor',
              'tips_minor',
              'travel_compensation_minor',
              'other_income_minor',
              'activity_distance_mm',
              'duration_minutes',
              'delivery_count',
              'reimbursement_rate_micros',
              'reimbursement_rate_unit',
              'direct_costs_complete',
            ],
            if (version >= 7 && table == 'vehicles') ...[
              'currency_code',
              'volume_unit',
              'economy_unit',
            ],
            if (version >= 7 && table == 'refuels') 'entry_mode',
          ];
    if (expectedColumns == null) {
      throw StateError('No schema column contract registered for "$table".');
    }
    final info = await db.rawQuery('PRAGMA table_info($table)');
    final actualColumns = info.map((row) => row['name'] as String).toSet();
    for (final column in expectedColumns) {
      if (!actualColumns.contains(column)) {
        throw StateError(
          'SQLite schema table "$table" is missing column "$column".',
        );
      }
    }
  }

  static void _checkSupportedVersion(int version) {
    if (version < 1 || version > schemaVersion) {
      throw StateError('Unsupported schema version $version.');
    }
  }
}

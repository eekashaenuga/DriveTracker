import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'released_schema.dart';

/// Synthetic data on the schema frozen from the actual v1.1.0 tag.
/// No current production migration, manifest writer or domain service builds it.
const fixtureStamp = '2026-01-01T12:00:00.000Z';
const fixtureSchedule =
    '{"offsets":[{"amount":7,"unit":"days"},{"amount":0,"unit":"days"}],"dailyFromDays":null}';
const fixtureBytes = <int>[37, 80, 68, 70, 45, 49, 10, 86, 49, 49];
const fixtureAttachmentPath = 'attachments/document/document-mot/receipt.pdf';
const fixtureTables = [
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
];

Future<Map<String, List<Map<String, Object?>>>> createReleasedFixture(
  String path,
) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 5,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: ReleasedV11Schema.createSchema,
    ),
  );
  try {
    // Give seeded categories the same fixed timestamp as the synthetic records.
    await db.update('record_categories', {
      'created_at': fixtureStamp,
      'updated_at': fixtureStamp,
    });
    Future<void> insert(String table, Map<String, Object?> row) => db
        .insert(table, {
          'created_at': fixtureStamp,
          'updated_at': fixtureStamp,
          ...row,
        })
        .then((_) {});
    for (final archived in [false, true]) {
      await insert('vehicles', {
        'id': archived ? 'vehicle-archived' : 'vehicle',
        'name': archived ? 'Synthetic archived car' : 'Synthetic commuter',
        'make': 'Ford',
        'model': 'Fiesta',
        'fuel_type': 'PETROL',
        'distance_unit': 'MILES',
        'is_archived': archived ? 1 : 0,
        'purchase_date': '2025-01-01',
        'purchase_price': 3000.55,
      });
    }
    for (final entry in {
      'theme_mode': 'dark',
      'selected_vehicle_id': 'vehicle',
      'local_reminder_notifications_enabled': 'true',
    }.entries) {
      await db.insert('app_settings', {
        'key': entry.key,
        'value': entry.value,
        'updated_at': fixtureStamp,
      });
    }
    await insert('record_categories', {
      'id': 'custom-expense',
      'type': 'EXPENSE',
      'name': 'Archived custom parking',
      'sort_order': 77,
      'is_archived': 1,
    });
    await insert('expenses', {
      'id': 'expense',
      'vehicle_id': 'vehicle',
      'category_id': 'custom-expense',
      'event_datetime': fixtureStamp,
      'amount_minor': 725,
      'notes': 'Original cost',
    });
    for (final archived in [false, true]) {
      await insert('income_records', {
        'id': archived ? 'income-archived-vehicle' : 'income-legacy',
        'vehicle_id': archived ? 'vehicle-archived' : 'vehicle',
        'category_id': 'cat_income_delivery',
        'event_datetime': fixtureStamp,
        'amount_minor': 12345,
        'source': 'Synthetic payer',
        'odometer': 1000,
        'notes': 'Legacy amount without activity assumptions',
      });
    }
    await insert('maintenance_items', {
      'id': 'maintenance-oil',
      'vehicle_id': 'vehicle',
      'name': 'Oil',
      'mileage_interval': 8000,
      'time_interval_days': 365,
      'reminder_schedule': fixtureSchedule,
    });
    await insert('maintenance_items', {
      'id': 'maintenance-mot',
      'vehicle_id': 'vehicle',
      'name': 'MOT',
      'category': 'MOT',
      'record_kind': 'expiry',
      'expiry_date': '2027-01-21',
      'reminder_schedule': fixtureSchedule,
    });
    await insert('services', {
      'id': 'service',
      'vehicle_id': 'vehicle',
      'event_datetime': fixtureStamp,
      'odometer': 1000,
      'total_cost_minor': 4500,
      'garage': 'Synthetic garage',
    });
    await insert('service_items', {
      'id': 'service-item',
      'service_id': 'service',
      'maintenance_item_id': 'maintenance-oil',
      'item_name': 'Oil',
      'allocated_cost_minor': 4500,
    });
    for (var i = 0; i < 2; i++) {
      await insert('refuels', {
        'id': 'refuel-$i',
        'vehicle_id': 'vehicle',
        'event_datetime': '2026-01-0${i + 2}T12:00:00.000Z',
        'odometer': 1100 + i * 200,
        'fuel_type': 'PETROL',
        'total_cost_minor': 6000,
        'volume_millilitres': 40000,
        'unit_price_micros_per_litre': 1500000,
        'is_full_tank': 1,
        'missed_previous_refuel': 0,
        'station': 'Synthetic station',
      });
      await insert('odometer_entries', {
        'id': 'odometer-$i',
        'vehicle_id': 'vehicle',
        'event_datetime': '2026-01-0${i + 2}T12:00:00.000Z',
        'odometer': 1100 + i * 200,
        'source_type': 'REFUEL',
        'source_record_id': 'refuel-$i',
      });
    }
    await insert('odometer_entries', {
      'id': 'odometer-service',
      'vehicle_id': 'vehicle',
      'event_datetime': fixtureStamp,
      'odometer': 1000,
      'source_type': 'SERVICE',
      'source_record_id': 'service',
    });
    for (final archived in [false, true]) {
      await insert('documents', {
        'id': archived ? 'document-archived' : 'document-mot',
        'vehicle_id': 'vehicle',
        'category': archived ? 'Insurance' : 'MOT',
        'title': archived ? 'Previous insurance' : 'Synthetic MOT',
        'expiry_date': '2027-01-21',
        'reminder_schedule': fixtureSchedule,
        'is_archived': archived ? 1 : 0,
        'archived_at': archived ? fixtureStamp : null,
      });
    }
    await insert('attachments', {
      'id': 'attachment',
      'parent_type': 'DOCUMENT',
      'parent_id': 'document-mot',
      'file_name': 'receipt.pdf',
      'stored_path': fixtureAttachmentPath,
      'mime_type': 'application/pdf',
      'file_size': fixtureBytes.length,
    });
    return {for (final table in fixtureTables) table: await db.query(table)};
  } finally {
    await db.close();
  }
}

/// Literal manifest keys/values from v1.1.0's backup_manifest.dart and
/// data_safety_service.dart; deliberately independent of current serializers.
Future<File> createReleasedBackup(
  String databasePath,
  Directory directory,
  Map<String, List<Map<String, Object?>>> rows,
) async {
  final bytes = await File(databasePath).readAsBytes();
  final manifest = {
    'app': 'DriveTracker',
    'backupFormatVersion': 1,
    'schemaVersion': 5,
    'createdAtUtc': fixtureStamp,
    'database': {'path': 'database.sqlite', 'bytes': bytes.length},
    'tableCounts': {for (final e in rows.entries) e.key: e.value.length},
    'attachments': [
      {
        'id': 'attachment',
        'storedPath': fixtureAttachmentPath,
        'archivePath': fixtureAttachmentPath,
        'fileName': 'receipt.pdf',
        'fileSize': fixtureBytes.length,
        'parentType': 'DOCUMENT',
        'parentId': 'document-mot',
        'mimeType': 'application/pdf',
      },
    ],
  };
  final archive = Archive()
    ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest)))
    ..add(ArchiveFile('database.sqlite', bytes.length, bytes))
    ..add(
      ArchiveFile(fixtureAttachmentPath, fixtureBytes.length, fixtureBytes),
    );
  return File('${directory.path}/released-v1_1.dtbackup')
      .writeAsBytes(ZipEncoder().encodeBytes(archive));
}

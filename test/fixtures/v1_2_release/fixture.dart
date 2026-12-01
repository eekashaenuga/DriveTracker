import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'released_schema.dart';

/// Synthetic data on the schema frozen from the actual v1.2.0 tag (V6),
/// built the same way as the V1.1 fixture. No current production migration,
/// manifest writer or domain service builds it.
const v12Stamp = '2026-03-01T12:00:00.000Z';
const v12Schedule =
    '{"offsets":[{"amount":30,"unit":"days"},{"amount":0,"unit":"days"}],"dailyFromDays":null}';
const v12AttachmentBytes = <int>[37, 80, 68, 70, 45, 49, 10, 86, 49, 50];
const v12AttachmentPath = 'attachments/document/v12-doc-mot/certificate.pdf';
const v12Tables = [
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
];

Future<Map<String, List<Map<String, Object?>>>> createReleasedV12Fixture(
  String path,
) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 6,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: ReleasedV12Schema.createSchema,
    ),
  );
  try {
    await db.update('record_categories', {
      'created_at': v12Stamp,
      'updated_at': v12Stamp,
    });
    Future<void> insert(String table, Map<String, Object?> row) => db
        .insert(table, {'created_at': v12Stamp, 'updated_at': v12Stamp, ...row})
        .then((_) {});

    for (final (id, archived, unit) in const [
      ('v12-car', false, 'MILES'),
      ('v12-van', false, 'KILOMETERS'),
      ('v12-old', true, 'MILES'),
    ]) {
      await insert('vehicles', {
        'id': id,
        'name': 'Synthetic $id',
        'make': 'Vauxhall',
        'model': 'Corsa',
        'fuel_type': id == 'v12-van' ? 'DIESEL' : 'PETROL',
        'distance_unit': unit,
        'is_archived': archived ? 1 : 0,
        'purchase_price': 4200.5,
      });
    }
    for (final entry in {
      'theme_mode': 'system',
      'selected_vehicle_id': 'v12-car',
      'local_reminder_notifications_enabled': 'true',
    }.entries) {
      await db.insert('app_settings', {
        'key': entry.key,
        'value': entry.value,
        'updated_at': v12Stamp,
      });
    }
    await insert('record_categories', {
      'id': 'v12-custom',
      'type': 'EXPENSE',
      'name': 'Archived custom tolls',
      'sort_order': 55,
      'is_archived': 1,
    });

    // Refuels: full, partial, full (valid interval), missed marker, full.
    const refuels = [
      ('v12-r0', 1000, 1, 0, 40000, 6000),
      ('v12-r1', 1200, 0, 0, 15000, 2250),
      ('v12-r2', 1450, 1, 0, 30000, 4500),
      ('v12-r3', 1900, 1, 1, 42000, 6300),
      ('v12-r4', 2300, 1, 0, 38000, 5700),
    ];
    for (final (index, r) in refuels.indexed) {
      final when =
          '2026-02-${(index + 2).toString().padLeft(2, '0')}T08:00:00.000Z';
      await insert('refuels', {
        'id': r.$1,
        'vehicle_id': 'v12-car',
        'event_datetime': when,
        'odometer': r.$2,
        'fuel_type': 'PETROL',
        'total_cost_minor': r.$6,
        'volume_millilitres': r.$5,
        'unit_price_micros_per_litre': 1500000,
        'is_full_tank': r.$3,
        'missed_previous_refuel': r.$4,
        'station': 'Station $index',
      });
      await insert('odometer_entries', {
        'id': 'v12-odo-${r.$1}',
        'vehicle_id': 'v12-car',
        'event_datetime': when,
        'odometer': r.$2,
        'source_type': 'REFUEL',
        'source_record_id': r.$1,
      });
    }
    await insert('odometer_entries', {
      'id': 'v12-odo-manual',
      'vehicle_id': 'v12-van',
      'event_datetime': v12Stamp,
      'odometer': 50000,
      'source_type': 'MANUAL',
    });

    await insert('expenses', {
      'id': 'v12-e-plain',
      'vehicle_id': 'v12-car',
      'category_id': 'v12-custom',
      'event_datetime': '2026-02-10T10:00:00.000Z',
      'amount_minor': 350,
    });
    await insert('expenses', {
      'id': 'v12-e-linked',
      'vehicle_id': 'v12-car',
      'category_id': 'cat_expense_parking',
      'event_datetime': '2026-02-11T10:00:00.000Z',
      'amount_minor': 400,
      'merchant': 'Airport parking',
    });

    // Legacy simple income (no breakdown) and a V1.2 rideshare activity.
    await insert('income_records', {
      'id': 'v12-i-legacy',
      'vehicle_id': 'v12-car',
      'category_id': 'cat_income_delivery',
      'event_datetime': '2026-02-12T18:00:00.000Z',
      'amount_minor': 5000,
      'source': 'Synthetic payer',
    });
    await insert('income_records', {
      'id': 'v12-i-ride',
      'vehicle_id': 'v12-car',
      'category_id': 'cat_income_rideshare',
      'event_datetime': '2026-02-11T20:00:00.000Z',
      'amount_minor': 9000,
      'activity_type': 'rideshare',
      'base_amount_minor': 7000,
      'tips_minor': 1000,
      'travel_compensation_minor': 500,
      'other_income_minor': 500,
      'activity_distance_mm': 80467200,
      'duration_minutes': 240,
      'direct_costs_complete': 1,
    });
    await insert('income_records', {
      'id': 'v12-i-archived-vehicle',
      'vehicle_id': 'v12-old',
      'category_id': 'cat_income_other',
      'event_datetime': v12Stamp,
      'amount_minor': 100,
    });
    await db.insert('income_activity_expenses', {
      'income_id': 'v12-i-ride',
      'expense_id': 'v12-e-linked',
      'created_at': v12Stamp,
    });

    await insert('maintenance_items', {
      'id': 'v12-m-oil',
      'vehicle_id': 'v12-car',
      'name': 'Oil',
      'mileage_interval': 6000,
      'time_interval_days': 365,
      'reminder_schedule': v12Schedule,
    });
    await insert('maintenance_items', {
      'id': 'v12-m-mot',
      'vehicle_id': 'v12-car',
      'name': 'MOT',
      'category': 'MOT',
      'record_kind': 'expiry',
      'expiry_date': '2027-02-21',
      'reminder_schedule': v12Schedule,
    });
    await insert('maintenance_items', {
      'id': 'v12-m-archived',
      'vehicle_id': 'v12-car',
      'name': 'Timing belt',
      'mileage_interval': 60000,
      'is_archived': 1,
    });
    for (final (id, baseline, cost) in const [
      ('v12-s-base', 1, 0),
      ('v12-s-full', 0, 18000),
    ]) {
      await insert('services', {
        'id': id,
        'vehicle_id': 'v12-car',
        'event_datetime': baseline == 1
            ? '2025-06-01T09:00:00.000Z'
            : '2026-02-20T09:00:00.000Z',
        'odometer': baseline == 1 ? 500 : 2400,
        'total_cost_minor': cost,
        'is_baseline': baseline,
        'garage': baseline == 1 ? null : 'Synthetic garage',
      });
      await insert('service_items', {
        'id': '$id-item',
        'service_id': id,
        'maintenance_item_id': 'v12-m-oil',
        'item_name': 'Oil',
        'allocated_cost_minor': baseline == 1 ? null : 9000,
      });
    }
    await insert('service_items', {
      'id': 'v12-s-full-wipers',
      'service_id': 'v12-s-full',
      'item_name': 'Wipers',
      'allocated_cost_minor': 9000,
    });

    // A renewed document: the old one archived, the new one active.
    await insert('documents', {
      'id': 'v12-doc-mot-old',
      'vehicle_id': 'v12-car',
      'category': 'MOT',
      'title': 'MOT 2025',
      'expiry_date': '2026-02-21',
      'is_archived': 1,
      'archived_at': v12Stamp,
    });
    await insert('documents', {
      'id': 'v12-doc-mot',
      'vehicle_id': 'v12-car',
      'category': 'MOT',
      'title': 'MOT 2026',
      'issue_date': '2026-02-20',
      'expiry_date': '2027-02-21',
      'reminder_schedule': v12Schedule,
    });
    await insert('documents', {
      'id': 'v12-doc-insurance',
      'vehicle_id': 'v12-car',
      'category': 'Insurance',
      'title': 'Policy',
      'provider': 'Synthetic insurer',
    });
    await insert('attachments', {
      'id': 'v12-attachment',
      'parent_type': 'DOCUMENT',
      'parent_id': 'v12-doc-mot',
      'file_name': 'certificate.pdf',
      'stored_path': v12AttachmentPath,
      'mime_type': 'application/pdf',
      'file_size': v12AttachmentBytes.length,
    });
    return {for (final table in v12Tables) table: await db.query(table)};
  } finally {
    await db.close();
  }
}

/// A format-1 backup with the literal manifest keys V1.2 wrote, built
/// independently of current serializers.
Future<File> createReleasedV12Backup(
  String databasePath,
  Directory directory,
  Map<String, List<Map<String, Object?>>> rows,
) async {
  final bytes = await File(databasePath).readAsBytes();
  final manifest = {
    'app': 'DriveTracker',
    'backupFormatVersion': 1,
    'schemaVersion': 6,
    'createdAtUtc': v12Stamp,
    'database': {'path': 'database.sqlite', 'bytes': bytes.length},
    'tableCounts': {for (final e in rows.entries) e.key: e.value.length},
    'attachments': [
      {
        'id': 'v12-attachment',
        'storedPath': v12AttachmentPath,
        'archivePath': v12AttachmentPath,
        'fileName': 'certificate.pdf',
        'fileSize': v12AttachmentBytes.length,
        'parentType': 'DOCUMENT',
        'parentId': 'v12-doc-mot',
        'mimeType': 'application/pdf',
      },
    ],
  };
  final archive = Archive()
    ..add(ArchiveFile.string('manifest.json', jsonEncode(manifest)))
    ..add(ArchiveFile('database.sqlite', bytes.length, bytes))
    ..add(
      ArchiveFile(
        v12AttachmentPath,
        v12AttachmentBytes.length,
        v12AttachmentBytes,
      ),
    );
  return File('${directory.path}/released-v1_2.dtbackup')
      .writeAsBytes(ZipEncoder().encodeBytes(archive));
}

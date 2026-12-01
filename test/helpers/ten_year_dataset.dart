import 'dart:math';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Fixed "now" for the Stage 0 benchmark and parity snapshots.
final tenYearNow = DateTime(2026, 12, 1, 10);

class TenYearDataset {
  const TenYearDataset(this.vehicleIds, this.counts);

  final List<String> vehicleIds;
  final Map<String, int> counts;
}

/// Synthetic data, 3 vehicles × 10 years (Stage 0 §3.1):
/// ~1,500 refuels, 600 expenses, 120 services with 400 items, 2,000 income
/// activities, 300 documents with 150 attachment rows and 400 manual
/// odometer readings. Refuels include partials and missed-fill markers.
/// Deterministic: the same seed always produces the same rows.
Future<TenYearDataset> seedTenYearDataset(Database db, {int seed = 7}) async {
  final random = Random(seed);
  const stamp = '2026-01-01T00:00:00.000Z';
  final start = tenYearNow.subtract(const Duration(days: 3650)).toUtc();
  String at(int dayOffset, int minute) =>
      start.add(Duration(days: dayOffset, minutes: minute)).toIso8601String();

  final vehicleIds = ['bench-v0', 'bench-v1', 'bench-v2'];
  final counts = <String, int>{};
  void count(String table) => counts[table] = (counts[table] ?? 0) + 1;

  final batch = db.batch();
  void insert(String table, Map<String, Object?> row) {
    batch.insert(table, {'created_at': stamp, 'updated_at': stamp, ...row});
    count(table);
  }

  const expenseCategories = [
    'cat_expense_insurance',
    'cat_expense_parking',
    'cat_expense_toll',
    'cat_expense_repair',
    'cat_expense_cleaning',
  ];
  const documentCategories = ['MOT', 'Insurance', 'Tax', 'Breakdown cover'];

  for (var v = 0; v < vehicleIds.length; v++) {
    final vehicleId = vehicleIds[v];
    insert('vehicles', {
      'id': vehicleId,
      'name': 'Bench car $v',
      'make': 'Ford',
      'model': 'Focus',
      'fuel_type': v == 2 ? 'DIESEL' : 'PETROL',
      'distance_unit': v == 1 ? 'KILOMETERS' : 'MILES',
      'is_archived': 0,
    });

    // Refuels: 500 per vehicle, ~1 per week, odometer rising.
    var odometer = 10000;
    for (var i = 0; i < 500; i++) {
      odometer += 150 + random.nextInt(250);
      final full = random.nextInt(5) != 0;
      final missed = random.nextInt(40) == 0;
      final litres = 25000 + random.nextInt(25000);
      final price = 1200000 + random.nextInt(600000);
      final id = 'bench-r$v-$i';
      final when = at(i * 7 + v, i);
      insert('refuels', {
        'id': id,
        'vehicle_id': vehicleId,
        'event_datetime': when,
        'odometer': odometer,
        'fuel_type': v == 2 ? 'DIESEL' : 'PETROL',
        'total_cost_minor': (litres * price + 5000000) ~/ 10000000,
        'volume_millilitres': litres,
        'unit_price_micros_per_litre': price,
        'is_full_tank': full ? 1 : 0,
        'missed_previous_refuel': missed ? 1 : 0,
        'created_at': when,
        'updated_at': when,
      });
      insert('odometer_entries', {
        'id': 'bench-or$v-$i',
        'vehicle_id': vehicleId,
        'odometer': odometer,
        'event_datetime': when,
        'source_type': 'REFUEL',
        'source_record_id': id,
      });
    }

    // Manual odometer readings: 133-134 per vehicle (400 total).
    for (var i = 0; i < (v == 0 ? 134 : 133); i++) {
      insert('odometer_entries', {
        'id': 'bench-om$v-$i',
        'vehicle_id': vehicleId,
        'odometer': 10000 + i * 600,
        'event_datetime': at(i * 27 + 3, 30),
        'source_type': 'MANUAL',
      });
    }

    for (var i = 0; i < 200; i++) {
      insert('expenses', {
        'id': 'bench-e$v-$i',
        'vehicle_id': vehicleId,
        'category_id': expenseCategories[i % expenseCategories.length],
        'event_datetime': at(i * 18 + 2, 45),
        'amount_minor': 500 + random.nextInt(20000),
        'merchant': 'Merchant ${i % 9}',
      });
    }

    // Maintenance items and services: 40 services, ~133 items per vehicle.
    final itemIds = <String>[];
    for (var i = 0; i < 12; i++) {
      final id = 'bench-m$v-$i';
      itemIds.add(id);
      insert('maintenance_items', {
        'id': id,
        'vehicle_id': vehicleId,
        'name': 'Item $i',
        'mileage_interval': i.isEven ? 6000 + i * 500 : null,
        'time_interval_days': i % 3 == 0 ? 365 : (i.isOdd ? 730 : null),
        'is_archived': i == 11 ? 1 : 0,
      });
    }
    var itemCounter = 0;
    for (var i = 0; i < 40; i++) {
      final serviceId = 'bench-s$v-$i';
      final when = at(i * 90 + 5, 10);
      final serviceOdometer = 10000 + i * 4500;
      insert('services', {
        'id': serviceId,
        'vehicle_id': vehicleId,
        'event_datetime': when,
        'odometer': serviceOdometer,
        'total_cost_minor': i == 0 ? 0 : 8000 + random.nextInt(40000),
        'is_baseline': i == 0 ? 1 : 0,
      });
      insert('odometer_entries', {
        'id': 'bench-os$v-$i',
        'vehicle_id': vehicleId,
        'odometer': serviceOdometer,
        'event_datetime': when,
        'source_type': 'SERVICE',
        'source_record_id': serviceId,
      });
      final items = i % 3 == 0 ? 4 : 3;
      for (var k = 0; k < items && itemCounter < (v == 0 ? 134 : 133); k++) {
        final item = itemIds[(i + k) % itemIds.length];
        insert('service_items', {
          'id': 'bench-si$v-$itemCounter',
          'service_id': serviceId,
          'maintenance_item_id': item,
          'item_name': 'Item work $k',
        });
        itemCounter++;
      }
    }

    for (var i = 0; i < (v == 0 ? 668 : 666); i++) {
      insert('income_records', {
        'id': 'bench-i$v-$i',
        'vehicle_id': vehicleId,
        'category_id': 'cat_income_rideshare',
        'event_datetime': at(i * 5 + 1, 20),
        'amount_minor': 1000 + random.nextInt(9000),
        'activity_type': i.isEven ? 'rideshare' : 'simple',
      });
    }

    for (var i = 0; i < 100; i++) {
      final id = 'bench-d$v-$i';
      final expiry = tenYearNow.add(Duration(days: i * 37 - 3300));
      final archived = i < 96;
      insert('documents', {
        'id': id,
        'vehicle_id': vehicleId,
        'category': documentCategories[i % documentCategories.length],
        'title': 'Document $i',
        'expiry_date':
            '${expiry.year.toString().padLeft(4, '0')}-'
            '${expiry.month.toString().padLeft(2, '0')}-'
            '${expiry.day.toString().padLeft(2, '0')}',
        'is_archived': archived ? 1 : 0,
        'archived_at': archived ? stamp : null,
      });
      if (i.isEven) {
        insert('attachments', {
          'id': 'bench-a$v-$i',
          'parent_type': 'DOCUMENT',
          'parent_id': id,
          'file_name': 'scan$i.pdf',
          'stored_path': 'attachments/document/$id/scan$i.pdf',
          'mime_type': 'application/pdf',
          'file_size': 1024,
        });
      }
    }
  }
  await batch.commit(noResult: true);
  return TenYearDataset(vehicleIds, counts);
}

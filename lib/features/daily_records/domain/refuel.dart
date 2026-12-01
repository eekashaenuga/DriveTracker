import '../../vehicles/domain/vehicle.dart';

/// Which pair of values the user typed on the refuel form (schema V7
/// `refuels.entry_mode`). The third value was calculated, so an edit
/// recalculates the same field. Legacy rows have no mode (`null`).
enum RefuelEntryMode {
  litresPrice('litres_price'),
  litresTotal('litres_total'),
  priceTotal('price_total');

  const RefuelEntryMode(this.storageValue);

  final String storageValue;

  static RefuelEntryMode? fromStorage(Object? value) {
    for (final mode in values) {
      if (mode.storageValue == value) return mode;
    }
    return null;
  }
}

/// "Repeat a recent one": what may be copied from the last refuel. Odometer,
/// litres, total and date are deliberately absent and are never pre-filled.
class RefuelPrefill {
  const RefuelPrefill({
    required this.fuelType,
    required this.isFullTank,
    this.station,
    this.unitPriceMicrosPerLitre,
  });

  factory RefuelPrefill.fromRefuel(Refuel refuel) => RefuelPrefill(
    station: refuel.station,
    fuelType: refuel.fuelType,
    isFullTank: refuel.isFullTank,
    unitPriceMicrosPerLitre: refuel.unitPriceMicrosPerLitre,
  );

  final String? station;
  final FuelType fuelType;
  final bool isFullTank;
  final int? unitPriceMicrosPerLitre;
}

class RefuelDraft {
  const RefuelDraft({
    required this.vehicleId,
    required this.eventDateTime,
    required this.odometer,
    required this.fuelType,
    required this.totalCostMinor,
    required this.volumeMillilitres,
    required this.unitPriceMicrosPerLitre,
    required this.isFullTank,
    required this.missedPreviousRefuel,
    this.station,
    this.notes,
    this.entryMode,
  });

  final RefuelEntryMode? entryMode;
  final String vehicleId;
  final DateTime eventDateTime;
  final int odometer;
  final FuelType fuelType;
  final int totalCostMinor;
  final int volumeMillilitres;
  final int unitPriceMicrosPerLitre;
  final bool isFullTank;
  final bool missedPreviousRefuel;
  final String? station;
  final String? notes;
}

class Refuel {
  const Refuel({
    required this.id,
    required this.vehicleId,
    required this.eventDateTime,
    required this.odometer,
    required this.fuelType,
    required this.totalCostMinor,
    required this.volumeMillilitres,
    required this.unitPriceMicrosPerLitre,
    required this.isFullTank,
    required this.missedPreviousRefuel,
    required this.createdAt,
    required this.updatedAt,
    this.station,
    this.notes,
    this.entryMode,
  });

  final RefuelEntryMode? entryMode;
  final String id;
  final String vehicleId;
  final DateTime eventDateTime;
  final int odometer;
  final FuelType fuelType;
  final int totalCostMinor;
  final int volumeMillilitres;
  final int unitPriceMicrosPerLitre;
  final bool isFullTank;
  final bool missedPreviousRefuel;
  final String? station;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'vehicle_id': vehicleId,
      'event_datetime': eventDateTime.toUtc().toIso8601String(),
      'odometer': odometer,
      'fuel_type': fuelType.storageValue,
      'total_cost_minor': totalCostMinor,
      'volume_millilitres': volumeMillilitres,
      'unit_price_micros_per_litre': unitPriceMicrosPerLitre,
      'is_full_tank': isFullTank ? 1 : 0,
      'missed_previous_refuel': missedPreviousRefuel ? 1 : 0,
      'station': station,
      'notes': notes,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'entry_mode': entryMode?.storageValue,
    };
  }

  factory Refuel.fromMap(Map<String, Object?> map) {
    return Refuel(
      id: map['id'] as String,
      vehicleId: map['vehicle_id'] as String,
      eventDateTime: DateTime.parse(map['event_datetime'] as String),
      odometer: map['odometer'] as int,
      fuelType: FuelType.fromStorage(map['fuel_type'] as String),
      totalCostMinor: map['total_cost_minor'] as int,
      volumeMillilitres: map['volume_millilitres'] as int,
      unitPriceMicrosPerLitre: map['unit_price_micros_per_litre'] as int,
      isFullTank: map['is_full_tank'] == 1,
      missedPreviousRefuel: map['missed_previous_refuel'] == 1,
      station: map['station'] as String?,
      notes: map['notes'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      entryMode: RefuelEntryMode.fromStorage(map['entry_mode']),
    );
  }
}

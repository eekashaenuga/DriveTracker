import '../../../core/utilities/money.dart';

enum FuelType {
  petrol('Petrol', 'PETROL'),
  diesel('Diesel', 'DIESEL'),
  hybrid('Hybrid', 'HYBRID'),
  pluginHybrid('Plug-in hybrid', 'PLUGIN_HYBRID'),
  electric('Electric', 'ELECTRIC'),
  lpg('LPG', 'LPG'),
  other('Other', 'OTHER');

  const FuelType(this.label, this.storageValue);

  final String label;
  final String storageValue;

  static FuelType fromStorage(String value) {
    return FuelType.values.firstWhere(
      (type) => type.storageValue == value,
      orElse: () => FuelType.other,
    );
  }
}

enum DistanceUnit {
  miles('Miles', 'mi', 'MILES'),
  kilometers('Kilometers', 'km', 'KILOMETERS');

  const DistanceUnit(this.label, this.shortLabel, this.storageValue);

  final String label;
  final String shortLabel;
  final String storageValue;

  static DistanceUnit fromStorage(String value) {
    return DistanceUnit.values.firstWhere(
      (unit) => unit.storageValue == value,
      orElse: () => DistanceUnit.miles,
    );
  }
}

/// Per-vehicle fuel volume display unit (schema V7 `vehicles.volume_unit`).
/// Stored volumes are always millilitres; this only affects display/entry.
enum VolumeUnit {
  litres('L'),
  ukGallons('gal_uk'),
  usGallons('gal_us');

  const VolumeUnit(this.storageValue);

  final String storageValue;

  static VolumeUnit? fromStorage(Object? value) {
    for (final unit in values) {
      if (unit.storageValue == value) return unit;
    }
    return null;
  }
}

/// Per-vehicle economy display unit (schema V7 `vehicles.economy_unit`).
enum EconomyUnit {
  ukMpg('mpg_uk'),
  usMpg('mpg_us'),
  litresPer100Km('l_per_100km'),
  kmPerLitre('km_per_l');

  const EconomyUnit(this.storageValue);

  final String storageValue;

  static EconomyUnit? fromStorage(Object? value) {
    for (final unit in values) {
      if (unit.storageValue == value) return unit;
    }
    return null;
  }
}

class Vehicle {
  /// V1.2 only supported GBP; it is the documented default for V7.
  static const defaultCurrencyCode = 'GBP';

  const Vehicle({
    required this.id,
    required this.name,
    required this.make,
    required this.model,
    required this.fuelType,
    required this.distanceUnit,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
    this.year,
    this.registration,
    this.photoPath,
    this.trim,
    this.engine,
    this.transmission,
    this.vin,
    this.colour,
    this.purchaseDate,
    this.purchaseMileage,
    this.purchasePrice,
    this.seller,
    this.notes,
    this.currencyCode = defaultCurrencyCode,
    this.volumeUnit = VolumeUnit.litres,
    this.economyUnit = EconomyUnit.ukMpg,
  });

  final String id;
  final String name;
  final String make;
  final String model;
  final int? year;
  final String? registration;
  final FuelType fuelType;
  final DistanceUnit distanceUnit;
  final String? photoPath;
  final String? trim;
  final String? engine;
  final String? transmission;
  final String? vin;
  final String? colour;
  final DateTime? purchaseDate;
  final int? purchaseMileage;
  final double? purchasePrice;
  final String? seller;
  final String? notes;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// ISO 4217 code. Locked once the vehicle has any money record.
  final String currencyCode;

  /// `null` only if a row was written without one; treat as litres.
  final VolumeUnit? volumeUnit;

  /// `null` only if a row was written without one; treat as UK MPG.
  final EconomyUnit? economyUnit;

  /// Derived only; purchase_price remains the canonical persisted value.
  int? get acquisitionCostMinor {
    final price = purchasePrice;
    if (price == null || !price.isFinite || price < 0) return null;
    return MoneyAmount.parseMinor(price.toString());
  }

  String get description {
    final details = <String>[if (year != null) year.toString(), make, model];
    return details.join(' ');
  }

  String get registrationLabel {
    final value = registration;
    if (value == null || value.isEmpty) {
      return 'No registration';
    }
    return value;
  }

  Map<String, Object?> toMap() {
    return {
      'id': id,
      'name': name,
      'make': make,
      'model': model,
      'year': year,
      'registration': registration,
      'fuel_type': fuelType.storageValue,
      'distance_unit': distanceUnit.storageValue,
      'photo_path': photoPath,
      'trim': trim,
      'engine': engine,
      'transmission': transmission,
      'vin': vin,
      'colour': colour,
      'purchase_date': purchaseDate?.toUtc().toIso8601String(),
      'purchase_mileage': purchaseMileage,
      'purchase_price': purchasePrice,
      'seller': seller,
      'notes': notes,
      'is_archived': isArchived ? 1 : 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'currency_code': currencyCode,
      'volume_unit': volumeUnit?.storageValue,
      'economy_unit': economyUnit?.storageValue,
    };
  }

  /// Copies V7-only settings that the V1.2 form does not edit.
  Vehicle withV7SettingsFrom(Vehicle other) {
    return Vehicle(
      id: id,
      name: name,
      make: make,
      model: model,
      fuelType: fuelType,
      distanceUnit: distanceUnit,
      isArchived: isArchived,
      createdAt: createdAt,
      updatedAt: updatedAt,
      year: year,
      registration: registration,
      photoPath: photoPath,
      trim: trim,
      engine: engine,
      transmission: transmission,
      vin: vin,
      colour: colour,
      purchaseDate: purchaseDate,
      purchaseMileage: purchaseMileage,
      purchasePrice: purchasePrice,
      seller: seller,
      notes: notes,
      currencyCode: other.currencyCode,
      volumeUnit: other.volumeUnit,
      economyUnit: other.economyUnit,
    );
  }

  factory Vehicle.fromMap(Map<String, Object?> map) {
    return Vehicle(
      id: map['id'] as String,
      name: map['name'] as String,
      make: map['make'] as String,
      model: map['model'] as String,
      year: map['year'] as int?,
      registration: map['registration'] as String?,
      fuelType: FuelType.fromStorage(map['fuel_type'] as String),
      distanceUnit: DistanceUnit.fromStorage(map['distance_unit'] as String),
      photoPath: map['photo_path'] as String?,
      trim: map['trim'] as String?,
      engine: map['engine'] as String?,
      transmission: map['transmission'] as String?,
      vin: map['vin'] as String?,
      colour: map['colour'] as String?,
      purchaseDate: _optionalDate(map['purchase_date']),
      purchaseMileage: map['purchase_mileage'] as int?,
      purchasePrice: (map['purchase_price'] as num?)?.toDouble(),
      seller: map['seller'] as String?,
      notes: map['notes'] as String?,
      isArchived: map['is_archived'] == 1,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      currencyCode: map['currency_code'] as String? ?? defaultCurrencyCode,
      volumeUnit: VolumeUnit.fromStorage(map['volume_unit']),
      economyUnit: EconomyUnit.fromStorage(map['economy_unit']),
    );
  }

  static DateTime? _optionalDate(Object? value) {
    if (value == null) {
      return null;
    }
    return DateTime.parse(value as String);
  }
}

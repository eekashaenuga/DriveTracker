import '../../features/vehicles/domain/vehicle.dart';

/// Shows full-to-full economy (calculated in UK MPG) in a vehicle's chosen
/// economy unit. Units are never mixed: every figure for one vehicle goes
/// through the same unit.
class EconomyFormat {
  const EconomyFormat._();

  static const _usGallonsPerUkGallon = 1.200949925;
  static const _kmPerMile = 1.609344;
  static const _litresPerUkGallon = 4.54609;

  static EconomyUnit unitOf(Vehicle vehicle) =>
      vehicle.economyUnit ?? EconomyUnit.ukMpg;

  /// [ukMpg] converted to [unit].
  static double convert(double ukMpg, EconomyUnit unit) {
    return switch (unit) {
      EconomyUnit.ukMpg => ukMpg,
      EconomyUnit.usMpg => ukMpg / _usGallonsPerUkGallon,
      EconomyUnit.litresPer100Km =>
        100 * _litresPerUkGallon / (ukMpg * _kmPerMile),
      EconomyUnit.kmPerLitre => ukMpg * _kmPerMile / _litresPerUkGallon,
    };
  }

  static String label(EconomyUnit unit) => switch (unit) {
    EconomyUnit.ukMpg => 'mpg',
    EconomyUnit.usMpg => 'mpg (US)',
    EconomyUnit.litresPer100Km => 'L/100 km',
    EconomyUnit.kmPerLitre => 'km/L',
  };

  static String spokenLabel(EconomyUnit unit) => switch (unit) {
    EconomyUnit.ukMpg => 'miles per gallon',
    EconomyUnit.usMpg => 'US miles per gallon',
    EconomyUnit.litresPer100Km => 'litres per 100 kilometres',
    EconomyUnit.kmPerLitre => 'kilometres per litre',
  };

  /// Lower is better only for L/100 km.
  static bool higherIsBetter(EconomyUnit unit) =>
      unit != EconomyUnit.litresPer100Km;

  /// One decimal place, as on the designs ("52.4").
  static String number(double ukMpg, EconomyUnit unit) =>
      convert(ukMpg, unit).toStringAsFixed(1);
}

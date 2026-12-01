import '../../../core/utilities/money.dart';
import '../../vehicles/domain/vehicle.dart';
import 'refuel.dart';

class FuelEconomyInterval {
  const FuelEconomyInterval({
    required this.startRefuel,
    required this.endRefuel,
    required this.distance,
    required this.volumeMillilitres,
    required this.ukMpg,
  });

  final Refuel startRefuel;
  final Refuel endRefuel;
  final int distance;
  final int volumeMillilitres;
  final double ukMpg;
}

class FuelEconomyCalculator {
  const FuelEconomyCalculator._();

  static List<FuelEconomyInterval> validIntervals({
    required List<Refuel> refuels,
    required DistanceUnit distanceUnit,
  }) {
    final sorted = [...refuels]
      ..sort((a, b) {
        final eventCompare = a.eventDateTime.compareTo(b.eventDateTime);
        if (eventCompare != 0) {
          return eventCompare;
        }
        return a.createdAt.compareTo(b.createdAt);
      });

    Refuel? startFull;
    var accumulatedMillilitres = 0;
    final intervals = <FuelEconomyInterval>[];

    for (final refuel in sorted) {
      if (refuel.fuelType == FuelType.electric) {
        startFull = null;
        accumulatedMillilitres = 0;
        continue;
      }
      if (refuel.missedPreviousRefuel) {
        startFull = refuel.isFullTank ? refuel : null;
        accumulatedMillilitres = 0;
        continue;
      }

      final start = startFull;
      if (start == null) {
        if (refuel.isFullTank) {
          startFull = refuel;
          accumulatedMillilitres = 0;
        }
        continue;
      }

      if (refuel.odometer <= start.odometer) {
        startFull = refuel.isFullTank ? refuel : null;
        accumulatedMillilitres = 0;
        continue;
      }

      accumulatedMillilitres += refuel.volumeMillilitres;
      if (!refuel.isFullTank) {
        continue;
      }

      final distance = refuel.odometer - start.odometer;
      final ukMpg = _ukMpg(
        distance: distance,
        volumeMillilitres: accumulatedMillilitres,
        distanceUnit: distanceUnit,
      );
      if (ukMpg != null) {
        intervals.add(
          FuelEconomyInterval(
            startRefuel: start,
            endRefuel: refuel,
            distance: distance,
            volumeMillilitres: accumulatedMillilitres,
            ukMpg: ukMpg,
          ),
        );
      }

      startFull = refuel;
      accumulatedMillilitres = 0;
    }

    return intervals;
  }

  static double? aggregateUkMpg(
    Iterable<FuelEconomyInterval> intervals,
    DistanceUnit unit,
  ) {
    var distance = 0;
    var volume = 0;
    for (final interval in intervals) {
      distance += interval.distance;
      volume += interval.volumeMillilitres;
    }
    return _ukMpg(
      distance: distance,
      volumeMillilitres: volume,
      distanceUnit: unit,
    );
  }

  static FuelEconomyInterval? latestValidInterval({
    required List<Refuel> refuels,
    required DistanceUnit distanceUnit,
  }) {
    final intervals = validIntervals(
      refuels: refuels,
      distanceUnit: distanceUnit,
    );
    if (intervals.isEmpty) {
      return null;
    }
    return intervals.last;
  }

  /// Same result as [latestValidInterval] over the full history, reading
  /// only a recent window via [newestFirst] (newest refuel first, at most
  /// `limit` rows, ordered by event time then creation time).
  ///
  /// After any non-electric full fill F the state machine in
  /// [validIntervals] is "chain starts at F, nothing accumulated" whatever
  /// came before, so running it from the earliest such fill in the window
  /// yields exactly the later intervals of a full run. The window grows
  /// until an interval is found or the history is exhausted.
  static Future<FuelEconomyInterval?> latestValidIntervalPaged({
    required Future<List<Refuel>> Function(int limit) newestFirst,
    required DistanceUnit distanceUnit,
    int initialLimit = 32,
  }) async {
    var limit = initialLimit < 1 ? 1 : initialLimit;
    while (true) {
      final recent = await newestFirst(limit);
      final exhausted = recent.length < limit;
      final oldestFirst = recent.reversed.toList();
      var window = oldestFirst;
      if (!exhausted) {
        final anchor = oldestFirst.indexWhere(
          (r) => r.isFullTank && r.fuelType != FuelType.electric,
        );
        window = anchor < 0 ? const [] : oldestFirst.sublist(anchor);
      }
      final interval = window.isEmpty
          ? null
          : latestValidInterval(refuels: window, distanceUnit: distanceUnit);
      if (interval != null || exhausted) return interval;
      limit *= 4;
    }
  }

  static double? _ukMpg({
    required int distance,
    required int volumeMillilitres,
    required DistanceUnit distanceUnit,
  }) {
    if (distance <= 0 || volumeMillilitres <= 0) {
      return null;
    }

    final litres = volumeMillilitres / FuelNumbers.millilitresPerLitre;
    final gallons = litres * FuelNumbers.imperialGallonsPerLitre;
    if (gallons <= 0) {
      return null;
    }
    final miles = distanceUnit == DistanceUnit.miles
        ? distance.toDouble()
        : distance / 1.609344;
    return miles / gallons;
  }
}

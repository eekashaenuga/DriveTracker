import 'dart:math';

import 'package:drivetracker/features/daily_records/domain/fuel_economy_calculator.dart';
import 'package:drivetracker/features/daily_records/domain/fuel_entry_calculator.dart';
import 'package:drivetracker/features/daily_records/domain/refuel.dart';
import 'package:drivetracker/features/vehicles/domain/vehicle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stage 0 §5 property tests. Seeds are fixed so failures are reproducible;
/// the failing seed is printed in the reason.
void main() {
  test('full-to-full economy on 300 random refuel sequences', () async {
    for (var seed = 0; seed < 300; seed++) {
      final random = Random(seed);
      final unit = random.nextBool()
          ? DistanceUnit.miles
          : DistanceUnit.kilometers;
      final refuels = _randomSequence(random);
      {
        final intervals = FuelEconomyCalculator.validIntervals(
          refuels: refuels,
          distanceUnit: unit,
        );
        final sorted = [...refuels]
          ..sort((a, b) => a.eventDateTime.compareTo(b.eventDateTime));
        final index = {for (final (i, r) in sorted.indexed) r.id: i};
        var usedVolume = 0;
        for (final interval in intervals) {
          final start = index[interval.startRefuel.id]!;
          final end = index[interval.endRefuel.id]!;
          expect(end, greaterThan(start));
          expect(interval.startRefuel.isFullTank, isTrue);
          expect(interval.endRefuel.isFullTank, isTrue);
          expect(interval.distance, greaterThan(0));
          final inside = sorted.sublist(start + 1, end + 1);
          for (final r in inside) {
            expect(
              r.missedPreviousRefuel,
              isFalse,
              reason:
                  'seed $seed: chain crosses a missed-fill marker at ${r.id}',
            );
          }
          for (final r in [sorted[start], ...inside]) {
            expect(
              r.fuelType,
              isNot(FuelType.electric),
              reason: 'seed $seed: chain mixes in an electric (kWh) record',
            );
          }
          expect(
            interval.volumeMillilitres,
            inside.fold<int>(0, (s, r) => s + r.volumeMillilitres),
            reason: 'seed $seed: interval volume is exactly what was refilled',
          );
          usedVolume += interval.volumeMillilitres;
        }
        final bought = refuels
            .where((r) => r.fuelType != FuelType.electric)
            .fold<int>(0, (s, r) => s + r.volumeMillilitres);
        expect(usedVolume, lessThanOrEqualTo(bought), reason: 'seed $seed');

        // The windowed lookup used by Home matches the full calculation.
        final expected = FuelEconomyCalculator.latestValidInterval(
          refuels: refuels,
          distanceUnit: unit,
        );
        final newestFirst = sorted.reversed.toList();
        for (final initial in [1, 2, 3, 32]) {
          final paged = await FuelEconomyCalculator.latestValidIntervalPaged(
            newestFirst: (limit) async => newestFirst.take(limit).toList(),
            distanceUnit: unit,
            initialLimit: initial,
          );
          expect(
            paged == null
                ? null
                : [paged.startRefuel.id, paged.endRefuel.id, paged.ukMpg],
            expected == null
                ? null
                : [
                    expected.startRefuel.id,
                    expected.endRefuel.id,
                    expected.ukMpg,
                  ],
            reason: 'seed $seed, initial window $initial',
          );
        }
      }
    }
  });

  group('"enter any two" round trips', () {
    test('any two inputs give a stable third value', () {
      final random = Random(2026);
      for (var i = 0; i < 5000; i++) {
        final truth = FuelEntryValues(
          totalCostMinor: 100 + random.nextInt(30000),
          volumeMillilitres: 1000 + random.nextInt(119000),
          unitPriceMicrosPerLitre: 500000 + random.nextInt(2500000),
        );
        for (final mode in RefuelEntryMode.values) {
          final missing = FuelEntryCalculator.calculatedFieldFor(mode);
          final typed = _clear(truth, missing);
          final first = FuelEntryCalculator.completeForMode(mode, typed);
          final calculated = _value(first, missing);
          if (calculated == null || calculated <= 0) continue;

          // Re-entering the same two values recalculates the same third.
          final second = FuelEntryCalculator.completeForMode(
            mode,
            _clear(first, missing),
          );
          expect(_triple(second), _triple(first), reason: 'case $i $mode');

          // Editing a stored record recalculates the same field again.
          final edited = FuelEntryCalculator.completeForMode(mode, first);
          expect(_triple(edited), _triple(first), reason: 'case $i $mode');

          // The form's step-by-step entry agrees with the stored mode.
          final typedFields = FuelEntryField.values.where((f) => f != missing);
          var state = const FuelEntryValues();
          var manual = <FuelEntryField>[];
          FuelEntryField? lastCalculated;
          for (final field in typedFields) {
            final result = FuelEntryCalculator.update(
              current: state,
              manualFields: manual,
              editedField: field,
              editedValue: _value(typed, field),
            );
            state = result.values;
            manual = result.manualFields;
            lastCalculated = result.calculatedField;
          }
          expect(lastCalculated, missing);
          expect(_triple(state), _triple(first), reason: 'case $i $mode');
          expect(FuelEntryCalculator.entryModeFor(manual), mode);
        }
      }
    });
  });
}

List<Refuel> _randomSequence(Random random) {
  final count = 2 + random.nextInt(40);
  var odometer = 10000;
  var at = DateTime.utc(2024, 1, 1);
  return [
    for (var i = 0; i < count; i++)
      () {
        at = at.add(Duration(hours: 1 + random.nextInt(400)));
        // Mostly forward, sometimes a correction backwards.
        odometer += random.nextInt(10) == 0
            ? -random.nextInt(300)
            : random.nextInt(600);
        final electric = random.nextInt(12) == 0;
        return Refuel(
          id: 'r$i',
          vehicleId: 'v',
          eventDateTime: at,
          odometer: odometer < 0 ? 0 : odometer,
          fuelType: electric ? FuelType.electric : FuelType.petrol,
          totalCostMinor: 100 + random.nextInt(9000),
          volumeMillilitres: 1000 + random.nextInt(60000),
          unitPriceMicrosPerLitre: 1500000,
          isFullTank: random.nextInt(3) != 0,
          missedPreviousRefuel: random.nextInt(8) == 0,
          createdAt: at,
          updatedAt: at,
        );
      }(),
  ];
}

FuelEntryValues _clear(FuelEntryValues v, FuelEntryField field) =>
    switch (field) {
      FuelEntryField.totalCost => v.copyWith(clearTotalCost: true),
      FuelEntryField.volume => v.copyWith(clearVolume: true),
      FuelEntryField.unitPrice => v.copyWith(clearUnitPrice: true),
    };

int? _value(FuelEntryValues v, FuelEntryField field) => switch (field) {
  FuelEntryField.totalCost => v.totalCostMinor,
  FuelEntryField.volume => v.volumeMillilitres,
  FuelEntryField.unitPrice => v.unitPriceMicrosPerLitre,
};

List<int?> _triple(FuelEntryValues v) => [
  v.totalCostMinor,
  v.volumeMillilitres,
  v.unitPriceMicrosPerLitre,
];

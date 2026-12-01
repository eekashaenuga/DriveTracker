import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_controller.dart';
import '../../../app/router/app_navigation.dart';
import '../../../app/theme/dt_category_colors.dart';
import '../../../app/theme/dt_tokens.dart';
import '../../../core/utilities/formatters.dart';
import '../../../core/utilities/money.dart';
import '../../../shared/widgets/dt_bottom_sheet.dart';
import '../../daily_records/domain/income.dart';
import '../../daily_records/domain/refuel.dart';
import '../../vehicles/domain/vehicle.dart';

/// "Add a record" (`docs/design/screens/QuickAdd.dc.html`).
Future<void> showAddRecordSheet(BuildContext context) {
  return showDTBottomSheet<void>(
    context: context,
    builder: (sheetContext) => AddRecordSheet(parentContext: context),
  );
}

class AddRecordSheet extends StatelessWidget {
  const AddRecordSheet({required this.parentContext, super.key});

  /// Forms open from here after the sheet closes.
  final BuildContext parentContext;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriveTrackerController>();
    final vehicle = controller.selectedVehicle;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);

    void go(void Function(BuildContext parent) open) {
      Navigator.of(context).pop();
      open(parentContext);
    }

    final tiles = <_TileData>[
      _TileData(
        key: const Key('actionRefuelTile'),
        label: 'Refuel',
        icon: Icons.local_gas_station_outlined,
        tone: tones.fuel,
        onTap: () => go((c) => AppNavigation.openRefuel(c)),
      ),
      _TileData(
        key: const Key('actionExpenseTile'),
        label: 'Expense',
        icon: Icons.receipt_long_outlined,
        tone: tones.expense,
        onTap: () => go((c) => AppNavigation.openExpense(c)),
      ),
      _TileData(
        key: const Key('actionServiceTile'),
        label: 'Service',
        icon: Icons.build_outlined,
        tone: tones.service,
        onTap: () => go((c) => AppNavigation.openService(c)),
      ),
      _TileData(
        key: const Key('actionIncomeTile'),
        label: 'Earnings',
        icon: Icons.attach_money_rounded,
        tone: tones.earnings,
        onTap: () => go((c) => AppNavigation.openIncome(c)),
      ),
      _TileData(
        key: const Key('actionDocumentTile'),
        label: 'Document',
        icon: Icons.description_outlined,
        tone: tones.neutral,
        onTap: () => go(
          (c) => AppNavigation.openAddDocument(c, vehicleId: vehicle?.id),
        ),
      ),
      _TileData(
        key: const Key('actionOdometerTile'),
        label: 'Odometer',
        icon: Icons.speed_rounded,
        tone: tones.neutral,
        onTap: () => go((c) => AppNavigation.openUpdateOdometer(c)),
      ),
    ];

    final repeats = <_RepeatData>[
      if (controller.latestRefuelForSelected case final Refuel refuel)
        _refuelRepeat(refuel, () {
          go(
            (c) => AppNavigation.openRefuel(
              c,
              prefill: RefuelPrefill.fromRefuel(refuel),
            ),
          );
        }),
      if (controller.latestTemplatedIncomeForSelected case final Income income)
        _incomeRepeat(income, controller.currentTime, () {
          go(
            (c) => AppNavigation.openIncome(
              c,
              template: income.activity.type,
              categoryId: income.categoryId,
            ),
          );
        }),
    ];

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      child: SingleChildScrollView(
        key: const Key('addRecordSheet'),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Add a record',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (vehicle != null)
                        Text(
                          'to ${_vehicleLabel(vehicle)}',
                          key: const Key('addRecordSheetVehicle'),
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: const Key('addRecordSheetClose'),
                  tooltip: 'Close',
                  style: IconButton.styleFrom(
                    backgroundColor: tones.neutral.container,
                    shape: const CircleBorder(),
                    minimumSize: const Size.square(48),
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  icon: Icon(Icons.close_rounded, color: colors.onSurface),
                ),
              ],
            ),
            const SizedBox(height: 18),
            _TileGrid(tiles: tiles),
            if (repeats.isNotEmpty) ...[
              const SizedBox(height: 18),
              Semantics(
                header: true,
                child: Text(
                  'Repeat a recent one',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: DTSpacing.sm),
              for (final repeat in repeats) ...[
                _RepeatRow(data: repeat),
                const SizedBox(height: DTSpacing.sm),
              ],
            ],
            const SizedBox(height: 18),
            OutlinedButton.icon(
              key: const Key('addRecordSheetCalculator'),
              onPressed: () =>
                  go((c) => AppNavigation.openFuelCalculator(c)),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: colors.outline),
              ),
              icon: const Icon(Icons.calculate_outlined),
              label: const Text('Fuel calculator'),
            ),
          ],
        ),
      ),
    );
  }

  static String _vehicleLabel(Vehicle vehicle) {
    final reg = (vehicle.registration ?? '').trim();
    return reg.isEmpty ? vehicle.name : '${vehicle.name} · $reg';
  }

  static _RepeatData _refuelRepeat(Refuel refuel, VoidCallback onTap) {
    final station = (refuel.station ?? '').trim();
    final price = refuel.unitPriceMicrosPerLitre;
    return _RepeatData(
      key: const Key('repeatRefuelRow'),
      title: station.isEmpty ? 'Refuel like last time' : 'Refuel at $station',
      subtitle: [
        refuel.isFullTank ? 'Full tank' : 'Partial fill',
        refuel.fuelType.label,
        if (price > 0)
          'last ${FuelNumbers.formatPencePerLitre(price).replaceAll(' ', '')}',
      ].join(' · '),
      onTap: onTap,
    );
  }

  static _RepeatData _incomeRepeat(
    Income income,
    DateTime now,
    VoidCallback onTap,
  ) {
    return _RepeatData(
      key: const Key('repeatIncomeRow'),
      title: income.activity.type.label,
      subtitle:
          'Template · last used ${DTFormatters.activityDateTime(income.eventDateTime, now: now)}',
      onTap: onTap,
    );
  }
}

class _TileData {
  const _TileData({
    required this.key,
    required this.label,
    required this.icon,
    required this.tone,
    required this.onTap,
  });

  final Key key;
  final String label;
  final IconData icon;
  final DTCategoryTone tone;
  final VoidCallback onTap;
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<_TileData> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // 3×2 as designed; 2 columns when narrow or with large text.
        final columns =
            constraints.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(13) > 22
            ? 2
            : 3;
        const spacing = 10.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final tile in tiles)
              SizedBox(width: width, child: _Tile(data: tile)),
          ],
        );
      },
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.data});

  final _TileData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: 'Add ${data.label.toLowerCase()}',
      excludeSemantics: true,
      child: Material(
        key: data.key,
        color: data.tone.container,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: data.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(data.icon, color: data.tone.accent, size: 24),
                  const SizedBox(height: DTSpacing.sm),
                  Text(
                    data.label,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: data.tone.onContainer,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RepeatData {
  const _RepeatData({
    required this.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final Key key;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class _RepeatRow extends StatelessWidget {
  const _RepeatRow({required this.data});

  final _RepeatData data;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      label: '${data.title}, ${data.subtitle}. Opens the form; nothing is saved until you press Save',
      excludeSemantics: true,
      child: Material(
        key: data.key,
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: data.onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 56),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          data.title,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          data.subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.replay_rounded, color: colors.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

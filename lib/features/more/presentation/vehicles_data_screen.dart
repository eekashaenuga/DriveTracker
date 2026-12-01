import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_controller.dart';
import '../../../app/router/app_navigation.dart';
import '../../../app/theme/dt_category_colors.dart';
import '../../../app/theme/dt_tokens.dart';
import '../../../core/feedback/feedback_launcher.dart';
import '../../../core/product_identity.dart';
import '../../data_safety/data/app_meta_repository.dart';
import '../../data_safety/domain/data_safety_service.dart';
import '../../data_safety/presentation/restore_backup_flow.dart';
import '../../vehicles/domain/vehicle.dart';

/// Vehicles, backup, reports and settings in one place (`More.dc.html`).
class VehiclesDataScreen extends StatefulWidget {
  const VehiclesDataScreen({
    this.feedbackLauncher = const FeedbackLauncher(),
    super.key,
  });

  final FeedbackLauncher feedbackLauncher;

  @override
  State<VehiclesDataScreen> createState() => _VehiclesDataScreenState();
}

class _VehiclesDataScreenState extends State<VehiclesDataScreen> {
  Future<BackupStatus>? _status;
  int? _statusRevision;
  String? _busy;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriveTrackerController>();
    if (_status == null || _statusRevision != controller.dataRevision) {
      _statusRevision = controller.dataRevision;
      _status = controller.backupStatus();
    }
    final selected = controller.selectedVehicle;

    return Scaffold(
      appBar: AppBar(title: const Text('Vehicles & data')),
      body: SafeArea(
        top: false,
        child: ListView(
          key: const Key('vehiclesDataList'),
          padding: const EdgeInsets.fromLTRB(
            DTSpacing.lg + DTSpacing.xs,
            0,
            DTSpacing.lg + DTSpacing.xs,
            DTSpacing.xxxl,
          ),
          children: [
            _VehicleCards(
              vehicles: controller.activeVehicles,
              selectedId: selected?.id,
              onSwitch: (vehicle) => controller.selectVehicle(vehicle.id),
              onAdd: () => AppNavigation.openAddVehicle(context),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('vehiclesDataManageVehicles'),
                onPressed: () => AppNavigation.openVehicles(context),
                child: const Text('Manage vehicles'),
              ),
            ),
            const SizedBox(height: DTSpacing.xs),
            FutureBuilder<BackupStatus>(
              future: _status,
              builder: (context, snapshot) => _BackupCard(
                status: snapshot.data,
                now: controller.currentTime,
                busy: _busy,
                onBackup: _backUp,
                onRestore: _restore,
              ),
            ),
            const SizedBox(height: DTSpacing.md),
            _LinkCard(
              key: const Key('moreReportsTile'),
              icon: Icons.description_outlined,
              tone: DTCategoryColors.of(context).fuel,
              title: 'Reports',
              subtitle: 'PDF or Excel for a vehicle and period',
              onTap: () => AppNavigation.openReports(context),
            ),
            const SizedBox(height: DTSpacing.md),
            _RowsCard(
              rows: [
                _RowData(
                  key: const Key('vehiclesDataUnitsRow'),
                  title: 'Units & currency',
                  value: selected == null ? null : _unitsLabel(selected),
                  onTap: () => AppNavigation.openVehicleUnits(context),
                ),
                _RowData(
                  key: const Key('vehiclesDataNotificationsRow'),
                  title: 'Notifications',
                  value: controller.notificationHealthShortLabel,
                  valueIsGood:
                      controller.notificationHealthShortLabel == 'Working',
                  onTap: () => AppNavigation.openSettings(context),
                ),
                _RowData(
                  key: const Key('vehiclesDataAppearanceRow'),
                  title: 'Appearance',
                  value: switch (controller.themeMode) {
                    ThemeMode.system => 'System',
                    ThemeMode.light => 'Light',
                    ThemeMode.dark => 'Dark',
                  },
                  onTap: () => AppNavigation.openSettings(context),
                ),
                _RowData(
                  key: const Key('moreFuelCalculatorTile'),
                  title: 'Fuel calculator',
                  onTap: () => AppNavigation.openFuelCalculator(context),
                ),
                _RowData(
                  key: const Key('moreDataStorageTile'),
                  title: 'Data & storage',
                  value: 'Undo restore, CSV, space used',
                  onTap: () => AppNavigation.openDataStorage(context),
                ),
                _RowData(
                  key: const Key('vehiclesDataFeedbackRow'),
                  title: 'Send feedback',
                  value: 'Opens email · nothing tracked',
                  onTap: _sendFeedback,
                ),
              ],
            ),
            const SizedBox(height: DTSpacing.lg),
            Text(
              '${ProductIdentity.name} ${ProductIdentity.shortVersion} · '
              'All data on this device\nNo account · No internet permission',
              key: const Key('vehiclesDataFooter'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _unitsLabel(Vehicle vehicle) {
    final volume = switch (vehicle.volumeUnit) {
      VolumeUnit.litres => 'L',
      VolumeUnit.ukGallons => 'gal (UK)',
      VolumeUnit.usGallons => 'gal (US)',
      null => null,
    };
    final currency = vehicle.currencyCode == 'GBP' ? '£' : vehicle.currencyCode;
    return [
      vehicle.distanceUnit.shortLabel,
      ?volume,
      currency,
    ].join(' · ');
  }

  Future<void> _backUp() => _run('backup', () async {
    final result = await context
        .read<DriveTrackerController>()
        .createAndSaveBackup();
    if (!mounted) return;
    _snack(result.saved ? 'Backup saved.' : 'Backup cancelled.');
    setState(() => _status = null);
  });

  Future<void> _restore() => _run('restore', () async {
    final result = await runRestoreBackupFlow(context);
    if (!mounted) return;
    if (result == RestoreBackupFlowResult.cancelled) {
      _snack('Restore cancelled.');
      return;
    }
    if (result == RestoreBackupFlowResult.confirmationCancelled) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Restore complete. You can undo it from Data & storage.',
        ),
      ),
    );
    navigator.popUntil((route) => route.isFirst);
  });

  Future<void> _sendFeedback() async {
    final opened = await widget.feedbackLauncher.openEmailDraft();
    if (!opened && mounted) {
      _snack('No email app found on this device.');
    }
  }

  Future<void> _run(String action, Future<void> Function() operation) async {
    if (_busy != null) return;
    setState(() => _busy = action);
    try {
      await operation();
    } on DataSafetyException catch (error) {
      if (mounted) _snack(error.message);
    } catch (_) {
      if (mounted) _snack('Data operation failed. Your existing data was kept.');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _VehicleCards extends StatelessWidget {
  const _VehicleCards({
    required this.vehicles,
    required this.selectedId,
    required this.onSwitch,
    required this.onAdd,
  });

  final List<Vehicle> vehicles;
  final String? selectedId;
  final ValueChanged<Vehicle> onSwitch;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Two cards per row on a phone; one when space or text size is tight.
        final narrow =
            constraints.maxWidth < 300 ||
            MediaQuery.textScalerOf(context).scale(14) > 21;
        const addWidth = 56.0;
        final cardWidth = narrow
            ? constraints.maxWidth
            : (constraints.maxWidth - addWidth - DTSpacing.sm * 2) / 2;
        return Wrap(
          spacing: DTSpacing.sm,
          runSpacing: DTSpacing.sm,
          children: [
            for (final vehicle in vehicles)
              SizedBox(
                width: cardWidth,
                child: _VehicleCard(
                  vehicle: vehicle,
                  current: vehicle.id == selectedId,
                  onTap: vehicle.id == selectedId
                      ? null
                      : () => onSwitch(vehicle),
                ),
              ),
            Tooltip(
              message: 'Add vehicle',
              child: Semantics(
                button: true,
                label: 'Add vehicle',
                excludeSemantics: true,
                child: InkWell(
                  key: const Key('vehiclesDataAddVehicle'),
                  onTap: onAdd,
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    width: narrow ? constraints.maxWidth : addWidth,
                    constraints: const BoxConstraints(minHeight: 88),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: colors.outline),
                    ),
                    child: Icon(Icons.add_rounded, color: colors.primary),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    required this.vehicle,
    required this.current,
    required this.onTap,
  });

  final Vehicle vehicle;
  final bool current;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final details = [
      if ((vehicle.registration ?? '').trim().isNotEmpty) vehicle.registration!,
      vehicle.fuelType.label,
    ].join(' · ');
    return Semantics(
      button: onTap != null,
      selected: current,
      label:
          '${vehicle.name}, $details, ${current ? 'current vehicle' : 'switch to this vehicle'}',
      excludeSemantics: true,
      child: Material(
        key: Key('vehiclesDataVehicle_${vehicle.id}'),
        color: colors.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: current
              ? BorderSide(color: colors.primary, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsets.all(DTSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    vehicle.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    details,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: DTSpacing.xs),
                  Text(
                    current ? 'Current' : 'Switch',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: current ? colors.primary : colors.onSurfaceVariant,
                      fontWeight: current ? FontWeight.w600 : FontWeight.w400,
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

/// "Last backup N days ago · M records changed since", or the honest unknown.
class _BackupCard extends StatelessWidget {
  const _BackupCard({
    required this.status,
    required this.now,
    required this.busy,
    required this.onBackup,
    required this.onRestore,
  });

  final BackupStatus? status;
  final DateTime now;
  final String? busy;
  final VoidCallback onBackup;
  final VoidCallback onRestore;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final s = status;
    final (title, subtitle) = backupCardText(s, now);
    final tone = s?.hasBackup == true ? tones.fuel : tones.expense;
    return Material(
      key: const Key('vehiclesDataBackupCard'),
      color: colors.surfaceContainerLowest,
      borderRadius: DTRadii.cardRadius,
      child: Padding(
        padding: const EdgeInsets.all(DTSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              label: subtitle == null ? title : '$title. $subtitle',
              excludeSemantics: true,
              child: Row(
                children: [
                  _IconTile(icon: Icons.backup_outlined, tone: tone),
                  const SizedBox(width: DTSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          key: const Key('vehiclesDataBackupTitle'),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (subtitle != null)
                          Text(
                            subtitle,
                            key: const Key('vehiclesDataBackupSubtitle'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: DTSpacing.md),
            _PairedButtons(
              first: FilledButton(
                key: const Key('vehiclesDataBackupButton'),
                onPressed: busy == null ? onBackup : null,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                child: Text(busy == 'backup' ? 'Backing up…' : 'Back up now'),
              ),
              second: OutlinedButton(
                key: const Key('vehiclesDataRestoreButton'),
                onPressed: busy == null ? onRestore : null,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  side: BorderSide(color: colors.outline),
                ),
                child: const Text('Restore…'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Title and subtitle for the backup card. Unknown is never shown as zero.
(String, String?) backupCardText(BackupStatus? status, DateTime now) {
  if (status == null) return ('Checking backups…', null);
  final last = status.lastBackupAt;
  if (last == null) {
    return ('No backup made with this version yet', 'Back up to keep a copy off this phone');
  }
  final localLast = last.toLocal();
  final localNow = now.toLocal();
  final days = DateTime.utc(localNow.year, localNow.month, localNow.day)
      .difference(DateTime.utc(localLast.year, localLast.month, localLast.day))
      .inDays;
  final when = switch (days) {
    <= 0 => 'Last backup today',
    1 => 'Last backup yesterday',
    _ => 'Last backup $days days ago',
  };
  final changed = status.recordsChangedSinceBackup;
  final since = switch (changed) {
    null => null,
    0 => 'No records changed since',
    1 => '1 record changed since',
    _ => '$changed records changed since',
  };
  return (when, since);
}

/// Side by side on a phone; stacked when narrow or with large text.
class _PairedButtons extends StatelessWidget {
  const _PairedButtons({required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 280 ||
            MediaQuery.textScalerOf(context).scale(14) > 21;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: DTSpacing.sm), second],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: DTSpacing.sm),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({required this.icon, required this.tone});

  final IconData icon;
  final DTCategoryTone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: tone.container,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, size: 20, color: tone.accent),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({
    required this.icon,
    required this.tone,
    required this.title,
    required this.subtitle,
    required this.onTap,
    super.key,
  });

  final IconData icon;
  final DTCategoryTone tone;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      borderRadius: DTRadii.cardRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: DTRadii.cardRadius,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: DTSpacing.lg,
            vertical: DTSpacing.md,
          ),
          child: Row(
            children: [
              _IconTile(icon: icon, tone: tone),
              const SizedBox(width: DTSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _RowData {
  const _RowData({
    required this.key,
    required this.title,
    required this.onTap,
    this.value,
    this.valueIsGood = false,
  });

  final Key key;
  final String title;
  final String? value;
  final bool valueIsGood;
  final VoidCallback onTap;
}

class _RowsCard extends StatelessWidget {
  const _RowsCard({required this.rows});

  final List<_RowData> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      borderRadius: DTRadii.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: DTSpacing.lg,
                endIndent: DTSpacing.lg,
                color: colors.surfaceContainer,
              ),
            InkWell(
              key: rows[i].key,
              onTap: rows[i].onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DTSpacing.lg,
                    vertical: DTSpacing.sm,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: DTSpacing.md,
                    runSpacing: DTSpacing.xs,
                    children: [
                      Text(
                        rows[i].title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (rows[i].value != null)
                        Text(
                          rows[i].value!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: rows[i].valueIsGood
                                ? DTCategoryColors.of(context).fuel.accent
                                : colors.onSurfaceVariant,
                            fontWeight: rows[i].valueIsGood
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

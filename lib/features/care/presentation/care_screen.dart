import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_controller.dart';
import '../../../app/shell/shell_controller.dart';
import '../../../app/theme/dt_tokens.dart';
import '../../documents/presentation/documents_screen.dart';
import '../../maintenance/presentation/maintenance_screen.dart';
import '../../reminders/presentation/reminders_screen.dart';

/// The Care tab: Due · Documents · Maintenance.
///
/// Stage 1 hosts the existing Reminders, Documents and Maintenance screens;
/// Stage 4 restyles them. The tab itself keeps its stack and segment choice.
class CareScreen extends StatefulWidget {
  const CareScreen({super.key});

  @override
  State<CareScreen> createState() => _CareScreenState();
}

class _CareScreenState extends State<CareScreen> {

  @override
  Widget build(BuildContext context) {
    final shell = context.watch<ShellController>();
    final vehicle = context.select<DriveTrackerController, String?>(
      (c) => c.selectedVehicle?.name,
    );
    final segment = shell.careSegment;
    final theme = Theme.of(context);
    final scopedVehicle = shell.careVehicleId;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DTSpacing.lg + DTSpacing.xs,
                DTSpacing.lg + DTSpacing.xs,
                DTSpacing.lg + DTSpacing.xs,
                DTSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: DTSpacing.md,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Care',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (vehicle != null)
                        Text(
                          vehicle,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: DTSpacing.md),
                  _CareSegments(
                    selected: segment,
                    onChanged: shell.selectCareSegment,
                  ),
                ],
              ),
            ),
            Expanded(
              // Only the visible segment is built, so the hosted screens do
              // not reload in the background after every change.
              child: KeyedSubtree(
                key: ValueKey(segment),
                child: switch (segment) {
                  CareSegment.due => RemindersScreen(
                    key: ValueKey('careDue_${shell.careRequest}'),
                    initialVehicleId: scopedVehicle,
                    embedded: true,
                  ),
                  CareSegment.documents => DocumentsScreen(
                    key: ValueKey('careDocuments_$scopedVehicle'),
                    vehicleId: scopedVehicle,
                    embedded: true,
                  ),
                  CareSegment.maintenance => const MaintenanceScreen(
                    embedded: true,
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CareSegments extends StatelessWidget {
  const _CareSegments({required this.selected, required this.onChanged});

  final CareSegment selected;
  final ValueChanged<CareSegment> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: 'Care sections',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Padding(
          padding: const EdgeInsets.all(DTSpacing.xs),
          child: Row(
            children: [
              for (final segment in CareSegment.values)
                Expanded(
                  child: _SegmentButton(
                    key: Key('careSegment_${segment.name}'),
                    label: segment.label,
                    selected: segment == selected,
                    onTap: () => onChanged(segment),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? colors.surfaceContainerLowest : Colors.transparent,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DTSpacing.xs,
                  vertical: DTSpacing.xs,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? colors.onSurface
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

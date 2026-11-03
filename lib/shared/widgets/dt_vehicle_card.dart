import 'package:flutter/material.dart';

import '../../app/theme/dt_tokens.dart';
import '../../features/vehicles/domain/vehicle.dart';
import 'dt_category_icon.dart';
import 'dt_status_badge.dart';

class DTVehicleCard extends StatelessWidget {
  const DTVehicleCard({
    required this.vehicle,
    this.currentOdometerLabel,
    this.isSelected = false,
    this.onTap,
    this.trailing,
    super.key,
  });

  final Vehicle vehicle;
  final String? currentOdometerLabel;
  final bool isSelected;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Material(
      color: isSelected
          ? theme.colorScheme.secondaryContainer
          : theme.colorScheme.surfaceContainerLow,
      borderRadius: DTRadii.cardRadius,
      child: InkWell(
        onTap: onTap,
        borderRadius: DTRadii.cardRadius,
        child: Padding(
          padding: const EdgeInsets.all(DTSpacing.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stack =
                  constraints.maxWidth < 360 ||
                  MediaQuery.textScalerOf(context).scale(14) > 20;
              return Row(
                children: [
                  DTCategoryIcon(
                    icon: Icons.directions_car_rounded,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : DTAccents.odometer(context),
                  ),
                  const SizedBox(width: DTSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                vehicle.name,
                                maxLines: stack ? null : 1,
                                overflow: stack
                                    ? TextOverflow.clip
                                    : TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (isSelected && !stack) ...[
                              const SizedBox(width: DTSpacing.sm),
                              DTStatusBadge(
                                label: 'Selected',
                                color: theme.colorScheme.primary,
                                icon: Icons.check_circle_rounded,
                                compact: true,
                              ),
                            ],
                          ],
                        ),
                        if (isSelected && stack)
                          Padding(
                            padding: const EdgeInsets.only(top: DTSpacing.xs),
                            child: DTStatusBadge(
                              label: 'Selected',
                              color: theme.colorScheme.primary,
                              icon: Icons.check_circle_rounded,
                              compact: true,
                            ),
                          ),
                        const SizedBox(height: DTSpacing.xs),
                        Text(
                          vehicle.description,
                          maxLines: stack ? null : 1,
                          overflow: stack
                              ? TextOverflow.clip
                              : TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: DTSpacing.xs),
                        Text(
                          currentOdometerLabel ?? vehicle.registrationLabel,
                          maxLines: stack ? null : 1,
                          overflow: stack
                              ? TextOverflow.clip
                              : TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (trailing != null && stack)
                          Align(
                            alignment: Alignment.centerRight,
                            child: trailing!,
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null && !stack) ...[
                    const SizedBox(width: DTSpacing.sm),
                    trailing!,
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../app/app_controller.dart';
import '../../../app/router/app_navigation.dart';
import '../../../app/shell/shell_controller.dart';
import '../../../app/theme/dt_category_colors.dart';
import '../../../app/theme/dt_tokens.dart';
import '../../../core/utilities/economy_format.dart';
import '../../../core/utilities/formatters.dart';
import '../../../shared/widgets/dt_empty_state.dart';
import '../../../shared/widgets/dt_primary_button.dart';
import '../../daily_records/domain/daily_activity.dart';
import '../../daily_records/domain/fuel_economy_calculator.dart';
import '../../insights/presentation/insights_detail_screen.dart';
import '../../odometer/domain/odometer_entry.dart';
import '../../vehicles/domain/vehicle.dart';
import '../../vehicles/presentation/vehicle_selector_sheet.dart';
import '../domain/coming_up.dart';
import '../domain/vehicle_dashboard.dart';

/// Home (`docs/design/screens/Main.dc.html`) for the selected vehicle.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<DriveTrackerController>();
    final vehicle = controller.selectedVehicle;

    if (vehicle == null) {
      return Scaffold(
        body: SafeArea(
          child: DTEmptyState(
            icon: Icons.directions_car_filled_rounded,
            title: 'No active vehicle',
            body: 'Add another vehicle to continue tracking, or restore an archived one from Vehicles & data.',
            action: DTPrimaryButton(
              label: 'Add vehicle',
              icon: Icons.add_rounded,
              onPressed: () => AppNavigation.openAddVehicle(context),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          key: const Key('homeDashboardList'),
          padding: const EdgeInsets.fromLTRB(
            _gutter,
            DTSpacing.lg + DTSpacing.xs,
            _gutter,
            // Clear the add button.
            96,
          ),
          children: [
            _Header(vehicle: vehicle),
            const SizedBox(height: DTSpacing.lg),
            _Odometer(
              vehicle: vehicle,
              reading: controller.latestOdometerReading,
              now: controller.currentTime,
            ),
            const SizedBox(height: _gap),
            _ComingUpCard(
              vehicle: vehicle,
              items: controller.comingUp,
              now: controller.currentTime,
            ),
            const SizedBox(height: _gap),
            if (!controller.selectedVehicleHasRecords)
              const _FirstRecordCard()
            else ...[
              _StatCards(
                vehicle: vehicle,
                monthSpend: controller.monthSpend,
                economy: controller.economySummary,
                now: controller.currentTime,
              ),
              const SizedBox(height: _gap + DTSpacing.xs),
              _Recent(
                vehicle: vehicle,
                activities: controller.recentActivity.take(2).toList(),
                now: controller.currentTime,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

const _gutter = 20.0;
const _gap = 14.0;

ShellController? _shellOf(BuildContext context) {
  try {
    return Provider.of<ShellController>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final registration = (vehicle.registration ?? '').trim();
    return Row(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              button: true,
              label:
                  'Vehicle: ${vehicle.name}${registration.isEmpty ? '' : ', $registration'}. Switch vehicle',
              excludeSemantics: true,
              child: Material(
                key: const Key('selectedVehicleButton'),
                color: colors.surfaceContainerLowest,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => showVehicleSelectorSheet(context),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: tones.fuel.container,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.directions_car_outlined,
                              size: 18,
                              color: tones.fuel.accent,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  vehicle.name,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (registration.isNotEmpty)
                                  Text(
                                    registration,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: DTSpacing.sm),
                          Icon(
                            Icons.expand_more_rounded,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: DTSpacing.md),
        IconButton(
          key: const Key('homeVehiclesDataButton'),
          tooltip: 'Vehicles, data and settings',
          style: IconButton.styleFrom(
            backgroundColor: colors.surfaceContainerLowest,
            shape: const CircleBorder(),
            minimumSize: const Size.square(48),
          ),
          onPressed: () => AppNavigation.openVehiclesAndData(context),
          icon: Icon(Icons.settings_outlined, color: colors.onSurface),
        ),
      ],
    );
  }
}

class _Odometer extends StatelessWidget {
  const _Odometer({
    required this.vehicle,
    required this.reading,
    required this.now,
  });

  final Vehicle vehicle;
  final OdometerEntry? reading;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final unit = vehicle.distanceUnit;
    final r = reading;
    final source = r == null ? null : odometerSourceLine(r, now);
    final spoken = r == null
        ? 'No odometer reading yet'
        : 'Odometer ${DTFormatters.odometer(r.odometer, unit)}, $source';

    final value = Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: Column(
        key: const Key('homeOdometerPanel'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Odometer',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (r == null)
            Text(
              'No odometer reading yet',
              key: const Key('homeOdometerEmpty'),
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            )
          else ...[
            Text.rich(
              key: const Key('homeOdometerValue'),
              TextSpan(
                children: [
                  TextSpan(text: DTFormatters.wholeNumber(r.odometer)),
                  TextSpan(
                    text: ' ${unit.shortLabel}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
            Text(
              source!,
              key: const Key('homeOdometerSource'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
    final button = OutlinedButton(
      key: const Key('homeUpdateOdometerButton'),
      onPressed: () => AppNavigation.openUpdateOdometer(context),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: DTSpacing.lg),
        side: BorderSide(color: colors.outline),
        textStyle: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      child: Semantics(label: 'Update odometer', child: const Text('Update')),
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: DTSpacing.md,
      runSpacing: DTSpacing.sm,
      children: [value, button],
    );
  }
}

/// "From refuel · 2 days ago".
String odometerSourceLine(OdometerEntry reading, DateTime now) {
  final source = switch (reading.sourceType) {
    OdometerSourceType.refuel => 'From refuel',
    OdometerSourceType.service => 'From service',
    OdometerSourceType.expense => 'From expense',
    OdometerSourceType.income => 'From earnings',
    OdometerSourceType.manual => 'Manual reading',
    OdometerSourceType.other => 'Recorded',
  };
  return '$source · ${DTFormatters.daysAgo(reading.eventDateTime, now)}';
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.onTap, this.cardKey});

  final Widget child;
  final VoidCallback? onTap;
  final Key? cardKey;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: cardKey,
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      borderRadius: DTRadii.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: child,
        ),
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        ?action,
      ],
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({
    required this.label,
    required this.onPressed,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final String? semanticLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: DTSpacing.sm),
        textStyle: Theme.of(context).textTheme.labelLarge
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      child: Text(label, semanticsLabel: semanticLabel),
    );
  }
}

class _ComingUpCard extends StatelessWidget {
  const _ComingUpCard({
    required this.vehicle,
    required this.items,
    required this.now,
  });

  final Vehicle vehicle;
  final List<ComingUpItem> items;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _Card(
      cardKey: const Key('homeComingUpCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            title: 'Coming up',
            action: _LinkButton(
              key: const Key('homeComingUpSeeAll'),
              label: 'See all',
              semanticLabel: 'See all due items in Care',
              onPressed: () {
                final shell = _shellOf(context);
                if (shell != null) {
                  shell.openCare(segment: CareSegment.due);
                } else {
                  AppNavigation.openReminders(context, vehicleId: vehicle.id);
                }
              },
            ),
          ),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: DTSpacing.xs),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: DTSpacing.sm,
                children: [
                  Text(
                    'Nothing due — add your MOT, insurance or tax dates',
                    key: const Key('homeComingUpEmpty'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  _LinkButton(
                    key: const Key('homeComingUpAdd'),
                    label: 'Add',
                    semanticLabel: 'Add a document date',
                    onPressed: () => AppNavigation.openAddDocument(
                      context,
                      vehicleId: vehicle.id,
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < items.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.surfaceContainer),
              _ComingUpRow(item: items[i], vehicle: vehicle),
            ],
        ],
      ),
    );
  }
}

/// Texts for one Coming up row, shared by the widget and its semantics.
class ComingUpTexts {
  const ComingUpTexts({
    required this.detail,
    required this.spokenDetail,
    required this.value,
    required this.spokenValue,
  });

  final String detail;
  final String spokenDetail;
  final String? value;
  final String spokenValue;

  factory ComingUpTexts.of(ComingUpItem item, DistanceUnit unit) {
    String distance(int value) => DTFormatters.odometer(value, unit);
    String spokenDistance(int value) =>
        '${DTFormatters.wholeNumber(value)} ${unit == DistanceUnit.miles ? (value == 1 ? 'mile' : 'miles') : (value == 1 ? 'kilometre' : 'kilometres')}';
    String days(int n) => n == 1 ? '1 day' : '$n days';

    if (item.measure == ComingUpMeasure.undated) {
      return const ComingUpTexts(
        detail: 'No due date recorded',
        spokenDetail: 'no due date recorded',
        value: null,
        spokenValue: 'add a date',
      );
    }

    // Detail line.
    String detail;
    String spokenDetail;
    final date = item.dueDate;
    final mileage = item.dueMileage;
    if (item.source == ComingUpSource.maintenance) {
      if (mileage != null && date != null) {
        detail =
            'Due at ${distance(mileage)} or ${DTFormatters.dayMonthYear(date)}';
        spokenDetail =
            'due at ${spokenDistance(mileage)} or ${DTFormatters.spokenDate(date)}';
      } else if (mileage != null) {
        detail = 'Due at ${distance(mileage)}';
        spokenDetail = 'due at ${spokenDistance(mileage)}';
      } else {
        detail = 'Due ${DTFormatters.dayMonthYear(date!)}';
        spokenDetail = 'due ${DTFormatters.spokenDate(date)}';
      }
    } else {
      detail = DTFormatters.dayMonthYear(date!);
      spokenDetail = DTFormatters.spokenDate(date);
    }

    // Right-hand value.
    if (item.measure == ComingUpMeasure.mileage) {
      final left = item.distanceRemaining;
      if (left == null) {
        return ComingUpTexts(
          detail: detail,
          spokenDetail: spokenDetail,
          value: null,
          spokenValue: 'no current odometer reading',
        );
      }
      if (left < 0) {
        return ComingUpTexts(
          detail: detail,
          spokenDetail: spokenDetail,
          value: '${distance(-left)} over',
          spokenValue: '${spokenDistance(-left)} over',
        );
      }
      if (left == 0) {
        return ComingUpTexts(
          detail: detail,
          spokenDetail: spokenDetail,
          value: 'Due now',
          spokenValue: 'due now',
        );
      }
      return ComingUpTexts(
        detail: detail,
        spokenDetail: spokenDetail,
        value: distance(left),
        spokenValue: '${spokenDistance(left)} left',
      );
    }
    final n = item.daysRemaining ?? 0;
    if (n < 0) {
      final ago = -n;
      final expired = item.source == ComingUpSource.document && !item.isTax;
      return ComingUpTexts(
        detail: detail,
        spokenDetail: spokenDetail,
        value: expired ? 'Expired ${days(ago)} ago' : 'Overdue ${days(ago)}',
        spokenValue: expired
            ? 'expired ${days(ago)} ago'
            : 'overdue by ${days(ago)}',
      );
    }
    if (n == 0) {
      return ComingUpTexts(
        detail: detail,
        spokenDetail: spokenDetail,
        value: 'Today',
        spokenValue: 'due today',
      );
    }
    return ComingUpTexts(
      detail: detail,
      spokenDetail: spokenDetail,
      value: days(n),
      spokenValue: '${days(n)} left',
    );
  }

  /// One TalkBack sentence: "MOT expires 14 December 2026, 18 days left".
  String sentence(String title) {
    final joiner =
        spokenDetail.startsWith('due') || spokenDetail.startsWith('no ')
        ? ', '
        : ' ';
    return '$title$joiner$spokenDetail, $spokenValue';
  }
}

class _ComingUpRow extends StatelessWidget {
  const _ComingUpRow({required this.item, required this.vehicle});

  final ComingUpItem item;
  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final texts = ComingUpTexts.of(item, vehicle.distanceUnit);

    Widget? trailing;
    if (item.measure == ComingUpMeasure.undated) {
      trailing = _LinkButton(
        key: Key('homeComingUpAddDate_${item.recordId}'),
        label: 'Add date',
        semanticLabel: 'Add vehicle tax due date',
        onPressed: () async {
          final document = item.document;
          if (document != null) {
            await AppNavigation.openEditDocument(context, document);
          }
        },
      );
    } else if (texts.value != null) {
      trailing = _ValueLabel(item: item, text: texts.value!, tones: tones);
    }

    return Semantics(
      button: item.measure != ComingUpMeasure.undated,
      label: texts.sentence(item.title),
      excludeSemantics: item.measure != ComingUpMeasure.undated,
      child: InkWell(
        key: Key('homeComingUp_${item.source.name}_${item.recordId}'),
        onTap: () => item.source == ComingUpSource.document
            ? AppNavigation.openDocumentDetails(context, item.recordId)
            : AppNavigation.openMaintenanceItemDetails(context, item.recordId),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: DTSpacing.sm),
            child: _AdaptiveRow(
              leading: _Badge(badge: item.badge),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    texts.detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              trailing: trailing,
            ),
          ),
        ),
      ),
    );
  }
}

class _ValueLabel extends StatelessWidget {
  const _ValueLabel({
    required this.item,
    required this.text,
    required this.tones,
  });

  final ComingUpItem item;
  final String text;
  final DTCategoryColors tones;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      fontWeight: FontWeight.w700,
    );
    final key = Key('homeComingUpValue_${item.recordId}');
    if (item.isOverdue) {
      return _Pill(key: key, text: text, tone: tones.error, style: style);
    }
    if (item.measure == ComingUpMeasure.mileage &&
        item.distanceRemaining == 0) {
      return _Pill(key: key, text: text, tone: tones.expense, style: style);
    }
    if (item.measure == ComingUpMeasure.mileage) {
      return Text(
        text,
        key: key,
        textAlign: TextAlign.end,
        style: style?.copyWith(
          color: tones.service.accent,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    if ((item.daysRemaining ?? 0) <= 30) {
      return _Pill(key: key, text: text, tone: tones.expense, style: style);
    }
    return Text(
      text,
      key: key,
      textAlign: TextAlign.end,
      style: style?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.text,
    required this.tone,
    required this.style,
    super.key,
  });

  final String text;
  final DTCategoryTone tone;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tone.container,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: style?.copyWith(color: tone.accent),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.badge});

  final ComingUpBadge badge;

  @override
  Widget build(BuildContext context) {
    final tones = DTCategoryColors.of(context);
    final (tone, text, icon) = switch (badge) {
      ComingUpBadge.mot => (tones.expense, 'MOT', null),
      ComingUpBadge.tax => (tones.neutral, 'TAX', null),
      ComingUpBadge.insurance => (tones.earnings, 'INS', null),
      ComingUpBadge.maintenance => (tones.service, null, Icons.build_outlined),
      ComingUpBadge.document => (
        tones.neutral,
        null,
        Icons.description_outlined,
      ),
    };
    return ExcludeSemantics(
      child: Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: tone.container,
          borderRadius: BorderRadius.circular(12),
        ),
        child: text != null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    text,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: tone.accent,
                    ),
                  ),
                ),
              )
            : Icon(icon, size: 18, color: tone.accent),
      ),
    );
  }
}

class _StatCards extends StatelessWidget {
  const _StatCards({
    required this.vehicle,
    required this.monthSpend,
    required this.economy,
    required this.now,
  });

  final Vehicle vehicle;
  final MonthSpend? monthSpend;
  final FuelEconomySummary? economy;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final spend = _SpendCard(
      monthSpend:
          monthSpend ??
          MonthSpend(
            monthStart: DateTime(now.year, now.month),
            fuelMinor: 0,
            otherMinor: 0,
          ),
    );
    final fuel = _EconomyCard(vehicle: vehicle, summary: economy);
    return LayoutBuilder(
      builder: (context, constraints) {
        final stack =
            constraints.maxWidth < 320 ||
            MediaQuery.textScalerOf(context).scale(14) > 21;
        if (stack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [spend, const SizedBox(height: 12), fuel],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: spend),
              const SizedBox(width: 12),
              Expanded(child: fuel),
            ],
          ),
        );
      },
    );
  }
}

class _SpendCard extends StatelessWidget {
  const _SpendCard({required this.monthSpend});

  final MonthSpend monthSpend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final month = DTFormatters.monthName(monthSpend.monthStart.month);
    final total = DTFormatters.moneyMinor(monthSpend.totalMinor);
    final fuel = DTFormatters.moneyMinor(monthSpend.fuelMinor);
    final other = DTFormatters.moneyMinor(monthSpend.otherMinor);
    final fuelShare = monthSpend.totalMinor == 0
        ? 0
        : (monthSpend.fuelMinor * 1000 ~/ monthSpend.totalMinor);
    return Semantics(
      button: true,
      label:
          'Spent in $month: $total. Fuel $fuel, other $other. Opens cost insights',
      excludeSemantics: true,
      child: _Card(
        cardKey: const Key('homeMonthSpendMetric'),
        onTap: () => _openInsights(context, InsightDetailKind.costs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Spent · $month',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: DTSpacing.xs),
            Text(
              total,
              key: const Key('homeMonthSpendValue'),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: DTSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 6,
                child: ColoredBox(
                  color: colors.surfaceContainer,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (fuelShare > 0)
                        Expanded(
                          flex: fuelShare.toInt(),
                          child: ColoredBox(color: tones.fuel.accent),
                        ),
                      if (monthSpend.totalMinor > 0 && fuelShare < 1000)
                        Expanded(
                          flex: 1000 - fuelShare.toInt(),
                          child: ColoredBox(color: tones.expense.accent),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: DTSpacing.xs),
            Text(
              'Fuel $fuel · Other $other',
              key: const Key('homeMonthSpendSplit'),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

void _openInsights(BuildContext context, InsightDetailKind kind) {
  final shell = _shellOf(context);
  if (shell != null) shell.openInsights(kind);
}

/// The figure, delta and support line for the "Last full-to-full" card.
class EconomyCardTexts {
  const EconomyCardTexts({
    required this.value,
    required this.unit,
    required this.delta,
    required this.deltaIsBetter,
    required this.support,
  });

  /// `null` when there is no valid interval yet: no number is shown.
  final String? value;
  final String unit;
  final String? delta;
  final bool deltaIsBetter;
  final String support;

  factory EconomyCardTexts.of(Vehicle vehicle, FuelEconomySummary? summary) {
    final unit = EconomyFormat.unitOf(vehicle);
    final label = EconomyFormat.label(unit);
    if (summary == null) {
      return EconomyCardTexts(
        value: null,
        unit: label,
        delta: null,
        deltaIsBetter: false,
        support: 'Needs two full fills',
      );
    }
    final latest = summary.latest;
    String? delta;
    var better = false;
    final average = summary.averageUkMpg;
    // Only meaningful against at least two valid intervals.
    if (summary.intervalCount >= 2 && average != null) {
      final now = double.parse(EconomyFormat.number(latest.ukMpg, unit));
      final avg = double.parse(EconomyFormat.number(average, unit));
      final diff = now - avg;
      if (diff.abs() < 0.05) {
        delta = 'Same as your average';
      } else {
        delta =
            '${diff > 0 ? '▲' : '▼'} ${diff.abs().toStringAsFixed(1)} vs your average';
        better = EconomyFormat.higherIsBetter(unit) ? diff > 0 : diff < 0;
      }
    }
    final fills = summary.latestFillCount;
    return EconomyCardTexts(
      value: EconomyFormat.number(latest.ukMpg, unit),
      unit: label,
      delta: delta,
      deltaIsBetter: better,
      support:
          'From $fills fills, ${DTFormatters.odometer(latest.distance, vehicle.distanceUnit)}',
    );
  }
}

class _EconomyCard extends StatelessWidget {
  const _EconomyCard({required this.vehicle, required this.summary});

  final Vehicle vehicle;
  final FuelEconomySummary? summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final texts = EconomyCardTexts.of(vehicle, summary);
    final spokenUnit = EconomyFormat.spokenLabel(EconomyFormat.unitOf(vehicle));
    final spoken = texts.value == null
        ? 'Last full-to-full: needs two full fills. Opens fuel insights'
        : 'Last full-to-full ${texts.value} $spokenUnit. '
              '${texts.delta == null ? '' : '${texts.delta!.replaceAll('▲', 'Up').replaceAll('▼', 'Down')}. '}'
              '${texts.support}. Opens fuel insights';
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: _Card(
        cardKey: const Key('homeFuelEconomyMetric'),
        onTap: () => _openInsights(context, InsightDetailKind.fuel),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last full-to-full',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: DTSpacing.xs),
            if (texts.value == null)
              Text(
                texts.support,
                key: const Key('homeEconomyNeedsFills'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else ...[
              Text.rich(
                key: const Key('homeEconomyValue'),
                TextSpan(
                  children: [
                    TextSpan(text: texts.value),
                    TextSpan(
                      text: ' ${texts.unit}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (texts.delta != null) ...[
                const SizedBox(height: DTSpacing.xs),
                Text(
                  texts.delta!,
                  key: const Key('homeEconomyDelta'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: texts.deltaIsBetter
                        ? tones.fuel.accent
                        : colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              Text(
                texts.support,
                key: const Key('homeEconomySupport'),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent({
    required this.vehicle,
    required this.activities,
    required this.now,
  });

  final Vehicle vehicle;
  final List<DailyActivity> activities;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _CardHeader(
          title: 'Recent',
          action: _LinkButton(
            key: const Key('homeViewAllHistoryButton'),
            label: 'History',
            semanticLabel: 'Open History',
            onPressed: () {
              final shell = _shellOf(context);
              if (shell != null) {
                shell.openHistory();
              } else {
                AppNavigation.openHistory(context);
              }
            },
          ),
        ),
        Column(
          key: const Key('homeRecentActivityList'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < activities.length; i++) ...[
              if (i > 0) Divider(height: 1, color: colors.surfaceContainerHigh),
              _RecentRow(
                activity: activities[i],
                unit: vehicle.distanceUnit,
                now: now,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _RecentRow extends StatelessWidget {
  const _RecentRow({
    required this.activity,
    required this.unit,
    required this.now,
  });

  final DailyActivity activity;
  final DistanceUnit unit;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tones = DTCategoryColors.of(context);
    final (tone, icon) = switch (activity.type) {
      DailyActivityType.refuel => (
        tones.fuel,
        Icons.local_gas_station_outlined,
      ),
      DailyActivityType.expense => (tones.expense, Icons.receipt_long_outlined),
      DailyActivityType.service => (tones.service, Icons.build_outlined),
      DailyActivityType.income => (tones.earnings, Icons.attach_money_rounded),
      DailyActivityType.odometer ||
      DailyActivityType.all => (tones.neutral, Icons.speed_rounded),
    };
    final (title, detail) = recentTexts(activity, now);
    final income = activity.type == DailyActivityType.income;
    final amount = activity.amountMinor == null
        ? (activity.odometer == null
              ? null
              : DTFormatters.odometer(activity.odometer, unit))
        : '${income ? '+' : ''}${DTFormatters.moneyMinor(activity.amountMinor)}';
    return Semantics(
      button: true,
      label: [
        title,
        detail,
        if (amount != null) income ? 'earned ${amount.substring(1)}' : amount,
      ].join(', '),
      excludeSemantics: true,
      child: InkWell(
        key: Key('homeActivity_${activity.type.name}_${activity.recordId}'),
        onTap: () => AppNavigation.openRecordDetails(
          context,
          activity.type,
          activity.recordId,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: DTSpacing.sm),
            child: _AdaptiveRow(
              leading: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: tone.container,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 18, color: tone.accent),
              ),
              body: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              trailing: amount == null
                  ? null
                  : Text(
                      amount,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: income ? tones.fuel.accent : colors.onSurface,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Title and detail for a Recent row: "Refuel · Full" / "Tesco Extra · 24 Nov".
(String, String) recentTexts(DailyActivity activity, DateTime now) {
  final date = DTFormatters.activityDateTime(activity.eventDateTime, now: now);
  final parts = activity.subtitle
      .split(' / ')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .toList();
  var title = activity.title;
  if (activity.type == DailyActivityType.refuel) {
    if (parts.remove('Full tank')) title = 'Refuel · Full';
    if (parts.remove('Partial fill')) title = 'Refuel · Partial';
  }
  return (title, [...parts, date].join(' · '));
}

/// Leading tile, text and a right-hand value. With large text the value moves
/// under the text so neither is squeezed or cut off.
class _AdaptiveRow extends StatelessWidget {
  const _AdaptiveRow({
    required this.leading,
    required this.body,
    required this.trailing,
  });

  final Widget leading;
  final Widget body;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 21;
    final value = trailing;
    return Row(
      children: [
        leading,
        const SizedBox(width: DTSpacing.md),
        Expanded(
          child: large && value != null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    body,
                    const SizedBox(height: DTSpacing.xs),
                    value,
                  ],
                )
              : body,
        ),
        if (!large && value != null) ...[
          const SizedBox(width: DTSpacing.sm),
          _Trailing(child: value),
        ],
      ],
    );
  }
}

/// Right-hand value of a row: right-aligned, at most ~45% of the row so the
/// title keeps room; long values wrap instead of being cut off.
class _Trailing extends StatelessWidget {
  const _Trailing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width * 0.42),
      child: Align(
        alignment: Alignment.centerRight,
        widthFactor: 1,
        child: child,
      ),
    );
  }
}

class _FirstRecordCard extends StatelessWidget {
  const _FirstRecordCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tones = DTCategoryColors.of(context);
    return _Card(
      cardKey: const Key('homeFirstRecordCard'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tones.fuel.container,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.local_gas_station_outlined,
                  size: 20,
                  color: tones.fuel.accent,
                ),
              ),
              const SizedBox(width: DTSpacing.md),
              Expanded(
                child: Text(
                  'Add your first refuel to start tracking costs and economy',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: DTSpacing.md),
          FilledButton.icon(
            key: const Key('homeFirstRefuelButton'),
            onPressed: () => AppNavigation.openRefuel(context),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Refuel'),
          ),
        ],
      ),
    );
  }
}

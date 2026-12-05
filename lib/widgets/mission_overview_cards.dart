import 'package:pastor_report/widgets/statistic_card.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/icon_pattern_card.dart';

class MissionScopeSelector<T> extends StatelessWidget {
  const MissionScopeSelector({
    super.key,
    required this.segments,
    required this.selected,
    required this.onSelectionChanged,
  });
  final List<ButtonSegment<T>> segments;
  final Set<T> selected;
  final ValueChanged<Set<T>> onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final segment in segments)
          Tooltip(
            message: segment.tooltip ?? '',
            child: ChoiceChip(
              avatar: segment.icon,
              label: segment.label ?? const SizedBox.shrink(),
              selected: selected.contains(segment.value),
              onSelected: segment.enabled
                  ? (_) => onSelectionChanged({segment.value})
                  : null,
              showCheckmark: false,
              selectedColor: colors.primary.withAlpha(28),
              backgroundColor: colors.surface.withAlpha(120),
              side: BorderSide(
                color: colors.primary.withAlpha(
                  selected.contains(segment.value) ? 120 : 30,
                ),
              ),
              labelStyle: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: colors.onSurface),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
      ],
    );
  }
}

class MissionOverviewScopePanel extends StatelessWidget {
  const MissionOverviewScopePanel({
    super.key,
    required this.scopeSelector,
    required this.periodSelector,
    this.missionSelector,
    this.locationSelector,
  });
  final Widget scopeSelector;
  final Widget periodSelector;
  final Widget? missionSelector;
  final Widget? locationSelector;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: iconPatternCardDecoration(context, icon: Icons.tune_rounded),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Overview scope',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Choose an area and reporting month.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (missionSelector != null) ...[
            missionSelector!,
            const SizedBox(height: 16),
          ],
          scopeSelector,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Divider(
              height: 1,
              color: theme.colorScheme.primary.withAlpha(24),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              final wide =
                  constraints.maxWidth >= 700 &&
                  MediaQuery.textScalerOf(context).scale(14) < 20;
              if (wide && locationSelector != null) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: periodSelector),
                    const SizedBox(width: 20),
                    Expanded(child: locationSelector!),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  periodSelector,
                  if (locationSelector != null) ...[
                    const SizedBox(height: 16),
                    locationSelector!,
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class MissionPeriodSelector extends StatelessWidget {
  const MissionPeriodSelector({
    super.key,
    required this.month,
    required this.onPrevious,
    required this.onNext,
  });
  final DateTime month;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface.withAlpha(120),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.primary.withAlpha(24)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reporting month',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('MMMM yyyy').format(month),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'Previous month',
            onPressed: onPrevious,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          IconButton(
            tooltip: 'Next month',
            onPressed: onNext,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class MissionCollectionSummary extends StatelessWidget {
  const MissionCollectionSummary({
    super.key,
    required this.amount,
    required this.period,
  });
  final double amount;
  final String period;

  @override
  Widget build(BuildContext context) => StatisticCard(
    label: 'Total collection',
    value: 'RM ${NumberFormat('#,##0.00').format(amount)}',
    supportingText: 'Year to date · $period',
    icon: Icons.account_balance_wallet_outlined,
    accent: const Color(0xFF428F82),
    valueFontSize: 22,
    cornerIconPattern: true,
  );
}

class MissionReportingCoverage extends StatelessWidget {
  const MissionReportingCoverage({
    super.key,
    required this.reported,
    required this.total,
  });
  final int reported;
  final int total;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ratio = total > 0 ? reported / total : 0.0;
    final percent = (ratio * 100).toInt();
    final accent = percent >= 80 ? const Color(0xFF428F82) : colors.primary;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: navigationCardDecoration(
        context,
      ).copyWith(boxShadow: const []),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Reporting coverage',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$reported / $total churches',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 6,
              color: accent,
              backgroundColor: colors.primary.withAlpha(18),
              semanticsLabel: '$reported of $total churches reported',
            ),
          ),
          const SizedBox(height: 8),
          Text(
            total > 0 ? '$percent% reported' : 'No churches in this view',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

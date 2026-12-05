import 'package:flutter/material.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/icon_pattern_card.dart';

Color _statisticAccent(BuildContext context, Color color) =>
    HSLColor.fromColor(color)
        .withSaturation(0.35)
        .withLightness(
          Theme.of(context).brightness == Brightness.dark ? 0.72 : 0.42,
        )
        .toColor();

/// Shared statistic presentation for dashboards, reports, and management pages.
class StatisticCard extends StatelessWidget {
  const StatisticCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.accent,
    this.supportingText,
    this.valueFontSize = 32,
    this.compact = false,
    this.progress,
    this.cornerIconPattern = false,
  });
  final String label;
  final String value;
  final IconData icon;
  final Color accent;
  final String? supportingText;
  final double valueFontSize;
  final bool compact;
  final double? progress;
  final bool cornerIconPattern;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _statisticAccent(context, accent);
    return Semantics(
      label:
          '$label: $value${supportingText == null ? '' : ', $supportingText'}',
      child: ExcludeSemantics(
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: cornerIconPattern
              ? iconPatternCardDecoration(context, icon: icon, accent: accent)
              : navigationCardDecoration(context).copyWith(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: color.withAlpha(55)),
                  boxShadow: const [],
                ),
          child: Stack(
            children: [
              if (!cornerIconPattern)
                Positioned(
                  right: -18,
                  bottom: -26,
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: color.withAlpha(24), width: 12),
                    ),
                  ),
                ),
              if (!cornerIconPattern)
                Positioned(
                  top: 18,
                  bottom: 18,
                  left: 0,
                  child: Container(
                    width: 3,
                    decoration: BoxDecoration(
                      color: color.withAlpha(160),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.all(compact ? 10 : 14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(icon, color: color, size: compact ? 14 : 16),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            label,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: compact ? 6 : 10),
                    Text(
                      value,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontSize: valueFontSize,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -1,
                        height: 1.05,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (supportingText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        supportingText!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                    if (progress != null) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0.0, 1.0),
                          minHeight: 3,
                          color: color,
                          backgroundColor: color.withAlpha(20),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

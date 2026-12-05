import 'package:pastor_report/widgets/icon_pattern_card.dart';
export 'package:pastor_report/widgets/statistic_card.dart';
import 'package:flutter/material.dart';

Color _accent(BuildContext context, Color color) => HSLColor.fromColor(color)
    .withSaturation(0.35)
    .withLightness(
      Theme.of(context).brightness == Brightness.dark ? 0.72 : 0.42,
    )
    .toColor();

/// Compact, left-aligned tools give labels and descriptions room to breathe.
class AdminToolTile extends StatelessWidget {
  const AdminToolTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.accent,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _accent(context, accent);
    final radius = BorderRadius.circular(18);
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: iconPatternCardDecoration(
          context,
          icon: icon,
          accent: accent,
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          hoverColor: color.withAlpha(20),
          focusColor: color.withAlpha(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: color.withAlpha(24),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          subtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: theme.colorScheme.onSurfaceVariant.withAlpha(150),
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

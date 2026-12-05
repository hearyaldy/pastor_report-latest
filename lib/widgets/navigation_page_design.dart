import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

/// Inner page scaffolds need clearance for the outer, overlaid bottom bar.
Widget? navigationActionInset(BuildContext context, Widget? action) {
  if (action == null) return null;
  return Padding(
    padding: EdgeInsets.only(
      bottom: MediaQuery.sizeOf(context).width > 1024
          ? 0
          : 80 + MediaQuery.viewPaddingOf(context).bottom,
    ),
    child: action,
  );
}

/// The same translucent surface used by the dashboard, shared by its siblings.
BoxDecoration navigationCardDecoration(BuildContext context, {Color? accent}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final tint = accent ?? Theme.of(context).colorScheme.primary;
  final base = dark ? const Color(0xFF17333F) : const Color(0xFFE8F0F2);
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        Color.alphaBlend(tint.withAlpha(dark ? 65 : 72), base).withAlpha(215),
        Color.alphaBlend(tint.withAlpha(dark ? 24 : 30), base).withAlpha(190),
      ],
    ),
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: tint.withAlpha(dark ? 90 : 65)),
    boxShadow: [
      BoxShadow(
        color: tint.withAlpha(16),
        blurRadius: 18,
        offset: const Offset(0, 5),
      ),
    ],
  );
}

/// Covers the entire viewport, including the app bar and desktop gutters.
class NavigationPageSurface extends StatelessWidget {
  const NavigationPageSurface({
    super.key,
    required this.pattern,
    required this.child,
  });
  final LineBackgroundPattern pattern;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return LineThemeBackground(
      emphasized: true,
      pattern: pattern,
      child: Theme(
        data: theme.copyWith(
          scaffoldBackgroundColor: Colors.transparent,
          appBarTheme: theme.appBarTheme.copyWith(
            backgroundColor: Colors.transparent,
            foregroundColor: colors.onSurface,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            titleTextStyle: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            iconTheme: IconThemeData(color: colors.onSurface),
          ),
          cardTheme: theme.cardTheme.copyWith(
            color: Color.alphaBlend(
              colors.primary.withAlpha(12),
              colors.surface,
            ).withAlpha(225),
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: colors.primary.withAlpha(38)),
            ),
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Equal-width cards with equal heights within each row. Content determines
/// height, so large text and long labels do not depend on fixed aspect ratios.
class ResponsiveCardGrid extends StatelessWidget {
  const ResponsiveCardGrid({
    super.key,
    required this.children,
    this.minCardWidth = 220,
    this.maxColumns = 4,
    this.spacing = 12,
  });
  final List<Widget> children;
  final double minCardWidth;
  final int maxColumns;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final columns =
            ((constraints.maxWidth + spacing) /
                    (minCardWidth * math.max(1, scale) + spacing))
                .floor()
                .clamp(1, math.min(maxColumns, math.max(1, children.length)))
                .toInt();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var start = 0; start < children.length; start += columns) ...[
              if (start > 0) SizedBox(height: spacing),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < columns; column++) ...[
                      if (column > 0) SizedBox(width: spacing),
                      Expanded(
                        child: start + column < children.length
                            ? children[start + column]
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// An intrinsic-height header avoids clipping at larger accessibility sizes.
class NavigationPageHeader extends StatelessWidget {
  const NavigationPageHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.details,
    this.actions = const [],
    this.onBack,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? details;
  final List<Widget> actions;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (onBack != null) ...[
                    IconButton(
                      onPressed: onBack,
                      icon: const Icon(Icons.arrow_back),
                      style: IconButton.styleFrom(
                        backgroundColor: theme.colorScheme.surface.withAlpha(
                          150,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: navigationCardDecoration(context),
                    child: Icon(
                      icon,
                      color: theme.colorScheme.primary,
                      size: 28,
                    ),
                  ),
                  const Spacer(),
                  ...actions,
                ],
              ),
              const SizedBox(height: 20),
              Text(
                title,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
              if (details != null) ...[const SizedBox(height: 10), details!],
            ],
          ),
        ),
      ),
    );
  }
}

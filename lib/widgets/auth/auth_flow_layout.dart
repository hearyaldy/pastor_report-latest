import 'package:flutter/material.dart';
import 'package:pastor_report/utils/constants.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

/// Shared, responsive presentation for sign-in and account setup.
class AuthFlowLayout extends StatelessWidget {
  const AuthFlowLayout({
    super.key,
    required this.title,
    required this.subtitle,
    required this.child,
    this.showCard = true,
    this.backgroundPattern = LineBackgroundPattern.standard,
    this.showLogoWatermark = false,
  });

  final String title;
  final String subtitle;
  final Widget child;
  final bool showCard;
  final LineBackgroundPattern backgroundPattern;
  final bool showLogoWatermark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: LineThemeBackground(
        pattern: backgroundPattern,
        child: Stack(
          children: [
            if (showLogoWatermark)
              Positioned(
                right: -70,
                bottom: -70,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: dark ? 0.08 : 0.06,
                    child: Image.asset(
                      'assets/icon/app_icon.png',
                      width: 320,
                      height: 320,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 960;
                  return SingleChildScrollView(
                    padding: EdgeInsets.all(wide ? 40 : 20),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: (constraints.maxHeight - (wide ? 80 : 40))
                            .clamp(0.0, double.infinity),
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: wide ? 1100 : 560,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (wide) ...[
                                const Expanded(child: _WelcomePanel()),
                                const SizedBox(width: 64),
                              ],
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (!wide) ...[
                                      const _Brand(),
                                      const SizedBox(height: 24),
                                    ],
                                    Container(
                                      padding: showCard
                                          ? EdgeInsets.all(wide ? 32 : 24)
                                          : EdgeInsets.zero,
                                      decoration: showCard
                                          ? BoxDecoration(
                                              color: colors.surface,
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                              border: Border.all(
                                                color: colors.outlineVariant,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withAlpha(
                                                    8,
                                                  ),
                                                  blurRadius: 32,
                                                  offset: const Offset(0, 12),
                                                ),
                                              ],
                                            )
                                          : null,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            title,
                                            style: theme
                                                .textTheme
                                                .headlineMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            subtitle,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                  height: 1.6,
                                                ),
                                          ),
                                          const SizedBox(height: 28),
                                          child,
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 24),
                                    Text(
                                      'PastorPro · Digital Ministry Platform',
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.asset(
            'assets/icon/app_icon.png',
            width: 48,
            height: 48,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          AppConstants.appName,
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
        ),
      ],
    );
  }
}

class _WelcomePanel extends StatelessWidget {
  const _WelcomePanel();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const _Brand(),
          const SizedBox(height: 48),
          Text(
            'More time for\nwhat matters.',
            style: theme.textTheme.displaySmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
              height: 1.2,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'A shared space for your ministry, your reports, and the people you serve.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 32),
          const Divider(),
          const SizedBox(height: 20),
          Text(
            'CONNECTED IN SERVICE',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              letterSpacing: 2,
            ),
          ),
        ],
      ),
    );
  }
}

class AuthInfoBox extends StatelessWidget {
  const AuthInfoBox({
    super.key,
    required this.icon,
    required this.message,
    this.showBackground = true,
  });
  final IconData icon;
  final String message;
  final bool showBackground;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: showBackground ? const EdgeInsets.all(16) : EdgeInsets.zero,
      decoration: showBackground
          ? BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                height: 1.6,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

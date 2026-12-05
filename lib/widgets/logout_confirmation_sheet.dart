import 'package:flutter/material.dart';

Future<bool?> showLogoutConfirmationSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) =>
        const _LogoutSheetBackground(child: _LogoutConfirmationSheet()),
  );
}

/// A separate edge pattern gives the sign-out sheet its own visual identity.
class _LogoutSheetBackground extends StatelessWidget {
  const _LogoutSheetBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? const [Color(0xFF142B35), Color(0xFF10241F)]
              : const [Color(0xFFDCE8EF), Color(0xFFD5E5DC)],
        ),
      ),
      child: CustomPaint(
        painter: _LogoutSheetPattern(
          color: theme.colorScheme.primary.withAlpha(dark ? 60 : 38),
        ),
        child: child,
      ),
    );
  }
}

class _LogoutSheetPattern extends CustomPainter {
  const _LogoutSheetPattern({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()..color = color.withValues(alpha: color.a * 0.3);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    // Stepped diagonal ribbons occupy the upper-right edge.
    for (var index = 0; index < 4; index++) {
      final inset = index * 22.0;
      final ribbon = Path()
        ..moveTo(size.width - 148 + inset, -20)
        ..lineTo(size.width - 64 + inset, 68)
        ..quadraticBezierTo(
          size.width - 52 + inset,
          80,
          size.width - 40 + inset,
          68,
        )
        ..lineTo(size.width + 24, 8 + inset);
      canvas.drawPath(ribbon, stroke);
    }

    // A broad, soft wave anchors the opposite corner.
    final wave = Path()
      ..moveTo(-20, size.height - 100)
      ..cubicTo(
        size.width * 0.2,
        size.height - 128,
        size.width * 0.24,
        size.height - 12,
        size.width * 0.58,
        size.height + 20,
      );
    final waveFill = Path.from(wave)
      ..lineTo(-20, size.height + 20)
      ..close();
    canvas.drawPath(waveFill, fill);
    canvas.drawPath(wave, stroke);

    final diamond = Path()
      ..moveTo(size.width - 58, 105)
      ..lineTo(size.width - 44, 125)
      ..lineTo(size.width - 58, 145)
      ..lineTo(size.width - 72, 125)
      ..close();
    canvas.drawPath(diamond, fill);
    canvas.drawPath(diamond, stroke);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LogoutSheetPattern oldDelegate) =>
      color != oldDelegate.color;
}

class _LogoutConfirmationSheet extends StatelessWidget {
  const _LogoutConfirmationSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.onSurfaceVariant.withAlpha(100),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(32),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(
                  Icons.logout_rounded,
                  color: colors.primary,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Sign out of PastorPro?',
              style: theme.textTheme.headlineSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'You can sign in again whenever you’re ready to continue.',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.6,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 28),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sign out'),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Stay signed in'),
            ),
          ],
        ),
      ),
    );
  }
}

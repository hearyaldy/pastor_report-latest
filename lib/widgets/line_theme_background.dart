import 'package:flutter/material.dart';

/// Shared soft palette and line accents for account screens and headers.
class LineThemeBackground extends StatelessWidget {
  const LineThemeBackground({
    super.key,
    required this.child,
    this.emphasized = false,
  });
  final Widget child;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: emphasized
              ? dark
                    ? const [
                        Color(0xFF081622),
                        Color(0xFF102431),
                        Color(0xFF102622),
                      ]
                    : const [
                        Color(0xFFBFD0E0),
                        Color(0xFFD5DEDC),
                        Color(0xFFC1D6D1),
                      ]
              : dark
              ? const [Color(0xFF0C1D2B), Color(0xFF132B38), Color(0xFF142522)]
              : const [Color(0xFFE7F0FA), Color(0xFFFCF5EA), Color(0xFFE7F2EE)],
        ),
      ),
      child: CustomPaint(
        painter: _BackgroundLines(
          color: theme.colorScheme.primary.withAlpha(
            emphasized ? (dark ? 90 : 64) : (dark ? 28 : 18),
          ),
          emphasized: emphasized,
        ),
        child: child,
      ),
    );
  }
}

/// Quiet line accents stay at the edges, leaving the form clear.
class _BackgroundLines extends CustomPainter {
  const _BackgroundLines({required this.color, required this.emphasized});
  final Color color;
  final bool emphasized;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = emphasized ? 1.5 : 1;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    if (emphasized) {
      final radius = size.shortestSide * 0.58;
      final center = Offset(size.width * 0.93, size.height * 0.48);
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: 0.05),
      );
      canvas.drawCircle(center, radius, paint);
      canvas.drawCircle(center, radius * 0.75, paint);
      canvas.save();
      canvas.translate(size.width * 0.69, size.height * 0.26);
      canvas.rotate(0.35);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 52, height: 52),
          const Radius.circular(14),
        ),
        paint,
      );
      canvas.restore();
    }
    for (var index = 0; index < 4; index++) {
      final offset = index * 30.0;
      final top = Path()
        ..moveTo(size.width * 0.55 + offset, -40)
        ..cubicTo(
          size.width * 0.65 + offset,
          size.height * 0.18,
          size.width * 0.95 + offset,
          size.height * 0.08,
          size.width + 40,
          size.height * 0.38 + offset,
        );
      final bottom = Path()
        ..moveTo(-40, size.height * 0.64 + offset)
        ..cubicTo(
          size.width * 0.22,
          size.height * 0.75 + offset,
          size.width * 0.08,
          size.height * 0.95 + offset,
          size.width * 0.48,
          size.height + 40 + offset,
        );
      canvas.drawPath(top, paint);
      canvas.drawPath(bottom, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BackgroundLines oldDelegate) =>
      color != oldDelegate.color || emphasized != oldDelegate.emphasized;
}

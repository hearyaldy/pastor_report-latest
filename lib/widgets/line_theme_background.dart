import 'package:flutter/material.dart';

enum LineBackgroundPattern { standard, signIn, mission, admin, profile, ledger }

/// Shared soft palette and line accents for account screens and headers.
class LineThemeBackground extends StatelessWidget {
  const LineThemeBackground({
    super.key,
    required this.child,
    this.emphasized = false,
    this.pattern = LineBackgroundPattern.standard,
  });
  final Widget child;
  final bool emphasized;
  final LineBackgroundPattern pattern;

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
        painter: pattern == LineBackgroundPattern.signIn
            ? _SignInLines(
                color: theme.colorScheme.primary.withAlpha(dark ? 55 : 34),
              )
            : pattern != LineBackgroundPattern.standard
            ? _NavigationLines(
                pattern: pattern,
                color: theme.colorScheme.primary.withAlpha(dark ? 65 : 46),
              )
            : _BackgroundLines(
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

class _NavigationLines extends CustomPainter {
  const _NavigationLines({required this.pattern, required this.color});
  final LineBackgroundPattern pattern;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final fill = Paint()..color = color.withValues(alpha: color.a * 0.22);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final unit = size.shortestSide;
    switch (pattern) {
      case LineBackgroundPattern.mission:
        for (var i = 0; i < 5; i++) {
          final inset = i * 23.0;
          canvas.drawPath(
            Path()
              ..moveTo(size.width * 0.6 + inset, -30)
              ..cubicTo(
                size.width * 0.4 + inset,
                size.height * 0.22,
                size.width + inset,
                size.height * 0.18,
                size.width + 30,
                size.height * 0.52 + inset,
              ),
            stroke,
          );
        }
        final nodes = [
          Offset(-10, size.height * 0.64),
          Offset(unit * 0.12, size.height * 0.76),
          Offset(unit * 0.06, size.height * 0.91),
        ];
        canvas.drawPath(Path()..addPolygon(nodes, false), stroke);
        for (final node in nodes) {
          canvas.drawCircle(node, 7, fill);
          canvas.drawCircle(node, 7, stroke);
        }
      case LineBackgroundPattern.admin:
        for (var i = 0; i < 4; i++) {
          final rect = Rect.fromLTWH(
            size.width - unit * 0.4 + i * 26,
            -65 + i * 26,
            unit * 0.45,
            unit * 0.5,
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(28)),
            stroke,
          );
        }
        final steps = Path()
          ..moveTo(-20, size.height * 0.7)
          ..lineTo(unit * 0.13, size.height * 0.7)
          ..lineTo(unit * 0.13, size.height * 0.84)
          ..lineTo(unit * 0.28, size.height * 0.84)
          ..lineTo(unit * 0.28, size.height + 20);
        canvas.drawPath(steps, stroke);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(unit * 0.13 - 8, size.height * 0.7 - 8, 16, 16),
            const Radius.circular(5),
          ),
          fill,
        );
      case LineBackgroundPattern.profile:
        final center = Offset(size.width + unit * 0.12, size.height * 0.22);
        for (var i = 0; i < 4; i++) {
          canvas.drawCircle(center, unit * 0.24 + i * 24, stroke);
        }
        canvas.save();
        canvas.translate(unit * 0.08, size.height * 0.82);
        canvas.rotate(-0.45);
        final pill = RRect.fromRectAndRadius(
          const Rect.fromLTWH(-24, -60, 48, 120),
          const Radius.circular(24),
        );
        canvas.drawRRect(pill, fill);
        canvas.drawRRect(pill, stroke);
        canvas.restore();
      case LineBackgroundPattern.ledger:
        for (var i = 0; i < 6; i++) {
          final y = size.height * 0.13 + i * 24;
          canvas.drawLine(
            Offset(size.width * 0.75, y),
            Offset(size.width + 20, y),
            stroke,
          );
        }
        for (var i = 0; i < 3; i++) {
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(-20 + i * 28, size.height * 0.78 + i * 28, 80, 46),
              const Radius.circular(12),
            ),
            stroke,
          );
        }
      case LineBackgroundPattern.standard:
      case LineBackgroundPattern.signIn:
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NavigationLines oldDelegate) =>
      pattern != oldDelegate.pattern || color != oldDelegate.color;
}

/// Offset arches and a folded ribbon frame the sign-in form at the edges.
class _SignInLines extends CustomPainter {
  const _SignInLines({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;
    final fill = Paint()..color = color.withValues(alpha: color.a * 0.3);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final extent = size.shortestSide;
    // Nested door-like arches open toward the top-left corner.
    for (var index = 0; index < 4; index++) {
      final width = extent * 0.30 + index * 24;
      final arch = Path()
        ..moveTo(-24, size.height * 0.30 + index * 24)
        ..lineTo(width * 0.45, size.height * 0.30 + index * 24)
        ..quadraticBezierTo(
          width,
          size.height * 0.30 + index * 24,
          width,
          size.height * 0.30 - width * 0.55 + index * 24,
        )
        ..lineTo(width, -24);
      canvas.drawPath(arch, stroke);
    }

    // A folded ribbon sits below the form along the opposite edge.
    final ribbon = Path()
      ..moveTo(size.width + 24, size.height * 0.72)
      ..lineTo(size.width - extent * 0.30, size.height * 0.87)
      ..lineTo(size.width - extent * 0.14, size.height + 24);
    final ribbonFill = Path.from(ribbon)
      ..lineTo(size.width + 24, size.height + 24)
      ..close();
    canvas.drawPath(ribbonFill, fill);
    canvas.drawPath(ribbon, stroke);
    canvas.drawPath(
      Path()
        ..moveTo(size.width + 24, size.height * 0.72 + 24)
        ..lineTo(size.width - extent * 0.30 + 24, size.height * 0.87 + 8)
        ..lineTo(size.width - extent * 0.14 + 24, size.height + 24),
      stroke,
    );

    canvas.save();
    canvas.translate(size.width - extent * 0.12, size.height * 0.19);
    canvas.rotate(-0.5);
    final capsule = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-16, -36, 32, 72),
      const Radius.circular(16),
    );
    canvas.drawRRect(capsule, fill);
    canvas.drawRRect(capsule, stroke);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SignInLines oldDelegate) => color != oldDelegate.color;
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

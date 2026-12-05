import 'package:flutter/material.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';

/// The statistic-card surface, with the card's own icon as a quiet watermark.
Decoration iconPatternCardDecoration(
  BuildContext context, {
  required IconData icon,
  Color? accent,
  double radius = 18,
}) {
  final theme = Theme.of(context);
  final dark = theme.brightness == Brightness.dark;
  final color = HSLColor.fromColor(
    accent ?? theme.colorScheme.primary,
  ).withSaturation(0.35).withLightness(dark ? 0.72 : 0.42).toColor();
  return _IconPatternDecoration(
    base: navigationCardDecoration(context, accent: accent).copyWith(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: color.withAlpha(55)),
      boxShadow: const [],
    ),
    icon: icon,
    accent: color.withAlpha(160),
    watermark: color.withAlpha(dark ? 26 : 18),
  );
}

class _IconPatternDecoration extends Decoration {
  const _IconPatternDecoration({
    required this.base,
    required this.icon,
    required this.accent,
    required this.watermark,
  });
  final BoxDecoration base;
  final IconData icon;
  final Color accent;
  final Color watermark;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _IconPatternPainter(this, onChanged);

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      base.getClipPath(rect, textDirection);

  @override
  bool operator ==(Object other) =>
      other is _IconPatternDecoration &&
      base == other.base &&
      icon == other.icon &&
      accent == other.accent &&
      watermark == other.watermark;

  @override
  int get hashCode => Object.hash(base, icon, accent, watermark);
}

class _IconPatternPainter extends BoxPainter {
  _IconPatternPainter(this.decoration, VoidCallback? onChanged)
    : background = decoration.base.createBoxPainter(onChanged),
      super(onChanged);
  final _IconPatternDecoration decoration;
  final BoxPainter background;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    background.paint(canvas, offset, configuration);
    final size = configuration.size ?? Size.zero;
    if (size.isEmpty) return;
    final direction = configuration.textDirection ?? TextDirection.ltr;
    canvas.save();
    canvas.clipPath(decoration.getClipPath(offset & size, direction));
    final stripe = Rect.fromLTWH(
      offset.dx,
      offset.dy + 18,
      3,
      (size.height - 36).clamp(0.0, double.infinity),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(stripe, const Radius.circular(3)),
      Paint()..color = decoration.accent,
    );
    final iconSize = (size.shortestSide * 0.85).clamp(60.0, 112.0);
    final painter = TextPainter(
      textDirection: direction,
      text: TextSpan(
        text: String.fromCharCode(decoration.icon.codePoint),
        style: TextStyle(
          fontFamily: decoration.icon.fontFamily,
          package: decoration.icon.fontPackage,
          fontSize: iconSize,
          height: 1,
          color: decoration.watermark,
        ),
      ),
    )..layout();
    painter.paint(
      canvas,
      Offset(
        offset.dx + size.width - iconSize * 0.85,
        offset.dy + size.height - iconSize * 0.8,
      ),
    );
    painter.dispose();
    canvas.restore();
  }

  @override
  void dispose() {
    background.dispose();
    super.dispose();
  }
}

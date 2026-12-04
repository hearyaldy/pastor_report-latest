import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';

/// Full-width navigation that lets the page palette show through.
class BlendedBottomNavigation extends StatelessWidget {
  const BlendedBottomNavigation({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<BottomNavigationBarItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return _NavigationSurface(
      edgeAttached: true,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(
            items.length,
            (index) => Expanded(
              child: _NavigationItem(
                item: items[index],
                selected: index == currentIndex,
                onTap: () => onTap(index),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Desktop navigation uses the same feedback as the bottom dock.
class BlendedNavigationRail extends StatelessWidget {
  const BlendedNavigationRail({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onTap,
  });

  final List<BottomNavigationBarItem> items;
  final int currentIndex;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return LineThemeBackground(
      emphasized: true,
      child: SafeArea(
        minimum: const EdgeInsets.all(10),
        child: Center(
          child: _NavigationSurface(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                items.length,
                (index) => _NavigationItem(
                  item: items[index],
                  selected: index == currentIndex,
                  onTap: () => onTap(index),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationSurface extends StatelessWidget {
  const _NavigationSurface({required this.child, this.edgeAttached = false});
  final Widget child;
  final bool edgeAttached;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final radius = edgeAttached
        ? const BorderRadius.vertical(top: Radius.circular(24))
        : BorderRadius.circular(24);
    return Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: colors.primary.withAlpha(dark ? 28 : 18),
            blurRadius: 24,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: dark
                  ? const Color(0xFF102431).withAlpha(225)
                  : const Color(0xFFD3E0E4).withAlpha(190),
              borderRadius: radius,
              border: Border.all(color: colors.primary.withAlpha(32)),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(padding: const EdgeInsets.all(6), child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavigationItem extends StatefulWidget {
  const _NavigationItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });
  final BottomNavigationBarItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_NavigationItem> createState() => _NavigationItemState();
}

class _NavigationItemState extends State<_NavigationItem> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final highlighted = _hovered || _focused;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 240);
    final scale = highlighted
        ? 1.5
        : _pressed
        ? 1.35
        : widget.selected
        ? 1.20
        : 1.0;
    final color = widget.selected || highlighted || _pressed
        ? colors.primary
        : colors.onSurfaceVariant;
    final labelHeight = MediaQuery.textScalerOf(context).scale(28);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Semantics(
        label: widget.item.label,
        selected: widget.selected,
        button: true,
        onTap: widget.onTap,
        child: ExcludeSemantics(
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (value) => setState(() => _pressed = value),
            onFocusChange: (value) => setState(() => _focused = value),
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 48,
                    child: Center(
                      child: AnimatedContainer(
                        duration: duration,
                        width: 52,
                        height: 36,
                        decoration: BoxDecoration(
                          color: colors.primary.withAlpha(
                            widget.selected
                                ? 32
                                : highlighted
                                ? 20
                                : 0,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: AnimatedSlide(
                            duration: duration,
                            curve: Curves.easeOutCubic,
                            offset: Offset(
                              0,
                              highlighted
                                  ? -0.30
                                  : widget.selected
                                  ? -0.04
                                  : 0,
                            ),
                            child: AnimatedScale(
                              duration: duration,
                              curve: Curves.easeOutCubic,
                              scale: scale,
                              child: IconTheme(
                                data: IconThemeData(size: 22, color: color),
                                child: widget.selected
                                    ? widget.item.activeIcon
                                    : widget.item.icon,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  SizedBox(
                    height: labelHeight,
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Text(
                        widget.item.label ?? '',
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          height: 1.2,
                          color: color,
                          fontWeight: widget.selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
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

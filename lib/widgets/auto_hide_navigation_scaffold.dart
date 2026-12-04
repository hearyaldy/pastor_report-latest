import 'package:flutter/material.dart';

/// Hides bottom navigation on downward scrolling and restores it on intent.
class AutoHideNavigationScaffold extends StatefulWidget {
  const AutoHideNavigationScaffold({
    super.key,
    required this.body,
    required this.navigation,
    this.selectedItem,
  });

  final Widget body;
  final Widget navigation;
  final Object? selectedItem;

  @override
  State<AutoHideNavigationScaffold> createState() =>
      _AutoHideNavigationScaffoldState();
}

class _AutoHideNavigationScaffoldState
    extends State<AutoHideNavigationScaffold> {
  bool _visible = true;
  bool _hovering = false;
  bool _focused = false;
  double _scrollDistance = 0;

  @override
  void didUpdateWidget(AutoHideNavigationScaffold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedItem != widget.selectedItem) {
      _visible = true;
      _scrollDistance = 0;
    }
  }

  void _reveal() {
    _scrollDistance = 0;
    if (!_visible) setState(() => _visible = true);
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0 || notification.metrics.axis != Axis.vertical) {
      return false;
    }
    if (notification.metrics.pixels <=
        notification.metrics.minScrollExtent + 4) {
      _reveal();
      return false;
    }
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta ?? 0;
      if (delta == 0) return false;
      _scrollDistance = delta.sign == _scrollDistance.sign
          ? _scrollDistance + delta
          : delta;
      if (_scrollDistance < -12) {
        _reveal();
      } else if (_scrollDistance > 24 && _visible && !_hovering && !_focused) {
        setState(() => _visible = false);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.body,
          ),
          if (!_visible)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 18 + MediaQuery.viewPaddingOf(context).bottom,
              child: MouseRegion(
                onEnter: (_) => _reveal(),
                child: Semantics(
                  label: 'Show navigation',
                  button: true,
                  onTap: _reveal,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _reveal,
                    onVerticalDragUpdate: (details) {
                      if (details.delta.dy < 0) _reveal();
                    },
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: MouseRegion(
        opaque: false,
        hitTestBehavior: HitTestBehavior.deferToChild,
        onEnter: (_) {
          _hovering = true;
          _reveal();
        },
        onExit: (_) => _hovering = false,
        child: Focus(
          onFocusChange: (value) {
            _focused = value;
            if (value) _reveal();
          },
          child: ExcludeFocus(
            excluding: !_visible,
            child: ExcludeSemantics(
              excluding: !_visible,
              child: IgnorePointer(
                ignoring: !_visible,
                child: AnimatedSlide(
                  offset: _visible ? Offset.zero : const Offset(0, 1),
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  child: widget.navigation,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

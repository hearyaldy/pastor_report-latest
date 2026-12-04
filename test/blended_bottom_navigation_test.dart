import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/widgets/blended_bottom_navigation.dart';

const _items = [
  BottomNavigationBarItem(
    icon: Icon(Icons.dashboard_outlined),
    activeIcon: Icon(Icons.dashboard),
    label: 'Dashboard',
  ),
  BottomNavigationBarItem(
    icon: Icon(Icons.business_outlined),
    activeIcon: Icon(Icons.business),
    label: 'My Mission',
  ),
  BottomNavigationBarItem(
    icon: Icon(Icons.admin_panel_settings_outlined),
    activeIcon: Icon(Icons.admin_panel_settings),
    label: 'Admin',
  ),
  BottomNavigationBarItem(
    icon: Icon(Icons.person_outline),
    activeIcon: Icon(Icons.person),
    label: 'Profile',
  ),
];

Future<ValueNotifier<int>> _pumpDock(
  WidgetTester tester, {
  double width = 390,
  bool dark = false,
  double textScale = 1,
  bool reduceMotion = false,
  bool rail = false,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final selected = ValueNotifier(0);
  addTearDown(selected.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
        ),
        child: child!,
      ),
      home: ValueListenableBuilder<int>(
        valueListenable: selected,
        builder: (context, index, _) => Scaffold(
          extendBody: true,
          body: rail
              ? Row(
                  children: [
                    SizedBox(
                      width: 112,
                      child: BlendedNavigationRail(
                        items: _items,
                        currentIndex: index,
                        onTap: (value) => selected.value = value,
                      ),
                    ),
                    const Expanded(child: SizedBox.expand()),
                  ],
                )
              : const SizedBox.expand(),
          bottomNavigationBar: rail
              ? null
              : BlendedBottomNavigation(
                  items: _items,
                  currentIndex: index,
                  onTap: (value) => selected.value = value,
                ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return selected;
}

double _scale(WidgetTester tester, int index) => tester
    .widget<ScaleTransition>(
      find
          .descendant(
            of: find.byWidgetPredicate(
              (widget) =>
                  widget is BlendedBottomNavigation ||
                  widget is BlendedNavigationRail,
            ),
            matching: find.byType(ScaleTransition),
          )
          .at(index),
    )
    .scale
    .value;

void main() {
  for (final width in [320.0, 390.0, 768.0]) {
    testWidgets('Dock fits at $width with enlarged labels', (tester) async {
      await _pumpDock(tester, width: width, textScale: 1.5, dark: width == 390);
      expect(find.text('My Mission'), findsOneWidget);
      expect(tester.getSize(find.byType(BlendedBottomNavigation)).width, width);
      expect(tester.getTopLeft(find.byType(BlendedBottomNavigation)).dx, 0);
      expect(tester.takeException(), isNull);
      expect(_scale(tester, 0), greaterThan(1));
    });
  }

  testWidgets('Hover magnifies an icon and selection keeps it enlarged', (
    tester,
  ) async {
    final selected = await _pumpDock(tester);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    final normal = _scale(tester, 3);
    await mouse.moveTo(tester.getCenter(find.text('Profile')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    expect(_scale(tester, 3), greaterThan(normal));
    expect(_scale(tester, 3), lessThan(1.5));
    await tester.pumpAndSettle();
    final slide = tester.widget<SlideTransition>(
      find
          .descendant(
            of: find.byType(BlendedBottomNavigation),
            matching: find.byType(SlideTransition),
          )
          .last,
    );
    expect(slide.position.value.dy, lessThan(-0.15));
    expect(_scale(tester, 3), greaterThan(normal));
    await mouse.moveTo(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(_scale(tester, 3), normal);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(selected.value, 3);
    expect(_scale(tester, 3), greaterThan(normal));
    expect(_scale(tester, 0), 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Desktop rail lifts and magnifies icons on hover', (
    tester,
  ) async {
    final selected = await _pumpDock(tester, width: 1280, rail: true);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(600, 10));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('Profile')));
    await tester.pumpAndSettle();
    expect(_scale(tester, 3), 1.5);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(selected.value, 3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reduced motion applies icon scaling immediately', (
    tester,
  ) async {
    final selected = await _pumpDock(tester, reduceMotion: true);
    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(selected.value, 3);
    expect(_scale(tester, 3), 1.20);
  });
}

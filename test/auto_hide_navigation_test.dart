import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/widgets/auto_hide_navigation_scaffold.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      home: AutoHideNavigationScaffold(
        body: ListView.builder(
          itemCount: 100,
          itemExtent: 64,
          itemBuilder: (_, index) => Text('Item $index'),
        ),
        navigation: const SizedBox(
          height: 80,
          child: Center(child: Text('Navigation')),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Navigation hides on downward scroll and returns on upward scroll',
    (tester) async {
      await _pump(tester);
      expect(find.text('Navigation').hitTestable(), findsOneWidget);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(find.text('Navigation').hitTestable(), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 100));
      await tester.pumpAndSettle();
      expect(find.text('Navigation').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Moving the pointer to the bottom edge restores hidden navigation',
    (tester) async {
      await _pump(tester);
      await tester.drag(find.byType(ListView), const Offset(0, -300));
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(20, 20));
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        Offset(20, tester.getBottomRight(find.byType(Scaffold)).dy - 2),
      );
      await tester.pumpAndSettle();
      expect(find.text('Navigation').hitTestable(), findsOneWidget);
    },
  );

  testWidgets('The bottom edge offers an accessible reveal action', (
    tester,
  ) async {
    await _pump(tester);
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Show navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Navigation').hitTestable(), findsOneWidget);
  });
}

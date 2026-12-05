import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';

void main() {
  for (final width in [320.0, 768.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('Cards fit and align at width $width, text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: NavigationPageSurface(
              pattern: LineBackgroundPattern.admin,
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: ResponsiveCardGrid(
                    minCardWidth: 220,
                    maxColumns: 3,
                    children: [
                      for (var i = 0; i < 5; i++)
                        Card(
                          key: ValueKey('card-$i'),
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.fact_check_outlined),
                                const SizedBox(height: 12),
                                Text(
                                  i == 1
                                      ? 'Review Google sign-ins awaiting mission administrator approval'
                                      : 'Department reports',
                                ),
                                const SizedBox(height: 8),
                                const Text('RM 12,345,678.90'),
                              ],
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
        expect(tester.takeException(), isNull);
        final rects = [
          for (var i = 0; i < 5; i++)
            tester.getRect(find.byKey(ValueKey('card-$i'))),
        ];
        for (final rect in rects) {
          expect(rect.left, greaterThanOrEqualTo(16));
          expect(rect.right, lessThanOrEqualTo(width - 16 + 0.01));
          expect(rect.width, closeTo(rects.first.width, 0.01));
        }
        for (var i = 1; i < rects.length; i++) {
          if ((rects[i].top - rects[i - 1].top).abs() < 1) {
            expect(rects[i].height, closeTo(rects[i - 1].height, 0.01));
            expect(rects[i].left, greaterThan(rects[i - 1].right));
          } else {
            expect(rects[i].top, greaterThan(rects[i - 1].bottom));
          }
        }
      });
    }
  }

  for (final dark in [false, true]) {
    testWidgets(
      'Page patterns and long headers render in ${dark ? 'dark' : 'light'} mode',
      (tester) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var taps = 0;
        for (final pattern in [
          LineBackgroundPattern.mission,
          LineBackgroundPattern.admin,
          LineBackgroundPattern.profile,
          LineBackgroundPattern.ledger,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: NavigationPageSurface(
                pattern: pattern,
                child: Scaffold(
                  body: CustomScrollView(
                    slivers: [
                      NavigationPageHeader(
                        title: 'Mission administration and reporting',
                        subtitle:
                            'A long mission name that needs room to wrap comfortably.',
                        icon: Icons.business_outlined,
                        actions: [
                          IconButton(
                            tooltip: 'Refresh',
                            onPressed: () => taps++,
                            icon: const Icon(Icons.refresh),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          await tester.tap(find.byTooltip('Refresh'));
          await tester.pump();
          expect(tester.takeException(), isNull);
        }
        expect(taps, 4);
      },
    );
  }
}

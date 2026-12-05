import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/widgets/admin_cards.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';

void main() {
  for (final width in [320.0, 1100.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets('Admin cards fit $width with $scale text, dark=$dark', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          var opened = 0;
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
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
                    child: Column(
                      children: [
                        ResponsiveCardGrid(
                          minCardWidth: 130,
                          maxColumns: 5,
                          children: [
                            for (var i = 0; i < 5; i++)
                              const StatisticCard(
                                label: 'Total users',
                                value: '123,456',
                                icon: Icons.people_outline,
                                accent: Colors.blue,
                              ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        ResponsiveCardGrid(
                          minCardWidth: 280,
                          maxColumns: 3,
                          children: [
                            AdminToolTile(
                              key: const ValueKey('approvals'),
                              title: 'Pending approvals',
                              subtitle:
                                  'Review Google sign-ins awaiting approval',
                              icon: Icons.person_add_outlined,
                              accent: Colors.orange,
                              onTap: () => opened++,
                            ),
                            AdminToolTile(
                              key: const ValueKey('resources'),
                              title: 'Mission resources',
                              subtitle: 'Shared documents, folders & links',
                              icon: Icons.folder_open,
                              accent: Colors.teal,
                              onTap: () {},
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final approvals = find.byKey(const ValueKey('approvals'));
          final resources = find.byKey(const ValueKey('resources'));
          final first = tester.getRect(approvals);
          final second = tester.getRect(resources);
          if (width == 1100 && scale == 1) {
            expect(first.height, closeTo(second.height, 0.01));
            expect(first.top, closeTo(second.top, 0.01));
          }
          if (scale == 1) expect(first.height, lessThanOrEqualTo(160));
          await tester.ensureVisible(approvals);
          await tester.tap(find.text('Pending approvals'));
          await tester.pumpAndSettle();
          expect(opened, 1);
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}

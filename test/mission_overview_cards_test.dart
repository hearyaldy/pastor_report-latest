import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/widgets/admin_cards.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/widgets/mission_overview_cards.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';

Widget missionOverviewFixture({
  bool dark = false,
  double scale = 1,
  VoidCallback? onPrevious,
  VoidCallback? onNext,
  ValueChanged<Set<int>>? onScope,
}) => MaterialApp(
  theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: child!,
  ),
  home: NavigationPageSurface(
    pattern: LineBackgroundPattern.admin,
    child: Scaffold(
      body: WebWrapper(
        maxWidth: 1100,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MissionOverviewScopePanel(
                scopeSelector: MissionScopeSelector<int>(
                  segments: const [
                    ButtonSegment(
                      value: 0,
                      label: Text('Mission'),
                      icon: Icon(Icons.business_outlined),
                    ),
                    ButtonSegment(
                      value: 1,
                      label: Text('District'),
                      icon: Icon(Icons.location_city_outlined),
                    ),
                    ButtonSegment(
                      value: 2,
                      label: Text('Church'),
                      icon: Icon(Icons.church_outlined),
                    ),
                  ],
                  selected: const {0},
                  onSelectionChanged: onScope ?? (_) {},
                ),
                periodSelector: MissionPeriodSelector(
                  month: DateTime(2026, 12),
                  onPrevious: onPrevious ?? () {},
                  onNext: onNext ?? () {},
                ),
                locationSelector: DropdownButtonFormField<String>(
                  initialValue: 'all',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'District'),
                  items: const [
                    DropdownMenuItem(
                      value: 'all',
                      child: Text('All districts'),
                    ),
                  ],
                  onChanged: (_) {},
                ),
              ),
              const SizedBox(height: 16),
              const MissionReportingCoverage(reported: 18, total: 24),
              const SizedBox(height: 16),
              const ResponsiveCardGrid(
                minCardWidth: 210,
                maxColumns: 4,
                children: [
                  MissionCollectionSummary(
                    amount: 12345678.90,
                    period: 'Jan – Dec 2026',
                  ),
                  StatisticCard(
                    label: 'Tithe',
                    value: 'RM 8,000,000.50',
                    supportingText: '64.8% of collection',
                    icon: Icons.volunteer_activism_outlined,
                    accent: Color(0xFF428F82),
                    valueFontSize: 22,
                    cornerIconPattern: true,
                  ),
                  StatisticCard(
                    label: 'Offerings',
                    value: 'RM 3,000,000.25',
                    supportingText: '24.3% of collection',
                    icon: Icons.card_giftcard_outlined,
                    accent: Color(0xFF5884B8),
                    valueFontSize: 22,
                    cornerIconPattern: true,
                  ),
                  StatisticCard(
                    label: 'Special & custom',
                    value: 'RM 1,345,678.15',
                    supportingText: '10.9% of collection',
                    icon: Icons.stars_outlined,
                    accent: Color(0xFFBA8A45),
                    valueFontSize: 22,
                    cornerIconPattern: true,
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

void main() {
  for (final width in [320.0, 768.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets(
          'Mission overview fits $width at scale $scale, dark=$dark',
          (tester) async {
            tester.view.physicalSize = Size(width, 900);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            var previous = 0;
            var next = 0;
            Set<int>? selected;
            await tester.pumpWidget(
              missionOverviewFixture(
                dark: dark,
                scale: scale,
                onPrevious: () => previous++,
                onNext: () => next++,
                onScope: (value) => selected = value,
              ),
            );
            expect(tester.takeException(), isNull);
            expect(find.text('RM 12,345,678.90'), findsOneWidget);
            await tester.tap(find.text('Church'));
            expect(selected, {2});
            await tester.ensureVisible(find.byTooltip('Previous month'));
            await tester.tap(find.byTooltip('Previous month'));
            await tester.tap(find.byTooltip('Next month'));
            expect(previous, 1);
            expect(next, 1);
            await tester.ensureVisible(find.text('10.9% of collection'));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

  for (final counts in [(0, 0), (18, 24), (3, 2)]) {
    testWidgets('Reporting coverage handles ${counts.$1} / ${counts.$2}', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MissionReportingCoverage(
              reported: counts.$1,
              total: counts.$2,
            ),
          ),
        ),
      );
      final progress = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(
        progress.value,
        counts.$2 == 0 ? 0 : (counts.$1 / counts.$2).clamp(0, 1),
      );
      if (counts.$2 == 0)
        expect(find.text('No churches in this view'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

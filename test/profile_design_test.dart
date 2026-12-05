import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/utils/web_wrapper.dart';
import 'package:pastor_report/widgets/account_avatar.dart';
import 'package:pastor_report/widgets/line_theme_background.dart';
import 'package:pastor_report/widgets/navigation_page_design.dart';
import 'package:pastor_report/widgets/profile_design.dart';

Widget profileFixture({
  bool dark = false,
  double scale = 1,
  VoidCallback? onPhoto,
  VoidCallback? onEdit,
  ValueChanged<bool>? onTheme,
  VoidCallback? onSettings,
}) {
  return MaterialApp(
    theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: NavigationPageSurface(
      pattern: LineBackgroundPattern.profile,
      child: Scaffold(
        appBar: AppBar(title: const Text('Your profile')),
        body: WebWrapper(
          maxWidth: 1080,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                ProfileIdentity(
                  name: 'Alexandra Grace Montgomery',
                  email: 'alexandra.montgomery@ministry.example.org',
                  avatar: const AccountAvatar(
                    displayName: 'Alexandra',
                    radius: 46,
                  ),
                  role: 'Ministerial Secretary',
                  roleIcon: Icons.badge_outlined,
                  premium: true,
                  onChangePhoto: onPhoto ?? () {},
                ),
                const SizedBox(height: 24),
                ProfileColumns(
                  primary: [
                    ProfileSection(
                      key: const ValueKey('personal'),
                      title: 'Personal information',
                      subtitle: 'The details people in your ministry see.',
                      children: [
                        ProfileDetail(
                          label: 'Display name',
                          value: 'Alexandra Grace Montgomery',
                          icon: Icons.person_outline,
                          trailing: IconButton(
                            tooltip: 'Edit display name',
                            onPressed: onEdit ?? () {},
                            icon: const Icon(Icons.edit_outlined),
                          ),
                        ),
                        const ProfileDetail(
                          label: 'Email address',
                          value: 'alexandra.montgomery@ministry.example.org',
                          icon: Icons.alternate_email,
                        ),
                      ],
                    ),
                    const ProfileSection(
                      key: ValueKey('ministry'),
                      title: 'Ministry assignment',
                      subtitle: 'Managed by your administrator.',
                      children: [
                        ProfileDetail(
                          label: 'Mission',
                          value:
                              'Northern Peninsula Mission and Community Ministry',
                          icon: Icons.church_outlined,
                        ),
                        ProfileDetail(
                          label: 'District',
                          value: 'Central District',
                          icon: Icons.location_city_outlined,
                        ),
                      ],
                    ),
                  ],
                  secondary: [
                    ProfileSection(
                      key: const ValueKey('appearance'),
                      title: 'Make it yours',
                      subtitle: 'A comfortable space for your everyday work.',
                      children: [
                        ProfileDetail(
                          label: 'Display theme',
                          value: dark ? 'Dark appearance' : 'Light appearance',
                          icon: Icons.light_mode_outlined,
                          trailing: Switch(
                            value: dark,
                            onChanged: onTheme ?? (_) {},
                          ),
                        ),
                        ProfileDetail(
                          label: 'More preferences',
                          value: 'Fonts, text size & more',
                          icon: Icons.tune,
                          onTap: onSettings ?? () {},
                        ),
                      ],
                    ),
                    const ProfileSection(
                      title: 'Security',
                      subtitle: 'Keep access to your account secure.',
                      children: [
                        ProfileDetail(
                          label: 'Account recovery',
                          value: 'Send a password reset email',
                          icon: Icons.mark_email_read_outlined,
                        ),
                      ],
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
}

void main() {
  for (final width in [320.0, 768.0, 1280.0]) {
    for (final scale in [1.0, 2.0]) {
      for (final dark in [false, true]) {
        testWidgets('Profile fits $width at $scale text scale, dark=$dark', (
          tester,
        ) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(profileFixture(dark: dark, scale: scale));
          expect(tester.takeException(), isNull);
          for (final key in ['personal', 'ministry', 'appearance']) {
            final rect = tester.getRect(find.byKey(ValueKey(key)));
            expect(rect.left, greaterThanOrEqualTo(19.99));
            expect(rect.right, lessThanOrEqualTo(width - 19.99));
          }
          final personal = tester.getRect(
            find.byKey(const ValueKey('personal')),
          );
          final appearance = tester.getRect(
            find.byKey(const ValueKey('appearance')),
          );
          if (width == 1280 && scale == 1) {
            expect(personal.top, closeTo(appearance.top, 0.01));
            expect(personal.right, lessThan(appearance.left));
          } else {
            expect(appearance.top, greaterThan(personal.bottom));
          }
          await tester.ensureVisible(find.text('Send a password reset email'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('Photo, edit, preferences, and theme controls remain reachable', (
    tester,
  ) async {
    var photos = 0;
    var edits = 0;
    var settings = 0;
    bool? darkMode;
    await tester.pumpWidget(
      profileFixture(
        onPhoto: () => photos++,
        onEdit: () => edits++,
        onSettings: () => settings++,
        onTheme: (value) => darkMode = value,
      ),
    );
    await tester.tap(find.byTooltip('Change profile photo'));
    await tester.ensureVisible(find.byTooltip('Edit display name'));
    await tester.tap(find.byTooltip('Edit display name'));
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.ensureVisible(find.text('Fonts, text size & more'));
    await tester.tap(find.text('Fonts, text size & more'));
    expect(photos, 1);
    expect(edits, 1);
    expect(settings, 1);
    expect(darkMode, isTrue);
    expect(tester.takeException(), isNull);
  });
}

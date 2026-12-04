import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/models/user_model.dart';
import 'package:pastor_report/providers/auth_provider.dart';
import 'package:pastor_report/screens/pending_approval_screen.dart';
import 'package:pastor_report/screens/main_screen.dart';
import 'package:pastor_report/screens/welcome_screen.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:provider/provider.dart';
import 'package:pastor_report/widgets/blended_bottom_navigation.dart';

class _AuthStub extends ChangeNotifier implements AuthProvider {
  _AuthStub({bool rejected = false})
    : user = UserModel(
        uid: 'test-user',
        email: 'pastor@example.org',
        displayName: 'Pastor',
        userRole: UserRole.user,
        isApproved: false,
        approvalStatus: rejected ? 'rejected' : 'pending',
      );

  @override
  final UserModel user;
  @override
  String? get errorMessage => null;
  @override
  Future<String?> getSavedEmail() async => null;
  @override
  Future<void> refreshUser() async {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpScreen(
  WidgetTester tester,
  Widget screen, {
  Size size = const Size(390, 844),
  double scale = 1,
  bool dark = false,
  bool rejected = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => _AuthStub(rejected: rejected),
      child: MaterialApp(
        theme: dark ? AppTheme.darkTheme : AppTheme.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [
    const Size(320, 568),
    const Size(768, 1024),
    const Size(1280, 800),
  ]) {
    testWidgets('Login fits at ${size.width} with large text', (tester) async {
      await _pumpScreen(tester, const WelcomeScreen(), size: size, scale: 1.5);
      expect(find.text('Welcome back'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Sign in').last);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Login validates fields and toggles password visibility', (
    tester,
  ) async {
    await _pumpScreen(tester, const WelcomeScreen());
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter your email'), findsOneWidget);
    expect(find.text('Please enter your password'), findsOneWidget);
    await tester.ensureVisible(find.byTooltip('Show password'));
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(find.byTooltip('Hide password'), findsOneWidget);
  });

  testWidgets('Google option and divider only appear on Android', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _pumpScreen(tester, const WelcomeScreen());
    expect(find.text('or continue with'), findsNothing);
    expect(find.text('Sign in with Google'), findsNothing);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpScreen(tester, const WelcomeScreen());
    expect(find.text('Sign in with Google'), findsOneWidget);
    expect(find.text('or continue with'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('Pending status confirms a completed refresh in dark mode', (
    tester,
  ) async {
    await _pumpScreen(tester, const PendingApprovalScreen(), dark: true);
    expect(find.text('Awaiting approval'), findsOneWidget);
    final refresh = find.text('Check approval status');
    await tester.ensureVisible(refresh);
    await tester.tap(refresh);
    await tester.pumpAndSettle();
    expect(
      find.text('Status checked. Your request is still awaiting review.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets('Pending account has no app navigation at ${size.width}', (
      tester,
    ) async {
      await _pumpScreen(tester, const MainScreen(), size: size);
      expect(find.text('Awaiting approval'), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(find.byType(BlendedBottomNavigation), findsNothing);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byType(BlendedNavigationRail), findsNothing);
      expect(find.text('Sign out'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Rejected account shows help without a refresh action', (
    tester,
  ) async {
    await _pumpScreen(
      tester,
      const PendingApprovalScreen(),
      rejected: true,
      size: const Size(320, 568),
      scale: 1.5,
    );
    expect(find.text('Account not approved'), findsOneWidget);
    expect(find.text('Check approval status'), findsNothing);
    expect(find.text('Need help?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

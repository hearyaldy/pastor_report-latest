import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pastor_report/utils/theme.dart';
import 'package:pastor_report/widgets/account_avatar.dart';
import 'package:pastor_report/widgets/logout_confirmation_sheet.dart';

void main() {
  testWidgets('Avatar shows an initial when the account has no photo', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(body: AccountAvatar(displayName: '  Pastor  ')),
      ),
    );
    expect(find.text('P'), findsOneWidget);
  });

  testWidgets('Avatar falls back when its image fails to load', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.darkTheme,
        home: Scaffold(
          body: AccountAvatar(
            displayName: 'Pastor',
            fallbackImage: MemoryImage(Uint8List(0)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('P'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final confirm in [false, true]) {
    testWidgets(
      'Sign-out sheet returns $confirm only after the matching action',
      (tester) async {
        bool? result;
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.5)),
              child: child!,
            ),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async =>
                      result = await showLogoutConfirmationSheet(context),
                  child: const Text('Open sign-out sheet'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open sign-out sheet'));
        await tester.pumpAndSettle();
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(result, isNull);
        final action = find.text(confirm ? 'Sign out' : 'Stay signed in');
        await tester.ensureVisible(action);
        await tester.tap(action);
        await tester.pumpAndSettle();
        expect(result, confirm);
        expect(find.byType(BottomSheet), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

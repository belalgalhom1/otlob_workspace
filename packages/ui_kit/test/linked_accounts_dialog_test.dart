import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';

void main() {
  testWidgets(
    'LinkedAccountsDialog confirms and unlinks Google account then updates status',
    (tester) async {
      final unlinked = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          home: Scaffold(
            body: LinkedAccountsDialog(
              initialLinkedProviders: const ['GOOGLE'],
              initialHasPassword: true,
              userEmail: 'user@example.com',
              onLinkProvider: (_) async {},
              onUnlinkProvider: (provider) async {
                unlinked.add(provider);
              },
            ),
          ),
        ),
      );

      expect(find.text('Linked Accounts'), findsOneWidget);
      expect(find.text('Connected'), findsOneWidget);
      expect(find.byKey(const ValueKey('unlink_google_btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('unlink_google_btn')));
      await tester.pumpAndSettle();

      // Confirmation dialog appears
      expect(find.text('Unlink Google Account'), findsOneWidget);
      await tester.tap(find.text('Unlink').last);
      await tester.pumpAndSettle();

      expect(unlinked, ['GOOGLE']);
      expect(find.byKey(const ValueKey('link_google_btn')), findsOneWidget);
      expect(find.text('Google account unlinked successfully.'), findsOneWidget);
    },
  );

  testWidgets(
    'LinkedAccountsDialog shows password warning and SetPasswordDialog for social-only accounts',
    (tester) async {
      String? savedPassword;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: LinkedAccountsDialog(
              initialLinkedProviders: const ['GOOGLE'],
              initialHasPassword: false,
              userEmail: 'user@example.com',
              onLinkProvider: (_) async {},
              onUnlinkProvider: (_) async {},
              onSetPassword: (password) async {
                savedPassword = password;
              },
            ),
          ),
        ),
      );

      expect(find.text('Linked Accounts'), findsOneWidget);
      expect(find.text('Set Password'), findsOneWidget);

      await tester.tap(find.text('Set Password'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));

      await tester.enterText(fields.at(0), 'StrongPass123');
      await tester.enterText(fields.at(1), 'StrongPass123');
      await tester.tap(find.text('Save Password'));
      await tester.pumpAndSettle();

      expect(savedPassword, 'StrongPass123');
      expect(
        find.text(
          'Password set successfully. You can now safely unlink your social accounts.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('LinkedAccountsDialog renders Modern Standard Arabic labels in RTL', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Localizations.override(
            context: context,
            locale: const Locale('ar'),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: LinkedAccountsDialog(
                  initialLinkedProviders: const ['GOOGLE'],
                  initialHasPassword: false,
                  userEmail: 'user@example.com',
                  onLinkProvider: (_) async {},
                  onUnlinkProvider: (_) async {},
                  onSetPassword: (_) async {},
                ),
              ),
            ),
          ),
        ),
      ),
    );

    expect(find.text('الحسابات المرتبطة'), findsOneWidget);
    expect(find.text('مرتبط'), findsOneWidget);
    expect(find.text('إلغاء الربط'), findsOneWidget);
    expect(find.text('تعيين كلمة مرور'), findsOneWidget);
  });

  testWidgets('AvatarActionsSheet shows remove confirmation when user has an avatar', (
    tester,
  ) async {
    AvatarAction? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                result = await AvatarActionsSheet.show(
                  context,
                  hasAvatar: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('avatar_action_upload')), findsOneWidget);
    expect(find.byKey(const ValueKey('avatar_action_remove')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('avatar_action_remove')));
    await tester.pumpAndSettle();

    // Destructive confirmation dialog appears
    expect(find.text('Remove Profile Picture'), findsOneWidget);
    await tester.tap(find.text('Remove').last);
    await tester.pumpAndSettle();

    expect(result, AvatarAction.remove);
  });
}

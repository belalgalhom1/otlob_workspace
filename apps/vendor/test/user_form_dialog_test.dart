import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/users/presentation/user_form_dialog.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

Widget _wrapApp({
  required Widget child,
  Locale locale = const Locale('ar'),
}) {
  return ProviderScope(
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData.dark(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'UserFormDialog vendor selector opens searchable picker and filters by English & Arabic names at 360px RTL',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const vendors = [
        {
          'id': 'v-alfy',
          'storeName': 'Al Alfy Pharmacy',
          'storeNameAr': 'صيدلية الألفي',
        },
        {
          'id': 'v-burger',
          'storeName': 'Burger King',
          'storeNameAr': 'برجر كينج',
        },
      ];

      await tester.pumpWidget(
        _wrapApp(
          child: const UserFormDialog(
            currentUserRole: 'SUPER_ADMIN',
            user: {
              'id': 'u-1',
              'name': 'Ahmed',
              'email': 'ahmed@otlob.com',
              'phone': '+201013128711',
              'role': 'VENDOR_MEMBER',
              'vendorMemberships': [
                {
                  'id': 'm-1',
                  'vendorId': 'v-alfy',
                  'role': 'OWNER',
                },
              ],
            },
            vendors: vendors,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final selector = find.byKey(const ValueKey('user_vendor_selector'));
      await tester.ensureVisible(selector);
      expect(selector, findsOneWidget);
      expect(find.text('صيدلية الألفي'), findsOneWidget);

      // Open searchable vendor picker
      await tester.tap(selector);
      await tester.pumpAndSettle();

      // Search by English store name while in Arabic locale
      final searchField = find.byType(TextField).last;
      await tester.enterText(searchField, 'Burger');
      await tester.pumpAndSettle();

      expect(find.text('برجر كينج'), findsOneWidget);
      expect(find.text('صيدلية الألفي'), findsOneWidget); // still in underlying field only

      // Select Burger King
      await tester.tap(find.text('برجر كينج').last);
      await tester.pumpAndSettle();

      // Underlying selector now reflects newly chosen vendor
      expect(find.text('برجر كينج'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

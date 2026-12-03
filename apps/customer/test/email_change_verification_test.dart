import 'dart:convert';
import 'dart:io';

import 'package:data/providers.dart' as data_providers;
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:otlob_customer/core/providers/app_settings_provider.dart';
import 'package:otlob_customer/core/router/route_paths.dart';
import 'package:otlob_customer/features/auth/presentation/providers/auth_controller.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/home/presentation/providers/favorites_provider.dart';
import 'package:otlob_customer/features/profile/presentation/pages/profile_screen.dart';
import 'package:otlob_customer/features/profile/presentation/providers/coin_history_provider.dart';
import 'package:otlob_customer/features/profile/presentation/providers/profile_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ui_kit/ui_kit.dart' show EmailChangeNoticeBanner, VerifyEmailChangeDialog;

class _TestAssetLoader extends AssetLoader {
  const _TestAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final code = locale.languageCode;
    final p1 = '../../packages/core/assets/translations/$code.json';
    final p2 = 'packages/core/assets/translations/$code.json';
    final file = File(File(p1).existsSync() ? p1 : p2);
    if (!file.existsSync()) return {};
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

class _FakeAuthController extends AuthController {
  @override
  AuthStatus build() => AuthStatus.authenticated;
}

class _FakeAppSettings extends AppSettings {
  final String languageCode;
  _FakeAppSettings(this.languageCode);

  @override
  AppSettingsState build() => AppSettingsState(
        themeMode: ThemeMode.dark,
        languageCode: languageCode,
        hasSeenOnboarding: true,
      );
}

class _FakeSharedNotificationSettings
    extends data_providers.SharedNotificationSettings {
  @override
  AsyncValue<dynamic> build() => const AsyncValue.data({'pushEnabled': true});

  @override
  Future<void> fetchSettings() async {}
}

class _FakeCoinHistory extends CoinHistory {
  @override
  CoinHistoryState build() => CoinHistoryState(currentBalance: 10);
}

class _FakeCart extends Cart {
  @override
  CartState build() => const CartState(vendorBaskets: {});
}

class _FakeFavorites extends Favorites {
  @override
  Set<String> build() => {};
}

class _SpyProfile extends Profile {
  final bool isArabic;
  int updateCalls = 0;
  String? requestedNewEmail;
  String? requestedCurrentPassword;
  String? verifiedEmail;
  String? verifiedCode;
  bool failNextVerify = false;

  _SpyProfile({required this.isArabic});

  @override
  ProfileState build() => ProfileState(
        name: 'Belal User',
        email: 'old@gmail.com',
        phone: '+201000000000',
        avatar: '',
        isArabic: isArabic,
        hasPassword: true,
        linkedProviders: const ['GOOGLE'],
      );

  @override
  Future<void> refreshProfile() async {}

  @override
  Future<void> updateProfileData({
    required String name,
    String? email,
    required String phone,
  }) async {
    updateCalls++;
    state = state.copyWith(name: name, phone: phone);
  }

  @override
  Future<Map<String, dynamic>> requestEmailChange(
    String newEmail, {
    String? currentPassword,
  }) async {
    requestedNewEmail = newEmail.trim().toLowerCase();
    requestedCurrentPassword = currentPassword;
    return {
      'pendingEmail': requestedNewEmail,
      'expiresInSeconds': 900,
      'willUnlinkGoogle': state.linkedProviders.contains('GOOGLE'),
      'hasPassword': state.hasPassword,
    };
  }

  @override
  Future<Map<String, dynamic>> verifyEmailChange({
    required String newEmail,
    required String code,
  }) async {
    if (failNextVerify) {
      failNextVerify = false;
      throw Exception('auth.error.otp_invalid');
    }
    verifiedEmail = newEmail;
    verifiedCode = code;
    state = state.copyWith(
      email: newEmail,
      linkedProviders: const [],
    );
    return {
      'email': newEmail,
      'isEmailVerified': true,
      'googleUnlinked': true,
      'linkedProviders': const <String>[],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Customer Edit Profile displays Google-unlink note, auto-sends OTP on email change, verifies code, and unlinks Google (AR RTL)',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      dotenv.loadFromString(envString: 'API_URL=https://example.invalid');
      await EasyLocalization.ensureInitialized();

      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final spyProfile = _SpyProfile(isArabic: true);

      final router = GoRouter(
        initialLocation: '/profile',
        routes: [
          GoRoute(
            path: '/profile',
            builder: (_, _) => const ProfileScreen(),
          ),
          GoRoute(
            path: RoutePaths.home,
            builder: (_, _) => const Scaffold(body: Text('HOME')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthController.new),
            appSettingsProvider.overrideWith(() => _FakeAppSettings('ar')),
            profileProvider.overrideWith(() => spyProfile),
            data_providers.sharedNotificationSettingsProvider
                .overrideWith(_FakeSharedNotificationSettings.new),
            coinHistoryProvider.overrideWith(_FakeCoinHistory.new),
            cartProvider.overrideWith(_FakeCart.new),
            favoritesProvider.overrideWith(_FakeFavorites.new),
          ],
          child: EasyLocalization(
            supportedLocales: const [Locale('en'), Locale('ar')],
            path: 'assets/translations',
            fallbackLocale: const Locale('ar'),
            startLocale: const Locale('ar'),
            assetLoader: const _TestAssetLoader(),
            child: Builder(
              builder: (context) => MaterialApp.router(
                routerConfig: router,
                themeMode: ThemeMode.dark,
                darkTheme: ThemeData.dark(useMaterial3: true),
                localizationsDelegates: context.localizationDelegates,
                supportedLocales: context.supportedLocales,
                locale: context.locale,
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Open Edit Profile modal
      final editTile = find.text('تعديل الملف الشخصي');
      await tester.scrollUntilVisible(
        editTile,
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(editTile);
      await tester.pumpAndSettle();

      // Verify visible note banner explains OTP verification & Google auto-unlink
      expect(find.byType(EmailChangeNoticeBanner), findsOneWidget);
      expect(find.textContaining('Google'), findsWidgets);

      // Enter a new email, confirm current password, and tap Save
      await tester.enterText(
        find.byKey(const ValueKey('edit_profile_email_field')),
        'fresh@example.com',
      );
      await tester.pumpAndSettle();

      final passwordField = find.byKey(
        const ValueKey('edit_profile_current_password_field'),
      );
      expect(passwordField, findsOneWidget);
      await tester.enterText(passwordField, 'CurrentPass123!');

      await tester.tap(find.byKey(const ValueKey('edit_profile_save_btn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Must NOT have called direct updateProfileData; must have auto-requested OTP with currentPassword
      expect(spyProfile.updateCalls, 0);
      expect(spyProfile.requestedNewEmail, 'fresh@example.com');
      expect(spyProfile.requestedCurrentPassword, 'CurrentPass123!');

      // VerifyEmailChangeDialog is now visible with the new email & Google-unlink note
      expect(find.byType(VerifyEmailChangeDialog), findsOneWidget);
      expect(find.text('fresh@example.com'), findsOneWidget);

      // Enter 6-digit OTP into Pinput
      final otpEditable = find.descendant(
        of: find.byKey(const ValueKey('verify_email_change_otp_input')),
        matching: find.byType(EditableText),
      );
      await tester.enterText(otpEditable, '654321');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(spyProfile.verifiedEmail, 'fresh@example.com');
      expect(spyProfile.verifiedCode, '654321');
      expect(find.byType(VerifyEmailChangeDialog), findsNothing);
      expect(
        find.text('تم تأكيد بريدك الإلكتروني الجديد وفك ربط حساب Google تلقائياً.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

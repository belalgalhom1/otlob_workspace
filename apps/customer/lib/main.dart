import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:core/core.dart';

import 'app.dart';
import 'core/providers/app_settings_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap decoded bitmap cache to prevent RAM spikes & GC jank on mid-range phones.
  PaintingBinding.instance.imageCache
    ..maximumSize = 120
    ..maximumSizeBytes = 64 << 20;
  AndroidScrollCaptureBridge.ensureInitialized();

  await dotenv.load(fileName: ".env");

  final prefs = await SharedPreferences.getInstance();

  // Default language is Arabic. Our own `language_code` key is only written
  // when the user explicitly picks a language or hydrates from their account.
  // Clear EasyLocalization's own `locale` key BEFORE `ensureInitialized()` and
  // disable `saveLocale` so `startLocale` below is always the single source of truth.
  const langKey = 'language_code';
  final savedLang = prefs.getString(langKey);
  await prefs.remove('locale');

  await EasyLocalization.ensureInitialized();

  try {
    await Firebase.initializeApp();
    registerPushNotificationBackgroundHandler();
    await ensurePushNotificationChannel();
  } catch (e) {
    debugPrint('Firebase init failed: $e');
  }

  runApp(
    ProviderScope(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
      child: EasyLocalization(
        supportedLocales: const [Locale('ar'), Locale('en')],
        path: 'packages/core/assets/translations',
        fallbackLocale: const Locale('ar'),
        startLocale: Locale(savedLang ?? 'ar'),
        saveLocale: false,
        useOnlyLangCode: true,
        child: const App(),
      ),
    ),
  );
}

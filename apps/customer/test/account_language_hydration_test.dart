import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/core/l10n/app_strings.dart';
import 'package:otlob_customer/core/providers/app_settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryAssetLoader extends AssetLoader {
  const _InMemoryAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    if (locale.languageCode == 'en') {
      return {
        'app.navHome': 'Home',
        'app.language': 'Language',
        'app.languageName': 'English 🇬🇧',
      };
    }
    return {
      'app.navHome': 'الرئيسية',
      'app.language': 'اللغة',
      'app.languageName': 'العربية 🇪🇬',
    };
  }
}

/// Minimal harness matching App._hydrateAccountLocale + MaterialApp(locale: context.locale).
class _HydrationHarness extends ConsumerStatefulWidget {
  final Future<String?> Function() fetchAccountLocale;
  const _HydrationHarness({required this.fetchAccountLocale});

  @override
  ConsumerState<_HydrationHarness> createState() => _HydrationHarnessState();
}

class _HydrationHarnessState extends ConsumerState<_HydrationHarness> {
  bool _hydrated = false;

  Future<void> _hydrateAccountLocale() async {
    final accountLang = await widget.fetchAccountLocale();
    if (!mounted || accountLang == null) return;

    final easyLoc = EasyLocalization.of(context);
    if (easyLoc != null && easyLoc.locale.languageCode != accountLang) {
      await context.setLocale(Locale(accountLang));
      if (!mounted) return;
    }
    if (ref.read(appSettingsProvider).languageCode != accountLang) {
      await ref.read(appSettingsProvider.notifier).changeLanguage(accountLang);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_hydrated) {
      _hydrated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _hydrateAccountLocale();
      });
    }
    return MaterialApp(
      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,
      home: Consumer(
        builder: (ctx, ref, _) {
          final settings = ref.watch(appSettingsProvider);
          final s = AppStrings.of(ctx);
          return Scaffold(
            body: Column(
              children: [
                Text('code:${settings.languageCode}'),
                Text('nav:${s.navHome}'),
                Text('lang:${s.languageName}'),
              ],
            ),
          );
        },
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'hydrating saved EN account language after fresh AR boot loads English translations (not Arabic stuck under EN)',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      await EasyLocalization.ensureInitialized();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
          child: EasyLocalization(
            supportedLocales: const [Locale('ar'), Locale('en')],
            path: 'unused',
            assetLoader: const _InMemoryAssetLoader(),
            fallbackLocale: const Locale('ar'),
            startLocale: const Locale('ar'),
            saveLocale: false,
            useOnlyLangCode: true,
            child: _HydrationHarness(
              fetchAccountLocale: () async => 'en',
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Both Riverpod languageCode AND actual EasyLocalization .tr() strings must be English.
      expect(find.text('code:en'), findsOneWidget);
      expect(find.text('nav:Home'), findsOneWidget);
      expect(find.text('lang:English 🇬🇧'), findsOneWidget);
      expect(find.text('nav:الرئيسية'), findsNothing);
      expect(prefs.getString('language_code'), 'en');
    },
  );
}

import 'dart:async';
import 'package:core/core.dart' show pushNotificationServiceProvider;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:ui_kit/ui_kit.dart';
import 'core/router/app_router.dart';
import 'core/providers/global_message_listener.dart';
import 'core/providers/app_preferences_provider.dart';
import 'features/auth/presentation/auth_provider.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  String? _lastSyncedLocaleCode;
  bool _accountLocaleHydrated = false;

  void _syncEasyLocalization(Locale target) {
    final easyLoc = EasyLocalization.of(context);
    if (easyLoc == null) return;
    if (easyLoc.locale.languageCode == target.languageCode) {
      _lastSyncedLocaleCode = target.languageCode;
      return;
    }
    if (_lastSyncedLocaleCode == target.languageCode) return;
    _lastSyncedLocaleCode = target.languageCode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.setLocale(target);
      }
    });
  }

  Future<void> _hydrateAccountLocale() async {
    final accountLang = await ref
        .read(pushNotificationServiceProvider)
        .fetchAndApplyAccountLocale();
    if (!mounted || accountLang == null) return;
    if (ref.read(authProvider).value != true) return;

    // Load EasyLocalization translations FIRST before updating Riverpod state
    // so MaterialApp never renders the new locale with stale translation JSON.
    final easyLoc = EasyLocalization.of(context);
    if (easyLoc != null && easyLoc.locale.languageCode != accountLang) {
      _lastSyncedLocaleCode = accountLang;
      await context.setLocale(Locale(accountLang));
      if (!mounted) return;
    }
    if (ref.read(appPreferencesProvider).locale.languageCode != accountLang) {
      await ref.read(appPreferencesProvider.notifier).setLocale(accountLang);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(globalMessageListenerProvider);
    final router = ref.watch(appRouterProvider);
    final appPreferences = ref.watch(appPreferencesProvider);
    final isAuthenticated = ref.watch(authProvider).value == true;

    if (isAuthenticated && !_accountLocaleHydrated) {
      _accountLocaleHydrated = true;
      unawaited(_hydrateAccountLocale());
    } else if (!isAuthenticated && _accountLocaleHydrated) {
      _accountLocaleHydrated = false;
    }

    ref.listen<AppPreferencesState>(appPreferencesProvider, (prev, next) {
      _syncEasyLocalization(next.locale);
      if (prev?.locale.languageCode != next.locale.languageCode) {
        ref
            .read(pushNotificationServiceProvider)
            .setLocalLocale(next.locale.languageCode);
      }
    });
    ref.listen<AsyncValue<bool>>(authProvider, (prev, next) {
      if (next.value == true && prev?.value != true) {
        _accountLocaleHydrated = true;
        unawaited(_hydrateAccountLocale());
      } else if (next.value != true && prev?.value == true) {
        _accountLocaleHydrated = false;
        ref.read(pushNotificationServiceProvider).clearAccountLocaleState();
      }
    });
    _syncEasyLocalization(appPreferences.locale);
    ref
        .read(pushNotificationServiceProvider)
        .setLocalLocale(appPreferences.locale.languageCode);

    return MaterialApp.router(
      title: 'OTLOB Driver',
      debugShowCheckedModeBanner: false,

      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        ...context.localizationDelegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: context.locale,

      theme: AppTextInteractionScope.applySelectionTheme(AppTheme.lightTheme),
      darkTheme: AppTextInteractionScope.applySelectionTheme(AppTheme.darkTheme),
      themeMode: appPreferences.themeMode,
      scrollBehavior: const AppScrollBehavior(),

      builder: (context, child) {
        final l10n = AppLocalizations.of(context)!;
        return AppWindowConstraintGuard(
          minWidth: 360.0,
          minHeight: 600.0,
          minTextScaleFactor: 0.85,
          maxTextScaleFactor: 1.3,
          child: LocationRequiredGate(
            title: l10n.locationRequiredTitle,
            message: l10n.locationRequiredMessage,
            buttonLabel: l10n.locationRequiredButton,
            child: AppTextInteractionScope(
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        );
      },

      routerConfig: router,
    );
  }
}

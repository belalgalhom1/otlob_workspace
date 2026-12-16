import 'dart:async';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_kit/ui_kit.dart' hide AppTheme;
import 'package:core/core.dart';

import 'core/providers/app_settings_provider.dart'; 
import 'core/providers/global_message_listener.dart';
import 'core/providers/global_order_listener.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/providers/auth_controller.dart';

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
    if (ref.read(authControllerProvider) != AuthStatus.authenticated) return;

    // Load EasyLocalization translations FIRST before updating Riverpod state
    // so MaterialApp never renders the new locale with stale translation JSON
    // (EasyLocalization's delegate has `shouldReload => false`).
    final easyLoc = EasyLocalization.of(context);
    if (easyLoc != null && easyLoc.locale.languageCode != accountLang) {
      _lastSyncedLocaleCode = accountLang;
      await context.setLocale(Locale(accountLang));
      if (!mounted) return;
    }
    if (ref.read(appSettingsProvider).languageCode != accountLang) {
      await ref.read(appSettingsProvider.notifier).changeLanguage(accountLang);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appSettings = ref.watch(appSettingsProvider);
    final router = ref.watch(appRouterProvider);
    final authStatus = ref.watch(authControllerProvider);

    final pushService = ref.read(pushNotificationServiceProvider);
    pushService.setLocalLocale(appSettings.languageCode);
    _syncEasyLocalization(Locale(appSettings.languageCode));

    if (authStatus == AuthStatus.authenticated && !_accountLocaleHydrated) {
      _accountLocaleHydrated = true;
      unawaited(_hydrateAccountLocale());
    } else if (authStatus != AuthStatus.authenticated && _accountLocaleHydrated) {
      _accountLocaleHydrated = false;
    }

    ref.listen<AppSettingsState>(appSettingsProvider, (prev, next) {
      if (prev?.languageCode != next.languageCode) {
        ref
            .read(pushNotificationServiceProvider)
            .setLocalLocale(next.languageCode);
        _syncEasyLocalization(Locale(next.languageCode));
      }
    });
    ref.listen<AuthStatus>(authControllerProvider, (prev, next) {
      if (next == AuthStatus.authenticated && prev != AuthStatus.authenticated) {
        _accountLocaleHydrated = true;
        unawaited(_hydrateAccountLocale());
      } else if (next != AuthStatus.authenticated &&
          prev == AuthStatus.authenticated) {
        _accountLocaleHydrated = false;
        ref.read(pushNotificationServiceProvider).clearAccountLocaleState();
      }
    });
    
    // Initialize global listeners
    ref.watch(globalMessageListenerProvider);
    ref.watch(globalOrderListenerProvider);

    return MaterialApp.router(
      title: 'OTLOB',
      debugShowCheckedModeBanner: false,

      localizationsDelegates: context.localizationDelegates,
      supportedLocales: context.supportedLocales,
      locale: context.locale,

      theme: AppTextInteractionScope.applySelectionTheme(AppTheme.lightTheme),
      darkTheme: AppTextInteractionScope.applySelectionTheme(AppTheme.darkTheme),
      themeMode: appSettings.themeMode,
      scrollBehavior: const AppScrollBehavior(),

      builder: (context, child) {
        return AppWindowConstraintGuard(
          minWidth: 360.0,
          minHeight: 600.0,
          minTextScaleFactor: 0.85,
          maxTextScaleFactor: 1.3,
          child: AppTextInteractionScope(
            child: Consumer(
              builder: (context, ref, _) {
                final isOnlineAsync = ref.watch(isOnlineStreamProvider);
                final isOnline = isOnlineAsync.asData?.value ?? true;
                return OfflineStatusBanner(
                  isOnline: isOnline,
                  child: child ?? const SizedBox.shrink(),
                );
              },
            ),
          ),
        );
      },

      routerConfig: router,
    );
  }
}

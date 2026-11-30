import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:ui_kit/ui_kit.dart';
import 'core/router/app_router.dart';
import 'core/providers/global_message_listener.dart';
import 'core/providers/app_preferences_provider.dart';

class App extends ConsumerStatefulWidget {
  const App({super.key});

  @override
  ConsumerState<App> createState() => _AppState();
}

class _AppState extends ConsumerState<App> {
  String? _lastSyncedLocaleCode;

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

  @override
  Widget build(BuildContext context) {
    ref.watch(globalMessageListenerProvider);
    final router = ref.watch(appRouterProvider);
    final appPreferences = ref.watch(appPreferencesProvider);

    ref.listen<AppPreferencesState>(appPreferencesProvider, (_, next) {
      _syncEasyLocalization(next.locale);
    });
    _syncEasyLocalization(appPreferences.locale);

    return MaterialApp.router(
      title: 'OTLOB Driver',
      debugShowCheckedModeBanner: false,

      localizationsDelegates: [
        ...AppLocalizations.localizationsDelegates,
        ...context.localizationDelegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: appPreferences.locale,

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

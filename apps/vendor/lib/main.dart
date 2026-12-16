import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/auth/presentation/login_screen.dart';
import 'package:vendor/features/auth/presentation/splash_screen.dart';
import 'package:vendor/features/auth/presentation/vendor_selection_screen.dart'
    as vendor_selection;
import 'package:vendor/features/dashboard/presentation/dashboard_screen.dart';
import 'package:vendor/features/legal/presentation/terms_acceptance_gate_screen.dart';
import 'package:vendor/features/legal/presentation/legal_document_viewer_page.dart';

import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:core/core.dart';

import 'package:vendor/features/auth/presentation/auth_provider.dart';
import 'package:vendor/features/auth/presentation/maintenance_screen.dart';
import 'package:vendor/features/auth/presentation/update_required_screen.dart';
import 'package:vendor/core/providers/global_order_listener.dart';
import 'package:vendor/core/providers/notification_router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Cap decoded bitmap cache to prevent RAM spikes & GC jank on mid-range phones.
  PaintingBinding.instance.imageCache
    ..maximumSize = 120
    ..maximumSizeBytes = 64 << 20;
  AndroidScrollCaptureBridge.ensureInitialized();
  await EasyLocalization.ensureInitialized();

  await EnvConfig.init();

  try {
    await Firebase.initializeApp();
    registerPushNotificationBackgroundHandler();
    await ensurePushNotificationChannel();
  } catch (e) {
    debugPrint('Firebase init failed: $e');
  }

  runApp(
    ProviderScope(
      child: EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar')],
        path: 'packages/core/assets/translations',
        fallbackLocale: const Locale('ar'),
        startLocale: const Locale('ar'),
        saveLocale: false,
        useOnlyLangCode: true,
        child: const OtlobAdminApp(),
      ),
    ),
  );
}

final routerProvider = Provider<GoRouter>((ref) {
  // Re-run redirects whenever auth changes so a mid-session expiry (the
  // unauthenticated event) actually routes the user to login.
  final authRefresh = ValueNotifier<int>(0);
  ref.listen(authProvider, (_, _) => authRefresh.value++);
  ref.onDispose(authRefresh.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: authRefresh,
    redirect: (context, state) {
      if (state.matchedLocation == '/maintenance' ||
          state.matchedLocation == '/update-required') {
        return null;
      }

      final authState = ref.read(authProvider);
      final isAuth = authState.value ?? false;
      final isGoingToLogin = state.matchedLocation == '/login';
      final isGoingToSplash = state.matchedLocation == '/splash';
      final isGoingToTerms = state.matchedLocation == '/terms-acceptance';
      final isGoingToLegal = state.matchedLocation.startsWith('/legal-document');

      if (isGoingToLegal) return null;
      if (authState.isLoading || authState.hasError) return null;

      if (!isAuth && !isGoingToLogin && !isGoingToSplash) {
        return '/login';
      }
      
      if (isAuth && isGoingToLogin) {
        return ref.read(vendorPostAuthRouteProvider);
      }

      if (isAuth && isGoingToTerms) {
        return null;
      }

      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          if (OtlobLoginEntranceCoordinator.shouldUseTransitionForPage(
            state.pageKey,
          )) {
            return CustomTransitionPage<void>(
              key: state.pageKey,
              transitionDuration:
                  OtlobSplashToLoginTransition.effectiveDuration(context),
              reverseTransitionDuration: Duration.zero,
              transitionsBuilder:
                  OtlobSplashToLoginTransition.buildPageTransition,
              child: const LoginScreen(),
            );
          }
          return MaterialPage<void>(
            key: state.pageKey,
            child: const LoginScreen(),
          );
        },
      ),
      GoRoute(
        path: '/maintenance',
        builder: (context, state) => const MaintenancePage(),
      ),
      GoRoute(
        path: '/update-required',
        builder: (context, state) => const UpdateRequiredPage(),
      ),
      GoRoute(
        path: '/select-vendor',
        builder: (context, state) =>
            const vendor_selection.VendorSelectionScreen(),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(
        path: '/terms-acceptance',
        builder: (context, state) => const TermsAcceptanceGateScreen(),
      ),
      GoRoute(
        path: '/legal-document',
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          return LegalDocumentViewerPage(
            type: extra['type'] as String? ?? 'TERMS_OF_USE',
            title: extra['title'] as String?,
          );
        },
      ),
    ],
  );
});

final rootScaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

class OtlobAdminApp extends ConsumerStatefulWidget {
  const OtlobAdminApp({super.key});

  @override
  ConsumerState<OtlobAdminApp> createState() => _OtlobAdminAppState();
}

class _OtlobAdminAppState extends ConsumerState<OtlobAdminApp> {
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
    if (ref.read(localeProvider).languageCode != accountLang) {
      await ref.read(localeProvider.notifier).setLanguage(accountLang);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeProvider);
    final themeMode = ref.watch(themeProvider);
    final router = ref.watch(routerProvider);
    final isAuthenticated = ref.watch(authProvider).value == true;

    if (isAuthenticated && !_accountLocaleHydrated) {
      _accountLocaleHydrated = true;
      unawaited(_hydrateAccountLocale());
    } else if (!isAuthenticated && _accountLocaleHydrated) {
      _accountLocaleHydrated = false;
    }

    ref.listen<Locale>(localeProvider, (prev, next) {
      _syncEasyLocalization(next);
      if (prev?.languageCode != next.languageCode) {
        ref
            .read(pushNotificationServiceProvider)
            .setLocalLocale(next.languageCode);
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
    _syncEasyLocalization(locale);
    ref.read(pushNotificationServiceProvider).setLocalLocale(locale.languageCode);

    // Instant order updates regardless of the visible tab / app focus
    ref.watch(globalOrderListenerProvider);

    return _NotificationTapListener(
      child: MaterialApp.router(
        title: 'Otlob Admin',
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        debugShowCheckedModeBanner: false,
        theme: AppTextInteractionScope.applySelectionTheme(
          AppTheme.lightTheme,
        ),
        darkTheme: AppTextInteractionScope.applySelectionTheme(
          AppTheme.darkTheme,
        ),
        themeMode: themeMode,
        routerConfig: router,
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
        localizationsDelegates: [
          ...AppLocalizations.localizationsDelegates,
          ...context.localizationDelegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: context.locale,
      ),
    );
  }
}

/// Catches notification taps from background AND terminated states and banks
/// them in [notificationRouterProvider]. The dashboard consumes the pending
/// route (switching tabs / pushing screens) once it is visible — which also
/// covers cold starts where the tap arrives before login.
class _NotificationTapListener extends ConsumerStatefulWidget {
  final Widget child;

  const _NotificationTapListener({required this.child});

  @override
  ConsumerState<_NotificationTapListener> createState() =>
      _NotificationTapListenerState();
}

class _NotificationTapListenerState
    extends ConsumerState<_NotificationTapListener> {
  StreamSubscription<dynamic>? _openedAppSub;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        final push = ref.read(pushNotificationServiceProvider);
        _openedAppSub = push.onMessageOpenedApp.listen((message) {
          if (!mounted) return;
          final data = message.data.map(
            (key, value) => MapEntry(key, value?.toString() ?? ''),
          );
          ref.read(notificationRouterProvider.notifier).handleTap(data);
        });
        await push.ensureTapListenersInitialized();
        final initial = await push.getInitialMessage();
        if (initial != null && mounted) {
          final data = initial.data.map(
            (key, value) => MapEntry(key, value?.toString() ?? ''),
          );
          ref.read(notificationRouterProvider.notifier).handleTap(data);
        }
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _openedAppSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

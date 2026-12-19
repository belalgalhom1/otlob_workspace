import '../../features/legal/presentation/pages/terms_acceptance_gate_screen.dart';
import '../../features/legal/presentation/pages/legal_document_viewer_page.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:ui_kit/ui_kit.dart'
    show OtlobLoginEntranceCoordinator, OtlobSplashToLoginTransition;

import '../services/navigation_service.dart';
import '../../features/auth/presentation/providers/auth_controller.dart';
import '../../features/splash/presentation/pages/splash_screen.dart';
import '../../features/onboarding/presentation/pages/onboarding_screen.dart';
import '../../features/auth/presentation/pages/login_screen.dart';
import '../../features/auth/presentation/pages/register_screen.dart';
import '../../features/auth/presentation/pages/forgot_password_screen.dart';
import '../../features/auth/presentation/pages/verify_otp_screen.dart';
import '../../features/auth/presentation/pages/new_password_screen.dart';
import '../../features/home/presentation/pages/home_screen.dart';
import '../../features/home/presentation/pages/restaurant_detail_screen.dart';
import '../../features/home/presentation/pages/all_vendors_screen.dart';
import '../../features/cart/presentation/pages/cart_screen.dart';
import '../../features/cart/presentation/pages/checkout_screen.dart';
import '../../features/orders/presentation/pages/orders_screen.dart';
import '../../features/orders/presentation/pages/order_tracking_screen.dart';
import '../../features/orders/presentation/pages/custom_delivery_search_screen.dart';
import '../../features/orders/presentation/providers/custom_delivery_search_controller.dart';
import '../../features/profile/presentation/pages/profile_screen.dart';
import '../../features/notifications/presentation/pages/notifications_screen.dart';
import '../../features/profile/presentation/pages/addresses_screen.dart';
import '../../features/profile/presentation/pages/coin_history_screen.dart';
import '../../features/profile/presentation/pages/favorites_screen.dart';
import '../../features/profile/presentation/pages/register_partner_screen.dart';
import '../../features/home/presentation/pages/custom_delivery_screen.dart';
import '../../features/chat/presentation/pages/chat_screen.dart';
import '../../features/chat/presentation/pages/support_menu_screen.dart';
import '../../features/chat/presentation/pages/inbox_screen.dart';
import '../../features/splash/presentation/pages/maintenance_screen.dart';
import '../../features/splash/presentation/pages/update_required_screen.dart';
import '../../features/auth/presentation/pages/complete_phone_screen.dart';
import '../providers/app_settings_provider.dart';
import 'route_paths.dart';
import 'route_names.dart';

part 'app_router.g.dart';

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen<AuthStatus>(
      authControllerProvider,
      (_, _) => notifyListeners(),
    );
    _ref.listen<AppSettingsState>(
      appSettingsProvider,
      (_, _) => notifyListeners(),
    );
    _ref.listen<bool>(
      needsPhoneProvider,
      (_, _) => notifyListeners(),
    );
    _ref.listen<bool>(
      needsAddressProvider,
      (_, _) => notifyListeners(),
    );
    _ref.listen<bool>(
      needsTermsProvider,
      (_, _) => notifyListeners(),
    );
  }

  String? redirect(BuildContext context, GoRouterState state) {
    final authStatus = _ref.read(authControllerProvider);

    final path = state.matchedLocation.isNotEmpty
        ? state.matchedLocation
        : state.uri.path;

    // App-status gates manage themselves; never redirect away from them.
    if (path == RoutePaths.maintenance || path == RoutePaths.updateRequired) {
      return null;
    }

    // Legal documents viewer is always accessible (unauthenticated, during registration, or terms gate)
    if (path.startsWith(RoutePaths.legalViewer)) {
      return null;
    }

    // Phone gate: authenticated users without a phone number must complete it.
    if (authStatus == AuthStatus.authenticated &&
        path != RoutePaths.completePhone &&
        _ref.read(needsPhoneProvider)) {
      return RoutePaths.completePhone;
    }

    // Terms gate: authenticated users must accept current terms version
    if (authStatus == AuthStatus.authenticated &&
        path != RoutePaths.termsAcceptance &&
        path != RoutePaths.completePhone &&
        _ref.read(needsTermsProvider)) {
      return RoutePaths.termsAcceptance;
    }

    // Address gate: first login (or a fresh account) with no delivery
    // address must add one before continuing anywhere else.
    if (authStatus == AuthStatus.authenticated &&
        path != '/addresses' &&
        path != RoutePaths.completePhone &&
        path != RoutePaths.termsAcceptance &&
        _ref.read(needsAddressProvider)) {
      return '/addresses';
    }

    final isGoingToSplash = path == RoutePaths.splash;
    final isGoingToOnboarding = path == RoutePaths.onboarding;

    final isAuthRoute =
        path == RoutePaths.login ||
        path == RoutePaths.register ||
        path == RoutePaths.forgotPassword ||
        path == RoutePaths.verifyOtp ||
        path == RoutePaths.newPassword;

    if (authStatus == AuthStatus.initial) {
      return isGoingToSplash ? null : RoutePaths.splash;
    }

    final isPublicRoute = 
        path == RoutePaths.home || 
        path.startsWith('/vendor') || 
        path.startsWith('/all-vendors');

    if (authStatus == AuthStatus.unauthenticated) {
      if (isGoingToSplash || isGoingToOnboarding) {
        return RoutePaths.login;
      }
      if (!isAuthRoute && !isPublicRoute) {
        return '${RoutePaths.login}?redirect=${state.uri.path}';
      }
      return null;
    }

    if (authStatus == AuthStatus.unverified) {
      if (path != RoutePaths.verifyOtp && path != RoutePaths.login) {
        return RoutePaths.verifyOtp;
      }
      return null;
    }

    if (authStatus == AuthStatus.authenticated) {
      if (isAuthRoute ||
          isGoingToSplash ||
          isGoingToOnboarding ||
          (path == RoutePaths.termsAcceptance && !_ref.read(needsTermsProvider))) {
        final redirectUrl = state.uri.queryParameters['redirect'];
        if (redirectUrl != null && redirectUrl.isNotEmpty) {
          return redirectUrl;
        }
        return RoutePaths.home;
      }
    }

    return null;
  }
}

@Riverpod(keepAlive: true)
GoRouter appRouter(Ref ref) {
  final navigationService = ref.read(navigationServiceProvider);
  final routerNotifier = RouterNotifier(ref);
  ref.onDispose(routerNotifier.dispose);

  final router = GoRouter(
    navigatorKey: navigationService.navigatorKey,
    initialLocation: RoutePaths.splash,
    debugLogDiagnostics: kDebugMode,
    refreshListenable: routerNotifier,
    redirect: routerNotifier.redirect,
    routes: [
      GoRoute(
        path: RoutePaths.splash,
        name: RouteNames.splash,
        builder: (context, state) => const SplashScreen(),
      ),
      GoRoute(
        path: RoutePaths.maintenance,
        name: RouteNames.maintenance,
        builder: (context, state) => const MaintenancePage(),
      ),
      GoRoute(
        path: RoutePaths.updateRequired,
        name: RouteNames.updateRequired,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return UpdateRequiredPage(storeUrl: extra?['storeUrl']?.toString());
        },
      ),
      GoRoute(
        path: RoutePaths.completePhone,
        name: RouteNames.completePhone,
        builder: (context, state) => const CompletePhoneScreen(),
      ),
      GoRoute(
        path: RoutePaths.onboarding,
        name: RouteNames.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: RoutePaths.login,
        name: RouteNames.login,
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
        path: RoutePaths.register,
        name: RouteNames.register,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: RoutePaths.forgotPassword,
        name: RouteNames.forgotPassword,
        builder: (context, state) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: RoutePaths.verifyOtp,
        name: RouteNames.verifyOtp,
        builder: (context, state) {
          final args = state.extra as Map<String, dynamic>? ?? {};
          return VerifyOtpScreen(
            email: args['email'] ?? '',
            password: args['password'] ?? '',
            isPasswordReset: args['isPasswordReset'] ?? false,
          );
        },
      ),
      GoRoute(
        path: RoutePaths.newPassword,
        name: RouteNames.newPassword,
        builder: (context, state) {
          final args = state.extra as Map<String, dynamic>? ?? {};
          return NewPasswordScreen(
            email: args['email'] ?? '',
            otp: args['otp'] ?? '',
          );
        },
      ),
      GoRoute(
        path: RoutePaths.home,
        name: RouteNames.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/vendor',
        name: 'vendor',
        builder: (context, state) {
          final restaurant = state.extra as Map<String, dynamic>?;
          if (restaurant == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          return VendorDetailScreen(restaurant: restaurant);
        },
      ),
      GoRoute(
        path: '/all-vendors',
        name: 'all-vendors',
        builder: (context, state) {
          final type = state.extra as String? ?? 'restaurant';
          return AllVendorsScreen(type: type);
        },
      ),
      GoRoute(
        path: '/cart',
        name: 'cart',
        builder: (context, state) => const CartScreen(),
      ),
      GoRoute(
        path: '/checkout',
        name: 'checkout',
        builder: (context, state) {
          final extra = state.extra;
          if (extra is List<String>) {
            return CheckoutScreen(vendorIds: extra);
          } else if (extra is List) {
            return CheckoutScreen(vendorIds: extra.map((e) => e.toString()).toList());
          }
          final vendorId = extra as String?;
          return CheckoutScreen(vendorId: vendorId);
        },
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: '/notifications',
        name: 'notifications',
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/inbox',
        name: 'inbox',
        builder: (context, state) => const InboxScreen(),
      ),
      GoRoute(
        path: '/orders',
        name: 'orders',
        builder: (context, state) => const OrdersScreen(),
      ),
      GoRoute(
        path: RoutePaths.orderSearch,
        name: RouteNames.orderSearch,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final extra = state.extra;
          Map<String, dynamic>? initialOrder;
          if (extra is Map) {
            initialOrder = extra['order'] is Map
                ? Map<String, dynamic>.from(extra['order'] as Map)
                : (extra.containsKey('id')
                    ? Map<String, dynamic>.from(extra)
                    : null);
          }
          return CustomDeliverySearchScreen(
            key: ValueKey('order_search_$id'),
            orderId: id,
            initialOrder: initialOrder,
          );
        },
      ),
      GoRoute(
        path: '/order-tracking/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return OrderTrackingScreen(orderId: id);
        },
      ),
      GoRoute(
        path: '/custom-delivery',
        name: 'custom-delivery',
        builder: (context, state) {
          final draft =
              state.extra is CustomDeliveryDraft ? state.extra as CustomDeliveryDraft : null;
          return CustomDeliveryScreen(initialDraft: draft);
        },
      ),
      GoRoute(
        path: '/chat/:type/:id',
        name: 'chat',
        builder: (context, state) {
          final type = (state.pathParameters['type'] ?? 'support').toLowerCase();
          final id = state.pathParameters['id'] ?? '0';
          final extra = state.extra is Map
              ? Map<String, dynamic>.from(state.extra as Map)
              : null;
          final title = extra?['title']?.toString() ??
              (type == 'support'
                  ? 'Support'
                  : (type == 'order' ? 'Order' : 'Vendor'));
          final orderId = extra?['orderId']?.toString();
          return ChatScreen(
            key: ValueKey('chat_${type}_$id'),
            conversationId: id,
            type: type,
            title: title,
            orderId: orderId,
          );
        },
      ),

      GoRoute(
        path: '/addresses',
        name: 'addresses',
        builder: (context, state) => const AddressesScreen(),
      ),
      GoRoute(
        path: '/support-menu',
        name: 'support-menu',
        builder: (context, state) => const SupportMenuScreen(),
      ),
      GoRoute(
        path: '/coin-history',
        name: 'coinHistory',
        builder: (context, state) => const CoinHistoryScreen(),
      ),
      GoRoute(
        path: RoutePaths.favorites,
        name: RouteNames.favorites,
        builder: (context, state) => const FavoritesScreen(),
      ),
      GoRoute(
        path: RoutePaths.registerPartner,
        name: RouteNames.registerPartner,
        builder: (context, state) => const RegisterPartnerScreen(),
      ),
      GoRoute(
        path: RoutePaths.termsAcceptance,
        name: RouteNames.termsAcceptance,
        builder: (context, state) => const TermsAcceptanceGateScreen(),
      ),
      GoRoute(
        path: RoutePaths.legalViewer,
        name: RouteNames.legalViewer,
        builder: (context, state) {
          final extra = state.extra as Map<String, dynamic>? ?? {};
          final queryType = state.uri.queryParameters['type'];
          final queryTitle = state.uri.queryParameters['title'];
          return LegalDocumentViewerPage(
            type: extra['type']?.toString() ?? queryType ?? 'TERMS_OF_USE',
            initialTitle: extra['title']?.toString() ?? queryTitle,
          );
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
}

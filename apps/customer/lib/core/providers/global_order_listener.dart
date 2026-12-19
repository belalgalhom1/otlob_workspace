import 'dart:async';
import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:core/core.dart' hide tokenServiceProvider;
import 'package:data/data.dart'
    show
        SharedChatArgs,
        checkAppStatus,
        sharedChatProvider,
        sharedInboxCountsProvider,
        sharedInboxProvider,
        sharedNotificationsProvider,
        sharedPlatformSettingsRepositoryProvider;
import '../services/socket_service.dart';
import '../services/navigation_service.dart';
import '../services/token_service.dart';
import '../router/app_router.dart';
import '../router/route_paths.dart';
import '../theme/app_colors.dart';
import '../utils/error_utils.dart';
import 'platform_settings_provider.dart';
import '../../features/auth/presentation/providers/auth_controller.dart';
import '../../features/orders/presentation/providers/orders_provider.dart';
import '../../features/profile/presentation/providers/coin_history_provider.dart';

part 'global_order_listener.g.dart';

class _OrdersLifecycleObserver with WidgetsBindingObserver {
  final Future<void> Function() onResume;

  _OrdersLifecycleObserver({required this.onResume}) {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResume();
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }
}

@Riverpod(keepAlive: true)
class GlobalOrderListener extends _$GlobalOrderListener {
  StreamSubscription<dynamic>? _pushSub;
  StreamSubscription<dynamic>? _openedAppSub;
  StreamSubscription<PushActionOutcome>? _actionOutcomeSub;
  StreamSubscription<dynamic>? _statusSub;
  StreamSubscription<dynamic>? _fulfillmentSub;
  StreamSubscription<dynamic>? _assistProposedSub;
  StreamSubscription<dynamic>? _settingsSub;
  StreamSubscription<void>? _socketConnectSub;
  StreamSubscription<dynamic>? _connectivitySub;
  _OrdersLifecycleObserver? _lifecycleObserver;
  bool _tapListenersAttached = false;
  Map<String, dynamic>? _pendingOpenedPayload;
  VoidCallback? _routerListener;

  static const Set<String> _blockedRoutes = {
    RoutePaths.splash,
    RoutePaths.onboarding,
    RoutePaths.login,
    RoutePaths.register,
    RoutePaths.forgotPassword,
    RoutePaths.verifyOtp,
    RoutePaths.newPassword,
    RoutePaths.completePhone,
    RoutePaths.termsAcceptance,
    '/addresses',
    RoutePaths.maintenance,
    RoutePaths.updateRequired,
  };

  @override
  void build() {
    ref.onDispose(() {
      _pushSub?.cancel();
      _openedAppSub?.cancel();
      _actionOutcomeSub?.cancel();
      _statusSub?.cancel();
      _fulfillmentSub?.cancel();
      _assistProposedSub?.cancel();
      _settingsSub?.cancel();
      _socketConnectSub?.cancel();
      _connectivitySub?.cancel();
      _lifecycleObserver?.dispose();
      if (_routerListener != null) {
        try {
          ref.read(appRouterProvider).routerDelegate.removeListener(_routerListener!);
        } catch (_) {}
      }
    });

    if (!_tapListenersAttached) {
      _tapListenersAttached = true;
      unawaited(_attachTapListeners());
    }

    if (_routerListener == null) {
      try {
        final router = ref.read(appRouterProvider);
        _routerListener = _flushPendingOpenedPayload;
        router.routerDelegate.addListener(_routerListener!);
      } catch (_) {}
    }

    ref.listen<AuthStatus>(authControllerProvider, (prev, next) {
      if (prev == AuthStatus.authenticated && next == AuthStatus.unauthenticated) {
        _pendingOpenedPayload = null;
      } else if (next == AuthStatus.authenticated) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _flushPendingOpenedPayload());
      }
    });
    ref.listen<bool>(needsPhoneProvider, (_, _) => _flushPendingOpenedPayload());
    ref.listen<bool>(needsTermsProvider, (_, _) => _flushPendingOpenedPayload());
    ref.listen<bool>(needsAddressProvider, (_, _) => _flushPendingOpenedPayload());

    final authStatus = ref.watch(authControllerProvider);

    if (authStatus == AuthStatus.authenticated) {
      _init();
    } else {
      _disconnect();
    }

    return;
  }

  Future<void> _attachTapListeners() async {
    final push = ref.read(pushNotificationServiceProvider);
    _openedAppSub?.cancel();
    _openedAppSub = push.onMessageOpenedApp.listen(_handlePushOpened);
    try {
      await push.ensureTapListenersInitialized();
      final initial = await push.getInitialMessage();
      if (initial != null && ref.mounted) {
        _handlePushOpened(initial);
      }
    } catch (_) {}
  }

  void _disconnect() {
    _pushSub?.cancel();
    _pushSub = null;
    _actionOutcomeSub?.cancel();
    _actionOutcomeSub = null;
    _statusSub?.cancel();
    _statusSub = null;
    _fulfillmentSub?.cancel();
    _fulfillmentSub = null;
    _assistProposedSub?.cancel();
    _assistProposedSub = null;
    _settingsSub?.cancel();
    _settingsSub = null;
    _socketConnectSub?.cancel();
    _socketConnectSub = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
    _lifecycleObserver?.dispose();
    _lifecycleObserver = null;
    ref.read(socketServiceProvider).disconnect();
  }

  Future<void> _init() async {
    final socket = ref.read(socketServiceProvider);
    final tokenService = ref.read(tokenServiceProvider);
    final accessToken = await tokenService.getAccessToken();

    if (accessToken != null) {
      await socket.initSocket(accessToken);

      // --- Socket (survives re-auth thanks to onEvent controllers) ---
      _statusSub?.cancel();
      _statusSub = socket
          .onEvent(SocketEvent.orderStatus.eventName)
          .listen(_handleOrderStatusUpdate);

      _fulfillmentSub?.cancel();
      _fulfillmentSub = socket
          .onEvent(SocketEvent.orderFulfillmentUpdated.eventName)
          .listen(_handleOrderStatusUpdate);

      _assistProposedSub?.cancel();
      _assistProposedSub = socket
          .onEvent(SocketEvent.orderAssistProposed.eventName)
          .listen(_handleOrderStatusUpdate);

      _settingsSub?.cancel();
      _settingsSub = socket
          .onEvent(SocketEvent.platformSettingsUpdated.eventName)
          .listen((_) {
        ref.invalidate(platformSettingsProvider);
        unawaited(_checkAppGate());
      });

      _socketConnectSub?.cancel();
      _socketConnectSub = socket.onConnect.listen((_) {
        ref.read(ordersProvider.notifier).refresh();
        ref.invalidate(coinHistoryProvider);
        unawaited(_checkAppGate());
      });
      unawaited(_checkAppGate());
    }

    // --- Foreground FCM ---
    final push = ref.read(pushNotificationServiceProvider);
    _pushSub?.cancel();
    _pushSub = push.onMessage.listen((message) {
      final kind = (message.data['kind']?.toString().trim().toLowerCase() ?? '');
      if (kind == 'coins' ||
          message.data['route']?.toString().trim() == '/coin-history') {
        ref.invalidate(coinHistoryProvider);
        return;
      }
      final hasConvo =
          (message.data['conversationId']?.toString().trim() ?? '').isNotEmpty;
      if (!hasConvo && message.data['orderId'] != null) {
        _handleOrderStatusUpdate(message.data);
      }
    });

    // --- OS notification inline button actions (Reply / Mark read) ---
    _actionOutcomeSub?.cancel();
    _actionOutcomeSub = push.onActionOutcome.listen(_handlePushActionOutcome);

    // Flush any cold-start/pre-gate notification tap once router finishes gating.
    WidgetsBinding.instance.addPostFrameCallback((_) => _flushPendingOpenedPayload());

    // --- Hardware Internet Reconnection Listener ---
    _connectivitySub?.cancel();
    _connectivitySub = ref.read(connectivityServiceProvider).onConnectivityChanged.listen((isOnline) {
      if (isOnline) {
        debugPrint('🌐 Customer Global Order Listener: Hardware Internet Reconnected -> Syncing orders');
        _onResume();
      }
    });

    // --- App lifecycle: refresh on resume ---
    _lifecycleObserver?.dispose();
    _lifecycleObserver = _OrdersLifecycleObserver(onResume: _onResume);
  }

  Future<void> _checkAppGate() async {
    if (!ref.mounted) return;
    try {
      final status = await checkAppStatus(
        ref.read(sharedPlatformSettingsRepositoryProvider),
        appType: AppVersionCheckDtoAppTypeEnum.customer,
      ).timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
      if (!ref.mounted || status == null) return;
      if (status.maintenance) {
        ref.read(navigationServiceProvider).go(RoutePaths.maintenance);
        return;
      }
      if (status.mustUpdate) {
        ref.read(navigationServiceProvider).go(
          RoutePaths.updateRequired,
          extra: {'storeUrl': status.storeUrl},
        );
        return;
      }
      try {
        final currentLoc =
            ref.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;
        if (currentLoc == RoutePaths.updateRequired) {
          ref.read(navigationServiceProvider).go(RoutePaths.splash);
        }
      } catch (_) {}
    } catch (_) {}
  }

  // Called on every app resume.
  Future<void> _onResume() async {
    // Ensure the socket is live so any payment / order-status events that
    // landed while the app was backgrounded are not missed.
    await ref.read(socketServiceProvider).ensureConnected();

    unawaited(_checkAppGate());
    ref.invalidate(platformSettingsProvider);
    ref.invalidate(coinHistoryProvider);
    final orders = ref.read(ordersProvider.notifier);
    await orders.refresh();
  }

  void _handlePushActionOutcome(PushActionOutcome outcome) {
    if (!ref.mounted) return;
    ref.read(sharedNotificationsProvider.notifier).refresh();
    ref.read(sharedInboxCountsProvider.notifier).refresh();

    final convoId = outcome.payload.conversationId;
    if (outcome.success && convoId != null && convoId.isNotEmpty) {
      ref.read(sharedInboxProvider.notifier).refresh();
      final rawChatType = (outcome.payload.chatType ?? 'support').toLowerCase();
      final chatType = (rawChatType == 'order' ||
              rawChatType == 'direct' ||
              rawChatType == 'support' ||
              rawChatType == 'vendor')
          ? rawChatType
          : (outcome.payload.orderId != null ? 'order' : 'support');
      ref.invalidate(sharedChatProvider(SharedChatArgs(id: convoId, type: chatType)));
    }

    final navContext = ref.read(navigationServiceProvider).context;
    if (navContext == null) return;
    final messenger = ScaffoldMessenger.maybeOf(navContext);
    if (messenger == null) return;

    final isAr = Localizations.maybeLocaleOf(navContext)?.languageCode == 'ar';
    if (!outcome.success) {
      final msg = ErrorUtils.translate(
        navContext,
        outcome.errorKey ?? 'common_error_unknown',
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (outcome.kind == PushActionKind.chatReply) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(isAr ? 'تم إرسال الرد' : 'Reply sent'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  bool _canNavigateNow() {
    if (!ref.mounted) return false;
    if (ref.read(authControllerProvider) != AuthStatus.authenticated) {
      return false;
    }
    if (ref.read(needsPhoneProvider) ||
        ref.read(needsTermsProvider) ||
        ref.read(needsAddressProvider)) {
      return false;
    }
    try {
      final path =
          ref.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;
      if (_blockedRoutes.contains(path)) return false;
    } catch (_) {}
    return true;
  }

  void _flushPendingOpenedPayload() {
    final pending = _pendingOpenedPayload;
    if (pending == null || !_canNavigateNow()) return;
    _pendingOpenedPayload = null;
    _executePushOpened(pending);
  }

  void _handlePushOpened(dynamic message) {
    final raw = message is Map ? message : (message?.data as Map?);
    if (raw == null) return;
    final data = raw.map((k, v) => MapEntry(k.toString(), v));
    if (!_canNavigateNow()) {
      _pendingOpenedPayload = data;
      return;
    }
    _executePushOpened(data);
  }

  void _executePushOpened(Map<String, dynamic> data) {
    final parsed = ParsedNotificationPayload.fromMap(data);

    // Chat pushes for order conversations include BOTH `conversationId` and
    // `orderId` (see ChatListener.handleMessageSent), so check `conversationId`
    // first so tapping a chat message opens the conversation instead of order tracking.
    final conversationId = parsed.conversationId;
    final orderId = parsed.orderId;
    if (conversationId != null && conversationId.isNotEmpty) {
      final rawChatType = (parsed.chatType ?? parsed.type ?? 'support')
          .toString()
          .toLowerCase();
      final chatType = (rawChatType == 'order' ||
              rawChatType == 'direct' ||
              rawChatType == 'support' ||
              rawChatType == 'vendor')
          ? rawChatType
          : ((orderId != null && orderId.isNotEmpty) ? 'order' : 'support');
      final localizedTitle = BilingualHelper.getLocalizedTextStatic(
        isArabic: ref.read(pushNotificationServiceProvider).localeCode == 'ar',
        enText: parsed.title,
        arText: parsed.titleAr,
      );
      ref.read(navigationServiceProvider).push(
        '/chat/$chatType/$conversationId',
        extra: <String, dynamic>{
          if (localizedTitle.isNotEmpty) 'title': localizedTitle,
          if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
        },
      );
      return;
    }

    if (parsed.ticketId != null && parsed.ticketId!.isNotEmpty) {
      ref.read(navigationServiceProvider).push('/support-menu');
      return;
    }

    final route = parsed.route?.trim();
    if (parsed.kind?.toLowerCase() == 'partner_request_status') {
      ref.read(navigationServiceProvider).push(RoutePaths.registerPartner);
      return;
    }
    if (route == '/coin-history' || parsed.kind?.toLowerCase() == 'coins') {
      ref.invalidate(coinHistoryProvider);
      ref.read(navigationServiceProvider).push('/coin-history');
      return;
    }

    if (orderId != null && orderId.isNotEmpty) {
      // Update the list instantly, then navigate to the order-type-appropriate screen.
      _handleOrderStatusUpdate(data);
      final ordersState = ref.read(ordersProvider);
      Map<String, dynamic>? matchedOrder;
      for (final o in [...ordersState.activeOrders, ...ordersState.pastOrders]) {
        if (o['id']?.toString() == orderId) {
          matchedOrder = o;
          break;
        }
      }
      final rawType =
          (parsed.orderType ?? matchedOrder?['type'])?.toString().trim();
      final isNonStandard =
          OrderTypeHelper.resolve(rawType).isNonStandard;
      if (isNonStandard) {
        ref.read(navigationServiceProvider).go(
              '/order-search/$orderId',
              extra: matchedOrder,
            );
      } else {
        ref.read(navigationServiceProvider).go('/order-tracking/$orderId');
      }
      return;
    }

    if (route != null && route.startsWith('/')) {
      if (route == '/coin-history' ||
          route == '/support-menu' ||
          route == '/orders' ||
          route == '/notifications') {
        ref.read(navigationServiceProvider).push(route);
      }
    }
  }

  DateTime? _lastRefreshAt;

  void _handleOrderStatusUpdate(dynamic rawData) {
    if (rawData == null) return;

    Map<String, dynamic> data;
    if (rawData is Map) {
      data = Map<String, dynamic>.from(rawData);
    } else {
      return;
    }

    final orderId = data['orderId']?.toString();
    final status = data['newStatus']?.toString() ?? data['status']?.toString();

    if (orderId == null) return;

    // The backend stamps every status transition with a monotonic order
    // revision. Socket.IO (and the FCM fallback) can deliver an older
    // transition after a newer one, so drop anything below the highest
    // revision already applied for this order.
    final tracker = ref.read(orderRevisionTrackerProvider);
    final revision = orderRevisionOf(data);
    if (!tracker.accept(orderId, revision)) {
      debugPrint(
        'Order listener: dropping stale event for $orderId '
        '(revision $revision < ${tracker.latest(orderId)})',
      );
      return;
    }

    // Instantly reflect any status change in the orders list.
    final orders = ref.read(ordersProvider.notifier);
    if (status != null) {
      orders.updateOrderStatusFast(orderId, status);
    }
    final fulfillmentStatus = data['fulfillmentStatus']?.toString().toUpperCase();
    final upperStatus = status?.toUpperCase();
    if (upperStatus == 'DELIVERED' ||
        upperStatus == 'CANCELLED' ||
        upperStatus == 'REJECTED' ||
        fulfillmentStatus == 'REJECTED' ||
        fulfillmentStatus == 'CANCELLED') {
      ref.invalidate(coinHistoryProvider);
    }
    // Coalesce event bursts into at most one refresh per second.
    final now = DateTime.now();
    if (_lastRefreshAt != null &&
        now.difference(_lastRefreshAt!).inMilliseconds < 1000) {
      return;
    }
    _lastRefreshAt = now;
    orders.refresh();
  }
}
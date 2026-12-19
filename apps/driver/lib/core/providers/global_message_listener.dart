import 'dart:async';
import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core.dart';
import 'package:data/data.dart';
import 'package:ui_kit/ui_kit.dart' show AppColors;
import 'package:driver/core/services/location_service.dart';
import 'package:driver/core/providers/driver_dispatch_coordinator.dart';
import 'package:driver/core/providers/configuration_provider.dart';
import 'package:driver/core/utils/error_utils.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:driver/features/dashboard/presentation/driver_profile_provider.dart';
import 'package:driver/features/dashboard/presentation/dashboard_screen.dart'
    show pendingAssistOffersProvider;
import 'package:driver/features/order_execution/presentation/order_execution_provider.dart';
import 'package:driver/core/providers/driver_breaks_provider.dart';
import 'package:driver/features/auth/presentation/auth_provider.dart';
import 'package:driver/features/ranking/presentation/driver_ranking_provider.dart';
import 'package:driver/features/shifts/presentation/shifts_provider.dart';
import 'package:driver/features/wallet/presentation/wallet_provider.dart';
import 'package:driver/core/providers/notification_router.dart';
import 'package:driver/core/router/app_router.dart';
import 'package:driver/features/splash/presentation/splash_provider.dart'
    show updateStoreUrlProvider;

class _DispatchLifecycleObserver with WidgetsBindingObserver {
  final Future<void> Function() onResume;
  bool isResumed = true;

  _DispatchLifecycleObserver({required this.onResume}) {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    isResumed = state == AppLifecycleState.resumed;
    if (isResumed) {
      debugPrint('📱 Driver App Resumed: Checking pending dispatches via HTTP fallback');
      onResume();
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }
}

final globalMessageListenerProvider = Provider<void>((ref) {
  debugPrint('📦 [DRIVER-DISPATCH-3] globalMessageListenerProvider up');
  final socketService = ref.watch(coreSocketServiceProvider);
  final pushService = ref.watch(pushNotificationServiceProvider);

  // Read location service to initialize it
  ref.read(locationServiceProvider);

  final coordinator = ref.read(driverDispatchCoordinatorProvider);
  unawaited(pushService.ensureTapListenersInitialized());

  // Every subscription hangs off the socket/push services (which are keepAlive),
  // so a disposed provider must cancel them — otherwise events fire against a
  // dead Ref and throw "Cannot use the Ref ... after it has been disposed".
  final subscriptions = <StreamSubscription<dynamic>>[];

  // 1. WebSocket Dispatch Events
  subscriptions.add(socketService.onEvent(SocketEvent.dispatchIncoming).listen((eventData) {
    if (!ref.mounted) return;
    debugPrint('Global listener: Received dispatchIncoming -> $eventData');
    if (eventData is Map) {
      coordinator.showDispatchModal(Map<String, dynamic>.from(eventData));
    }
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.dispatchCancelled).listen((eventData) {
    if (!ref.mounted) return;
    debugPrint('Global listener: Received dispatchCancelled -> $eventData');
    final dispatchId = eventData is Map ? (eventData['dispatchId'] ?? eventData['id'])?.toString() : null;
    coordinator.dismissDispatchModal(dispatchId);
    if (dispatchId != null && dispatchId.isNotEmpty) {
      unawaited(pushService.cancelNotificationByTag('dispatch_$dispatchId'));
    }
  }));

  Future<void> checkDriverAppGate() async {
    if (!ref.mounted) return;
    try {
      final status = await checkAppStatus(
        ref.read(sharedPlatformSettingsRepositoryProvider),
        appType: AppVersionCheckDtoAppTypeEnum.driver,
      ).timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
      if (!ref.mounted || status == null) return;
      if (status.maintenance) {
        ref.read(appRouterProvider).go('/maintenance');
        return;
      }
      if (status.mustUpdate) {
        ref.read(updateStoreUrlProvider.notifier).set(status.storeUrl);
        ref.read(appRouterProvider).go('/update-required');
        return;
      }
      try {
        final currentLoc =
            ref.read(appRouterProvider).routerDelegate.currentConfiguration.uri.path;
        if (currentLoc == '/update-required') {
          ref.read(appRouterProvider).go('/');
        }
      } catch (_) {}
    } catch (_) {}
  }

  // 1b. Platform settings live updates (vendor saved settings -> refresh config)
  subscriptions.add(socketService
      .onEvent(SocketEvent.platformSettingsUpdated)
      .listen((eventData) {
    if (!ref.mounted) return;
    debugPrint('Global listener: platformSettingsUpdated -> refreshing configuration');
    ref.invalidate(configurationProvider);
    unawaited(checkDriverAppGate());
  }));

  // 1c. Wallet adjustment, Break, and Assist/Order notifications.
  subscriptions.add(socketService.onEvent(SocketEvent.notificationNew).listen((eventData) {
    if (!ref.mounted) return;
    final data = eventData is Map ? eventData['data'] : null;
    if (data is! Map) return;
    if (DriverNotificationRouter.isWalletPayload(data)) {
      debugPrint('Global listener: wallet_topup notification -> refreshing wallet & profile');
      ref.invalidate(driverWalletProvider);
      ref.invalidate(driverProfileProvider);
      return;
    }
    final kind = data['kind']?.toString();
    final action = data['action']?.toString();
    final reason = data['reason']?.toString();
    if (reason == 'SETTLEMENT_REQUIRED' ||
        reason == 'UNPAID_COMMISSION' ||
        kind == 'wallet_topup' ||
        data['topUpRequestId'] != null) {
      ref.invalidate(driverProfileProvider);
      ref.invalidate(driverWalletProvider);
      return;
    }
    if (kind == 'break') {
      debugPrint('Global listener: break notification -> refreshing breaks overview');
      ref.invalidate(breaksOverviewProvider);
      if (action == 'approved' ||
          action == 'granted' ||
          action == 'auto_ended' ||
          action == 'ended_by_admin') {
        ref.invalidate(driverProfileProvider);
      }
      return;
    }
    if (kind == 'driver_ranking' || kind == 'driver_rank_updated') {
      ref.invalidate(driverProfileProvider);
      ref.invalidate(driverRankingSummaryProvider);
      return;
    }
    if (action == 'assist_offer') {
      ref.invalidate(pendingAssistOffersProvider);
    } else if (data['orderId'] != null) {
      ref.invalidate(pendingAssistOffersProvider);
      ref.read(orderExecutionProvider.notifier).refresh();
    }
  }));

  // 1d. Assist offer & assignment realtime events.
  subscriptions.add(socketService.onEvent(SocketEvent.assistOffer).listen((_) {
    if (!ref.mounted) return;
    ref.invalidate(pendingAssistOffersProvider);
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.orderAssigned).listen((_) {
    if (!ref.mounted) return;
    ref.invalidate(driverProfileProvider);
    ref.invalidate(pendingAssistOffersProvider);
    ref.read(orderExecutionProvider.notifier).refresh();
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.orderAssistDecided).listen((_) {
    if (!ref.mounted) return;
    ref.read(orderExecutionProvider.notifier).refresh();
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.orderAssistTimedOut).listen((_) {
    if (!ref.mounted) return;
    ref.invalidate(pendingAssistOffersProvider);
    ref.read(orderExecutionProvider.notifier).refresh();
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.driverRankUpdated).listen((_) {
    if (!ref.mounted) return;
    debugPrint('Global listener: driverRankUpdated -> refreshing driver profile & ranking summary');
    ref.invalidate(driverProfileProvider);
    ref.invalidate(driverRankingSummaryProvider);
  }));

  subscriptions.add(socketService.onEvent(SocketEvent.driverStatusChanged).listen((_) {
    if (!ref.mounted) return;
    debugPrint('Global listener: driverStatusChanged -> refreshing driver profile');
    ref.invalidate(driverProfileProvider);
    ref.invalidate(breaksOverviewProvider);
  }));

  bool isAuthenticatedSession() =>
      ref.mounted && ref.read(authProvider).value == true;

  // 2. WebSocket Reconnection Fallback
  subscriptions.add(socketService.onConnect.listen((_) {
    if (!ref.mounted || !isAuthenticatedSession()) return;
    debugPrint('Global listener: Socket connected/reconnected -> Checking pending dispatches & active order');
    ref.invalidate(configurationProvider);
    unawaited(checkDriverAppGate());
    unawaited(pushService.ensureTokenRegistered());
    coordinator.checkPendingDispatches(checkOnline: false);
    ref.read(orderExecutionProvider.notifier).refresh();
  }));

  // 3. App Lifecycle Resume Fallback
  final lifecycleObserver = _DispatchLifecycleObserver(
    onResume: () async {
      if (!ref.mounted) return;
      ref.invalidate(configurationProvider);
      unawaited(checkDriverAppGate());
      if (!isAuthenticatedSession()) return;
      debugPrint('📱 Driver App Resumed: Reconnecting + checking pending dispatches & active order');
      unawaited(pushService.ensureTokenRegistered());
      // Break and adjustment decisions may have landed while backgrounded.
      ref.invalidate(breaksOverviewProvider);
      ref.invalidate(driverRankingSummaryProvider);
      ref.invalidate(driverWalletProvider);
      // Make sure the socket and GPS stream are up again so live dispatch
      // events keep flowing instead of relying only on the HTTP fallback.
      final profileValue = ref.read(driverProfileProvider).value;
      if (profileValue is Map) {
        final data = profileValue['data'] is Map
            ? profileValue['data']
            : profileValue;
        final status = data['status']?.toString();
        if (status == 'ONLINE' || status == 'ON_DELIVERY' || status == 'BUSY') {
          ref.read(coreSocketServiceProvider).connect();
          ref.read(locationServiceProvider).startTracking();
        }
      }
      await coordinator.checkPendingDispatches(checkOnline: false);
      if (ref.mounted && isAuthenticatedSession()) {
        await ref.read(orderExecutionProvider.notifier).refresh();
      }
    },
  );

  void consumePendingNavigation() {
    if (!ref.mounted || !isAuthenticatedSession()) return;
    final router = ref.read(appRouterProvider);
    final currentPath = router.routerDelegate.currentConfiguration.uri.path;
    const blockedPaths = {
      '/',
      '/login',
      '/terms-acceptance',
      '/maintenance',
      '/update-required',
    };
    if (blockedPaths.contains(currentPath)) return;

    final pending = ref.read(driverNotificationRouterProvider);
    if (pending == null) return;
    ref.read(driverNotificationRouterProvider.notifier).clear();

    switch (pending.destination) {
      case DriverNotificationDestination.wallet:
        ref.invalidate(driverWalletProvider);
        ref.invalidate(driverProfileProvider);
        ref.invalidate(sharedNotificationsProvider);
        if (currentPath == '/wallet') {
          return;
        }
        if (currentPath == '/dashboard') {
          ref.read(driverDashboardTabProvider.notifier).setTab(1);
        } else {
          router.push('/wallet');
        }
        return;
      case DriverNotificationDestination.chat:
        if (pending.id != null && pending.id!.isNotEmpty) {
          final isAr =
              ref.read(pushNotificationServiceProvider).localeCode == 'ar';
          final localizedTitle = BilingualHelper.getLocalizedTextStatic(
            isArabic: isAr,
            enText: pending.title,
            arText: pending.titleAr,
          );
          router.push(
            '/chat/${pending.id}',
            extra: <String, dynamic>{
              'type': pending.chatType ?? 'order',
              if (localizedTitle.isNotEmpty) 'title': localizedTitle,
            },
          );
        }
        return;
      case DriverNotificationDestination.order:
        ref.read(orderExecutionProvider.notifier).refresh();
        if (pending.id != null && pending.id!.isNotEmpty) {
          ref.read(orderExecutionProvider.notifier).selectOrder(pending.id!);
        }
        if (currentPath != '/order-execution') {
          router.go('/order-execution');
        }
        return;
      case DriverNotificationDestination.shifts:
        ref.invalidate(driverShiftsProvider);
        if (currentPath != '/shifts') {
          router.push('/shifts');
        }
        return;
      case DriverNotificationDestination.breaks:
        ref.invalidate(breaksOverviewProvider);
        if (currentPath != '/breaks') {
          router.push('/breaks');
        }
        return;
      case DriverNotificationDestination.ranking:
        ref.invalidate(driverRankingSummaryProvider);
        if (currentPath != '/ranking') {
          router.push('/ranking');
        }
        return;
      case DriverNotificationDestination.notifications:
        ref.invalidate(sharedNotificationsProvider);
        if (currentPath != '/notifications') {
          router.push('/notifications');
        }
        return;
      case DriverNotificationDestination.dashboard:
        coordinator.checkPendingDispatches(checkOnline: false);
        ref.invalidate(pendingAssistOffersProvider);
        ref.read(driverDashboardTabProvider.notifier).setTab(0);
        if (currentPath != '/dashboard') {
          router.go('/dashboard');
        }
        return;
    }
  }

  final router = ref.read(appRouterProvider);
  void onRouteChanged() {
    if (!ref.mounted) return;
    consumePendingNavigation();
  }
  router.routerDelegate.addListener(onRouteChanged);

  void handlePushData(Map<String, dynamic> data, {bool navigate = false}) {
    if (DriverNotificationRouter.isWalletPayload(data)) {
      if (isAuthenticatedSession()) {
        ref.invalidate(driverWalletProvider);
        ref.invalidate(driverProfileProvider);
        ref.invalidate(sharedNotificationsProvider);
      }
      if (navigate) {
        ref.read(driverNotificationRouterProvider.notifier).handleTap(data);
        consumePendingNavigation();
      }
      return;
    }
    if (data['type'] == 'DISPATCH' || data.containsKey('dispatchId')) {
      if (isAuthenticatedSession()) {
        coordinator.checkPendingDispatches(checkOnline: false);
      } else if (navigate) {
        ref.read(driverNotificationRouterProvider.notifier).handleTap(data);
      }
      return;
    }
    final parsed = ParsedNotificationPayload.fromMap(data);
    if (parsed.isAssistOffer) {
      if (isAuthenticatedSession()) {
        ref.invalidate(pendingAssistOffersProvider);
        if (navigate) {
          final currentPath = router.routerDelegate.currentConfiguration.uri.path;
          if (currentPath != '/' &&
              currentPath != '/login' &&
              currentPath != '/terms-acceptance' &&
              currentPath != '/dashboard') {
            ref.read(driverDashboardTabProvider.notifier).setTab(0);
            router.go('/dashboard');
          } else if (currentPath == '/' ||
              currentPath == '/login' ||
              currentPath == '/terms-acceptance') {
            ref.read(driverNotificationRouterProvider.notifier).handleTap(data);
          }
        }
      } else if (navigate) {
        ref.read(driverNotificationRouterProvider.notifier).handleTap(data);
      }
      return;
    }

    if (navigate) {
      final banked =
          ref.read(driverNotificationRouterProvider.notifier).handleTap(data);
      if (banked) {
        consumePendingNavigation();
      }
    } else if ((data['orderId']?.toString().trim() ?? '').isNotEmpty &&
        isAuthenticatedSession()) {
      ref.read(orderExecutionProvider.notifier).refresh();
    }
  }

  void navigateToAcceptedOrder(String? orderId) {
    ref.invalidate(driverProfileProvider);
    unawaited(
      ref.read(orderExecutionProvider.notifier).refresh().then((_) {
        if (!ref.mounted) return;
        final currentPath =
            router.routerDelegate.currentConfiguration.uri.path;
        const blocked = {
          '/',
          '/login',
          '/terms-acceptance',
          '/maintenance',
          '/update-required',
        };
        if (!isAuthenticatedSession() || blocked.contains(currentPath)) {
          ref.read(driverNotificationRouterProvider.notifier).setRoute(
                DriverPendingNotificationRoute(
                  destination: DriverNotificationDestination.order,
                  id: orderId,
                ),
              );
          return;
        }
        if (orderId != null && orderId.isNotEmpty) {
          ref.read(orderExecutionProvider.notifier).selectOrder(orderId);
        }
        if (currentPath != '/order-execution') {
          router.go('/order-execution');
        }
      }),
    );
  }

  void handlePushActionOutcome(PushActionOutcome outcome) {
    if (!ref.mounted) return;
    if (isAuthenticatedSession()) {
      ref.read(sharedNotificationsProvider.notifier).refresh();
      ref.read(sharedInboxCountsProvider.notifier).refresh();
    }

    if (outcome.success) {
      switch (outcome.kind) {
        case PushActionKind.dispatchAccept:
          coordinator.dismissDispatchModal(outcome.payload.dispatchId);
          navigateToAcceptedOrder(outcome.payload.orderId);
          break;
        case PushActionKind.dispatchDecline:
          coordinator.dismissDispatchModal(outcome.payload.dispatchId);
          break;
        case PushActionKind.assistAccept:
          ref.invalidate(pendingAssistOffersProvider);
          navigateToAcceptedOrder(outcome.payload.orderId);
          break;
        case PushActionKind.assistDecline:
          ref.invalidate(pendingAssistOffersProvider);
          break;
        case PushActionKind.chatReply:
          ref.read(sharedInboxProvider.notifier).refresh();
          final convoId = outcome.payload.conversationId;
          final orderId = outcome.payload.orderId;
          final chatType = (outcome.payload.chatType ?? 'order').toLowerCase();
          if (convoId != null && convoId.isNotEmpty) {
            ref.invalidate(
              sharedChatProvider(SharedChatArgs(id: convoId, type: chatType)),
            );
          }
          if (orderId != null && orderId.isNotEmpty && orderId != convoId) {
            ref.invalidate(
              sharedChatProvider(SharedChatArgs(id: orderId, type: chatType)),
            );
          }
          break;
        case PushActionKind.chatMarkRead:
          break;
      }
    }

    final navContext = rootNavigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(navContext);
    if (messenger == null) return;
    final l10n = AppLocalizations.of(navContext);

    if (!outcome.success) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            ErrorUtils.translate(
              navContext,
              outcome.errorKey ?? 'common_error_unknown',
            ),
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    String? feedbackText;
    switch (outcome.kind) {
      case PushActionKind.chatReply:
        feedbackText = l10n?.replySentMessage ?? 'Reply sent';
        break;
      case PushActionKind.dispatchAccept:
        feedbackText = l10n?.dispatchAcceptedMessage ?? 'Delivery accepted!';
        break;
      case PushActionKind.dispatchDecline:
        feedbackText = l10n?.dispatchDeclinedMessage ?? 'Delivery declined';
        break;
      case PushActionKind.assistAccept:
        feedbackText = l10n?.assistAcceptedMessage ?? 'Assist offer accepted!';
        break;
      case PushActionKind.assistDecline:
        feedbackText = l10n?.assistDeclinedMessage ?? 'Assist offer declined';
        break;
      case PushActionKind.chatMarkRead:
        feedbackText = null;
        break;
    }

    if (feedbackText != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(feedbackText),
          backgroundColor: outcome.kind == PushActionKind.dispatchDecline ||
                  outcome.kind == PushActionKind.assistDecline
              ? AppColors.info
              : AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  subscriptions.add(pushService.onActionOutcome.listen(handlePushActionOutcome));

  // 4. Background Push Notification Clicks & Cold Start Check
  subscriptions.add(pushService.onMessage.listen((message) {
    if (!ref.mounted || !isAuthenticatedSession()) return;
    debugPrint('Global listener: FCM foreground message -> ${message.data}');
    handlePushData(message.data);
  }));

  subscriptions.add(pushService.onMessageOpenedApp.listen((message) {
    if (!ref.mounted) return;
    debugPrint('Global listener: FCM opened app -> ${message.data}');
    handlePushData(message.data, navigate: true);
  }));

  pushService.getInitialMessage().then((message) {
    if (!ref.mounted) return;
    if (message != null) {
      debugPrint('Global listener: FCM cold start message -> ${message.data}');
      handlePushData(message.data, navigate: true);
    }
  });

  // 5. Online dispatch sweep: while ONLINE (or idle ON_DELIVERY), poll pending
  // dispatches every 10s. This catches dispatches that arrive while the app is
  // backgrounded or whose socket event was missed — it runs independently of
  // socket/lifecycle state, so switching back to the app surfaces the dispatch
  // within seconds even if every other path failed.
  Timer? dispatchSweepTimer;

  String? profileStatusOf(Object? profileData) {
    if (profileData is! Map) return null;
    final data = profileData['data'];
    return ((data is Map ? data : profileData)['status']?.toString());
  }

  void syncDispatchSweep(Object? profileData) {
    final status = profileStatusOf(profileData);
    final shouldRun =
        status == 'ONLINE' || status == 'ON_DELIVERY' || status == 'BUSY';
    if (shouldRun && dispatchSweepTimer == null) {
      debugPrint('📍 Dispatch sweep started (driver $status)');
      dispatchSweepTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!ref.mounted || !isAuthenticatedSession()) return;
        // No polling while backgrounded: socket push + resume check cover it,
        // and background HTTP polling just burns radio/battery.
        if (!lifecycleObserver.isResumed) return;
        // Skip HTTP sweep when a dispatch modal is already on screen.
        if (coordinator.currentShowingDispatchId != null) return;
        coordinator.checkPendingDispatches(checkOnline: false);
      });
    } else if (!shouldRun && dispatchSweepTimer != null) {
      debugPrint('📍 Dispatch sweep stopped (driver $status)');
      dispatchSweepTimer!.cancel();
      dispatchSweepTimer = null;
    }
  }

  syncDispatchSweep(ref.read(driverProfileProvider).value);
  final profileSub = ref.listen(driverProfileProvider, (prev, next) => syncDispatchSweep(next.value));

  // 5b. Hardware Internet Reconnection Listener:
  // When mobile data / Wi-Fi drops and then reconnects, immediately query
  // pending dispatches and sync order execution without waiting for next sweep tick.
  subscriptions.add(
    ref.read(connectivityServiceProvider).onConnectivityChanged.listen((isOnline) {
      if (!ref.mounted) return;
      if (isOnline) {
        ref.invalidate(configurationProvider);
        if (!isAuthenticatedSession()) return;
        debugPrint('🌐 Driver Global Listener: Hardware Internet Reconnected -> Checking dispatches & syncing state');
        ref.invalidate(breaksOverviewProvider);
        ref.invalidate(driverRankingSummaryProvider);
        coordinator.checkPendingDispatches(checkOnline: false);
        unawaited(ref.read(driverProfileProvider.notifier).fetchProfile());
        unawaited(ref.read(orderExecutionProvider.notifier).refresh());
      }
    }),
  );

  // 6. Order Status Events
  subscriptions.add(socketService.onEvent(SocketEvent.orderStatus).listen((eventData) {
    if (!ref.mounted) return;
    debugPrint('Global listener: Received orderStatus -> $eventData');
    if (eventData is! Map) return;

    // Reject transitions older than the revision already applied for this
    // order. Socket.IO does not guarantee ordering, so without this a delayed
    // event can move the execution screen back to a previous status.
    final eventOrderId = (eventData['orderId'] ?? eventData['id'])?.toString();
    if (eventOrderId != null) {
      final revisions = ref.read(orderRevisionTrackerProvider);
      final revision = orderRevisionOf(eventData);
      if (!revisions.accept(eventOrderId, revision)) {
        debugPrint(
          'Global listener: dropping stale orderStatus for $eventOrderId '
          '(revision $revision < ${revisions.latest(eventOrderId)})',
        );
        return;
      }
    }

    final newStatus = eventData['newStatus']?.toString() ?? eventData['status']?.toString() ?? '';

    if (newStatus == 'CANCELLED' || newStatus == 'DELIVERED') {
      ref.read(orderExecutionProvider.notifier).refresh();
      ref.invalidate(driverProfileProvider);
    } else {
      if (newStatus.isNotEmpty) {
        // Refresh the profile on delivery-bound statuses so LocationService can
        // switch to the fast delivery GPS rate as soon as the driver is on the way,
        // even when no other code refreshed the profile for this transition.
        const deliveryStatuses = {
          'DRIVER_ASSIGNED',
          'PENDING_PAYMENT',
          'PREPARING',
          'READY_FOR_PICKUP',
          'PARTIALLY_PICKED_UP',
          'PICKED_UP',
        };
        if (deliveryStatuses.contains(newStatus)) {
          ref.invalidate(driverProfileProvider);
        }
      }
      final orderExecution = ref.read(orderExecutionProvider);
      if (orderExecution.hasValue && orderExecution.value != null) {
        final orderId = orderExecution.value['id']?.toString();
        final updatedOrderId = eventData['orderId']?.toString() ?? eventData['id']?.toString();
        if (orderId != null && orderId == updatedOrderId) {
          if (eventData.containsKey('status') ||
              eventData.containsKey('newStatus') ||
              eventData.containsKey('paymentStatus')) {
            ref.read(orderExecutionProvider.notifier).handleSocketUpdate(
              Map<String, dynamic>.from(eventData),
            );
          } else {
            ref.invalidate(orderExecutionProvider);
          }
        }
      }
    }
  }));

  subscriptions.add(
    socketService.onEvent(SocketEvent.orderFulfillmentUpdated).listen((eventData) {
      if (!ref.mounted || eventData is! Map) return;
      ref
          .read(orderExecutionProvider.notifier)
          .handleFulfillmentSocketUpdate(Map<String, dynamic>.from(eventData));
    }),
  );

  ref.onDispose(() {
    router.routerDelegate.removeListener(onRouteChanged);
    for (final sub in subscriptions) {
      sub.cancel();
    }
    profileSub.close();
    lifecycleObserver.dispose();
    dispatchSweepTimer?.cancel();
  });
});
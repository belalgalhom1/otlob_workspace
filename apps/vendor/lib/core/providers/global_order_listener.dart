import 'dart:async';

import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:core/core.dart';
import 'package:ui_kit/ui_kit.dart' show AppColors;
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/features/auth/presentation/auth_provider.dart'
    show updateStoreUrlProvider;
import 'package:vendor/features/orders/presentation/orders_provider.dart';
import 'package:vendor/features/wallet/data/wallet_providers.dart';
import 'package:vendor/features/wallet/presentation/vendor_wallet_provider.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:vendor/main.dart' show rootScaffoldMessengerKey, routerProvider;

class _OrdersLifecycleObserver with WidgetsBindingObserver {
  final void Function() onResume;

  _OrdersLifecycleObserver({required this.onResume}) {
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      debugPrint('Vendor app resumed: refreshing orders');
      onResume();
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
  }
}

/// Global listener wired at the app root.
///
/// Keeps the orders page in sync regardless of which dashboard tab is open
/// or whether the app was in the background:
///   - socket `order.new`   -> sound/toast alert + fetch the list
///   - socket `order.status`/`order.fulfillment_updated`/`order.cancelled` ->
///     fast local status flip + coalesced fetch
///   - foreground FCM payloads fall back to the same handling when the
///     socket is disconnected
///   - app resume -> refetch so returning from background is always fresh
final globalOrderListenerProvider = Provider<void>((ref) {
  final socketService = ref.watch(socketServiceProvider);
  final pushService = ref.watch(pushNotificationServiceProvider);
  Timer? fetchDebounce;

  void fetchOrders({bool immediate = false}) {
    fetchDebounce?.cancel();
    if (immediate) {
      ref.read(ordersProvider.notifier).fetchOrders();
      return;
    }
    fetchDebounce = Timer(const Duration(milliseconds: 180), () {
      ref.read(ordersProvider.notifier).fetchOrders();
    });
  }

  void showOrderToast({required bool isNew, String? orderNumber}) {
    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null) return;
    final ctx = messenger.context;
    final isAr = Localizations.localeOf(ctx).languageCode == 'ar';
    final numSuffix =
        (orderNumber != null && orderNumber.isNotEmpty) ? ' #$orderNumber' : '';
    final message = isNew
        ? (isAr ? 'تم استلام طلب جديد$numSuffix' : 'New order received$numSuffix')
        : (isAr
            ? 'تم تحديث حالة الطلب$numSuffix'
            : 'Order status updated$numSuffix');
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
  }

  void handleOrderEvent(dynamic data) {
    if (data != null && data is Map && data['orderId'] != null) {
      final orderId = data['orderId'].toString();
      // Drop transitions the app has already moved past: Socket.IO and the FCM
      // fallback can replay an older revision after a newer one.
      final revisions = ref.read(orderRevisionTrackerProvider);
      final revision = orderRevisionOf(data);
      if (!revisions.accept(orderId, revision)) {
        debugPrint(
          'Vendor orders: dropping stale event for $orderId '
          '(revision $revision < ${revisions.latest(orderId)})',
        );
        return;
      }
      final fulfillmentStatus = data['fulfillmentStatus'];
      final fulfillmentId = data['fulfillmentId']?.toString();
      final newStatus =
          fulfillmentStatus ??
          data['newStatus'] ??
          data['status'] ??
          data['orderStatus'];
      if (newStatus != null) {
        ref
            .read(ordersProvider.notifier)
            .updateOrderStatusFast(
              orderId,
              newStatus.toString(),
              isFulfillmentDelta: fulfillmentStatus != null || fulfillmentId != null,
              fulfillmentId: fulfillmentId,
            );
      }
      fetchOrders();
    }
  }

  final orderNewSub = socketService
      .onEvent(SocketEvent.orderNew)
      .listen((data) {
    if (data is Map && data['orderId'] != null) {
      ref
          .read(orderRevisionTrackerProvider)
          .observe(data['orderId'].toString(), orderRevisionOf(data));
      IosAlertHelper.playAlert();
      showOrderToast(
        isNew: true,
        orderNumber: data['orderNumber']?.toString(),
      );
    }
    fetchOrders(immediate: true);
  });

  final orderStatusSub = socketService
      .onEvent(SocketEvent.orderStatus)
      .listen(handleOrderEvent);

  final orderFulfillmentSub = socketService
      .onEvent(SocketEvent.orderFulfillmentUpdated)
      .listen(handleOrderEvent);

  final orderAssignedSub = socketService
      .onEvent(SocketEvent.orderAssigned)
      .listen((_) => fetchOrders());

  final orderAssistProposedSub = socketService
      .onEvent(SocketEvent.orderAssistProposed)
      .listen((_) => fetchOrders());

  final orderAssistDecidedSub = socketService
      .onEvent(SocketEvent.orderAssistDecided)
      .listen((_) => fetchOrders());

  final orderAssistTimedOutSub = socketService
      .onEvent(SocketEvent.orderAssistTimedOut)
      .listen((_) => fetchOrders());

  void refreshTopUpIfNeeded(Map<dynamic, dynamic> rawData) {
    final nested = rawData['data'] is Map ? rawData['data'] as Map : rawData;
    final kind = (nested['kind'] ?? rawData['kind'] ?? '').toString().trim().toLowerCase();
    final route = (nested['route'] ?? rawData['route'] ?? '').toString().trim().toLowerCase();
    final type = (rawData['type'] ?? '').toString().trim().toUpperCase();
    final topUpId = (nested['topUpId'] ?? nested['requestId'] ?? rawData['topUpId'] ?? rawData['requestId'] ?? '')
        .toString()
        .trim();

    if (kind == 'vendor_wallet' || route == 'vendor_wallet') {
      ref.invalidate(vendorWalletDataProvider);
      ref.read(inboxCountsProvider.notifier).refresh();
    }

    if (kind == 'wallet_topup' ||
        route == 'wallet_topup_details' ||
        (type == 'PAYMENT' && topUpId.isNotEmpty)) {
      ref.invalidate(pendingTopUpsProvider);
      if (topUpId.isNotEmpty) {
        ref.invalidate(topUpDetailsProvider(topUpId));
      }
      ref.read(inboxCountsProvider.notifier).refresh();
    }
  }

  final notifNewSub = socketService
      .onEvent(SocketEvent.notificationNew)
      .listen((data) {
    if (data is Map) {
      refreshTopUpIfNeeded(data);
    }
  });

  final pushSub = pushService.onMessage.listen((message) {
    final kind = (message.data['kind'] ?? '').toString().trim().toLowerCase();
    final route = (message.data['route'] ?? '').toString().trim().toLowerCase();
    ref.invalidate(sharedNotificationsProvider);
    ref.read(inboxCountsProvider.notifier).refresh();
    if (kind == 'vendor_wallet' || route == 'vendor_wallet') {
      ref.invalidate(vendorWalletDataProvider);
      return;
    }
    if (kind == 'wallet_topup' || route == 'wallet_topup_details') {
      refreshTopUpIfNeeded(message.data);
      return;
    }

    final hasConvo =
        (message.data['conversationId']?.toString().trim() ?? '').isNotEmpty;
    if (hasConvo) return;
    if (message.data['orderId'] != null) {
      final orderId = message.data['orderId'].toString();
      final tracker = ref.read(orderRevisionTrackerProvider);
      final alreadyObservedBySocket = tracker.latest(orderId) != null;
      final eventType =
          (message.data['eventType'] ?? message.data['type'])
              ?.toString()
              .toUpperCase();
      if (!alreadyObservedBySocket &&
          (eventType == 'NEW_ORDER' || eventType == 'ORDER_NEW')) {
        IosAlertHelper.playAlert();
        showOrderToast(
          isNew: true,
          orderNumber: message.data['orderNumber']?.toString(),
        );
      }
      handleOrderEvent(message.data);
    }
  });

  final actionOutcomeSub =
      pushService.onActionOutcome.listen((PushActionOutcome outcome) {
    if (!ref.mounted) return;
    ref.read(sharedNotificationsProvider.notifier).refresh();
    ref.read(sharedInboxCountsProvider.notifier).refresh();
    if (outcome.success &&
        outcome.payload.conversationId != null &&
        outcome.payload.conversationId!.isNotEmpty) {
      ref.read(sharedInboxProvider.notifier).refresh();
    }

    final messenger = rootScaffoldMessengerKey.currentState;
    if (messenger == null || !messenger.mounted) return;
    final ctx = messenger.context;
    final l10n = AppLocalizations.of(ctx);
    final errorMsg = outcome.success
        ? null
        : ErrorUtils.translate(
            ctx,
            outcome.errorKey ?? 'common_error_unknown',
          );

    if (!outcome.success) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(errorMsg!),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (outcome.kind == PushActionKind.chatReply) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n?.replySentMessage ?? 'Reply sent'),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  });

  Future<void> checkVendorAppGate() async {
    if (!ref.mounted) return;
    try {
      final status = await checkAppStatus(
        ref.read(sharedPlatformSettingsRepositoryProvider),
        appType: AppVersionCheckDtoAppTypeEnum.vendor,
      ).timeout(const Duration(seconds: 4), onTimeout: () => null);
      if (!ref.mounted || status == null) return;
      if (status.mustUpdate) {
        ref.read(updateStoreUrlProvider.notifier).set(status.storeUrl);
        ref.read(routerProvider).go('/update-required');
        return;
      }
      try {
        final currentLoc =
            ref.read(routerProvider).routerDelegate.currentConfiguration.uri.path;
        if (currentLoc == '/update-required') {
          ref.read(routerProvider).go('/splash');
        }
      } catch (_) {}
    } catch (_) {}
  }

  final platformSettingsSub = socketService
      .onEvent(SocketEvent.platformSettingsUpdated)
      .listen((_) {
    unawaited(checkVendorAppGate());
  });

  final socketConnectSub = socketService.onConnect.listen((_) {
    fetchOrders(immediate: true);
    unawaited(pushService.ensureTokenRegistered());
    unawaited(checkVendorAppGate());
  });

  final lifecycleObserver = _OrdersLifecycleObserver(
    onResume: () {
      fetchOrders(immediate: true);
      unawaited(pushService.ensureTokenRegistered());
      unawaited(checkVendorAppGate());
    },
  );

  final connectivitySub = ref
      .read(connectivityServiceProvider)
      .onConnectivityChanged
      .listen((isOnline) {
    if (isOnline) {
      debugPrint('🌐 Vendor Global Order Listener: Hardware Internet Reconnected -> Fetching orders');
      fetchOrders(immediate: true);
    }
  });

  ref.onDispose(() {
    fetchDebounce?.cancel();
    orderNewSub.cancel();
    orderStatusSub.cancel();
    orderFulfillmentSub.cancel();
    orderAssignedSub.cancel();
    orderAssistProposedSub.cancel();
    orderAssistDecidedSub.cancel();
    orderAssistTimedOutSub.cancel();
    notifNewSub.cancel();
    pushSub.cancel();
    actionOutcomeSub.cancel();
    platformSettingsSub.cancel();
    socketConnectSub.cancel();
    connectivitySub.cancel();
    lifecycleObserver.dispose();
  });
});

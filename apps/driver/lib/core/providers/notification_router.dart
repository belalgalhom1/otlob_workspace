import 'package:core/core.dart' show ParsedNotificationPayload;
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum DriverNotificationDestination {
  wallet,
  chat,
  order,
  shifts,
  breaks,
  ranking,
  notifications,
  dashboard,
}

class DriverPendingNotificationRoute {
  final DriverNotificationDestination destination;
  final String? id;
  final String? chatType;
  final String? title;
  final String? titleAr;
  final String? topUpId;

  const DriverPendingNotificationRoute({
    required this.destination,
    this.id,
    this.chatType,
    this.title,
    this.titleAr,
    this.topUpId,
  });
}

/// Persists tapped push notifications across cold-start Splash / Auth / Suspended
/// transitions in the Driver App so taps are never dropped while auth settles.
class DriverNotificationRouter
    extends Notifier<DriverPendingNotificationRoute?> {
  @override
  DriverPendingNotificationRoute? build() => null;

  void setRoute(DriverPendingNotificationRoute? route) => state = route;

  void clear() => state = null;

  static bool isWalletPayload(Map<dynamic, dynamic> data) {
    final kind = (data['kind'] ?? '').toString().trim().toLowerCase();
    final route = (data['route'] ?? '').toString().trim().toLowerCase();
    final topUpId = (data['topUpId'] ?? '').toString().trim();
    final type = (data['type'] ?? '').toString().trim().toUpperCase();
    return kind == 'wallet_topup' ||
        route == '/wallet' ||
        route == 'wallet' ||
        topUpId.isNotEmpty ||
        (type == 'PAYMENT' &&
            ((data['requestId'] ?? '').toString().trim().isNotEmpty ||
                route.contains('wallet')));
  }

  /// Parses an FCM / local notification tap payload into a destination.
  /// Wallet adjustments are checked BEFORE order/assist `requestId` checks so
  /// adjustment notifications are never swallowed by the assist-offer branch.
  DriverPendingNotificationRoute? parseTapPayload(Map<dynamic, dynamic> data) {
    if (isWalletPayload(data)) {
      final topUpId =
          (data['topUpId'] ?? data['requestId'] ?? '').toString().trim();
      return DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.wallet,
        topUpId: topUpId.isNotEmpty ? topUpId : null,
      );
    }

    final normalized = data.map((k, v) => MapEntry(k.toString(), v));
    final parsed = ParsedNotificationPayload.fromMap(normalized);

    if (parsed.isDispatch || parsed.isAssistOffer) {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.dashboard,
      );
    }

    final conversationId = parsed.conversationId ?? '';
    final orderId = parsed.orderId ?? '';
    if (conversationId.isNotEmpty) {
      final rawChatType = (parsed.chatType ?? parsed.type ?? '').toLowerCase();
      final chatType = (rawChatType == 'order' ||
              rawChatType == 'support' ||
              rawChatType == 'vendor')
          ? rawChatType
          : (orderId.isNotEmpty ? 'order' : 'support');
      return DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.chat,
        id: conversationId,
        chatType: chatType,
        title: parsed.senderTitle ?? parsed.senderName ?? parsed.title,
        titleAr: parsed.senderTitleAr ?? parsed.titleAr,
      );
    }

    final kind = parsed.kind?.toLowerCase() ?? '';
    final typeUpper = parsed.type?.toUpperCase() ?? '';
    final reasonUpper =
        (normalized['reason'] ?? '').toString().trim().toUpperCase();
    if (kind == 'driver_status' &&
        (reasonUpper == 'UNPAID_COMMISSION' ||
            reasonUpper == 'SETTLEMENT_REQUIRED')) {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.wallet,
      );
    }
    if (kind == 'break' || parsed.breakId != null || parsed.route == '/breaks') {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.breaks,
      );
    }
    if (kind == 'shift' ||
        typeUpper.contains('SHIFT') ||
        parsed.shiftId != null ||
        parsed.shiftPoolId != null ||
        parsed.route == '/shifts') {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.shifts,
      );
    }
    if (kind == 'driver_ranking' ||
        kind == 'driver_rank_updated' ||
        parsed.route == '/ranking') {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.ranking,
      );
    }

    if (orderId.isNotEmpty && parsed.action != 'assist_offer') {
      return DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.order,
        id: orderId,
      );
    }

    if (parsed.ticketId != null && parsed.ticketId!.isNotEmpty) {
      return const DriverPendingNotificationRoute(
        destination: DriverNotificationDestination.notifications,
      );
    }

    return null;
  }

  bool handleTap(Map<dynamic, dynamic> data) {
    final parsed = parseTapPayload(data);
    if (parsed == null) return false;
    state = parsed;
    return true;
  }
}

final driverNotificationRouterProvider = NotifierProvider<
  DriverNotificationRouter,
  DriverPendingNotificationRoute?
>(DriverNotificationRouter.new);

class DriverDashboardTabNotifier extends Notifier<int> {
  @override
  int build() => 0;

  void setTab(int index) => state = index;
}

final driverDashboardTabProvider =
    NotifierProvider<DriverDashboardTabNotifier, int>(
      DriverDashboardTabNotifier.new,
    );

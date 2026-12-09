import 'package:api/api.dart';

enum OtlobNotificationCategory {
  chat('OTLOB_CHAT'),
  dispatch('OTLOB_DISPATCH'),
  assist('OTLOB_ASSIST'),
  order('OTLOB_ORDER'),
  payment('OTLOB_PAYMENT'),
  ticket('OTLOB_TICKET'),
  general('OTLOB_GENERAL');

  final String wireValue;
  const OtlobNotificationCategory(this.wireValue);

  static OtlobNotificationCategory? tryParse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final clean = raw.trim().toUpperCase();
    for (final value in OtlobNotificationCategory.values) {
      if (value.wireValue == clean || value.name.toUpperCase() == clean) {
        return value;
      }
    }
    return null;
  }
}

/// Canonical, strongly typed view of notification payload fields shared across
/// push delivery, background isolate actions, OS tap routing, and inbox cards.
class ParsedNotificationPayload {
  final Map<String, dynamic> raw;
  final OtlobNotificationCategory category;
  final String? notificationId;
  final String? kind;
  final String? type;
  final String? eventType;
  final String? action;
  final String? status;
  final String? route;
  final String? orderId;
  final String? orderNumber;
  final String? orderType;
  final String? vendorName;
  final String? vendorNameAr;
  final String? fulfillmentId;
  final String? deliveryGroupId;
  final String? dispatchId;
  final String? requestId;
  final String? topUpId;
  final String? transactionId;
  final String? ticketId;
  final String? ticketNumber;
  final String? shiftId;
  final String? shiftPoolId;
  final String? breakId;
  final String? conversationId;
  final String? chatType;
  final String? messageType;
  final String? mediaUrl;
  final String? sentAt;
  final String? senderId;
  final String? senderName;
  final String? senderTitle;
  final String? senderTitleAr;
  final String? senderAvatar;
  final String? estimatedEarnings;
  final String? distanceKm;
  final String? pickupLocationName;
  final String? dropoffLocationName;
  final String? proposedAssistFee;
  final String? expiresAt;
  final String? lang;
  final String? title;
  final String? titleAr;
  final String? body;
  final String? bodyAr;

  const ParsedNotificationPayload({
    required this.raw,
    required this.category,
    this.notificationId,
    this.kind,
    this.type,
    this.eventType,
    this.action,
    this.status,
    this.route,
    this.orderId,
    this.orderNumber,
    this.orderType,
    this.vendorName,
    this.vendorNameAr,
    this.fulfillmentId,
    this.deliveryGroupId,
    this.dispatchId,
    this.requestId,
    this.topUpId,
    this.transactionId,
    this.ticketId,
    this.ticketNumber,
    this.shiftId,
    this.shiftPoolId,
    this.breakId,
    this.conversationId,
    this.chatType,
    this.messageType,
    this.mediaUrl,
    this.sentAt,
    this.senderId,
    this.senderName,
    this.senderTitle,
    this.senderTitleAr,
    this.senderAvatar,
    this.estimatedEarnings,
    this.distanceKm,
    this.pickupLocationName,
    this.dropoffLocationName,
    this.proposedAssistFee,
    this.expiresAt,
    this.lang,
    this.title,
    this.titleAr,
    this.body,
    this.bodyAr,
  });

  factory ParsedNotificationPayload.fromNotificationItem(
    NotificationItemDto item,
  ) {
    final decoded = unwrapDataMap(item.data);
    if (!decoded.containsKey('type')) {
      decoded['type'] = item.type.name;
    }
    decoded.putIfAbsent('notificationId', () => item.id);
    decoded.putIfAbsent('title', () => item.title);
    if (item.titleAr != null) decoded.putIfAbsent('titleAr', () => item.titleAr);
    if (item.body != null) decoded.putIfAbsent('body', () => item.body);
    if (item.bodyAr != null) decoded.putIfAbsent('bodyAr', () => item.bodyAr);
    return ParsedNotificationPayload.fromMap(
      decoded,
      fallbackType: item.type.name,
      fallbackNotificationId: item.id,
    );
  }

  factory ParsedNotificationPayload.fromMap(
    Map<String, dynamic> map, {
    String? fallbackType,
    String? fallbackNotificationId,
  }) {
    final normalized = Map<String, dynamic>.from(map);
    final typeStr = _str(normalized, ['type']) ?? fallbackType;
    final dispatchId = _str(normalized, ['dispatchId', 'dispatch_id']);
    final requestId = _str(normalized, ['requestId', 'request_id']);
    final action = _str(normalized, ['action']);
    final kind = _str(normalized, ['kind']);
    final conversationId = _str(normalized, [
      'conversationId',
      'conversation_id',
    ]);
    final ticketId = _str(normalized, ['ticketId', 'ticket_id']);
    final orderId = _str(normalized, ['orderId', 'order_id']);
    final topUpId = _str(normalized, ['topUpId', 'topupId']);
    final transactionId = _str(normalized, ['transactionId', 'transaction_id']);

    final explicitCategory = OtlobNotificationCategory.tryParse(
      _str(normalized, ['category']),
    );
    final category = explicitCategory ??
        _inferCategory(
          rawType: typeStr,
          kind: kind,
          action: action,
          dispatchId: dispatchId,
          requestId: requestId,
          conversationId: conversationId,
          ticketId: ticketId,
          orderId: orderId,
          topUpId: topUpId,
          transactionId: transactionId,
        );

    return ParsedNotificationPayload(
      raw: normalized,
      category: category,
      notificationId: _str(normalized, ['notificationId', 'notification_id']) ??
          fallbackNotificationId,
      kind: kind,
      type: typeStr,
      eventType: _str(normalized, ['eventType', 'event_type']),
      action: action,
      status: _str(normalized, ['status']),
      route: _str(normalized, ['route']),
      orderId: orderId,
      orderNumber: _str(normalized, ['orderNumber', 'order_number']),
      orderType: _str(normalized, ['orderType', 'order_type']),
      vendorName: _str(normalized, ['vendorName', 'vendor_name']),
      vendorNameAr: _str(normalized, ['vendorNameAr', 'vendor_name_ar']),
      fulfillmentId: _str(normalized, ['fulfillmentId', 'fulfillment_id']),
      deliveryGroupId: _str(normalized, ['deliveryGroupId', 'delivery_group_id']),
      dispatchId: dispatchId,
      requestId: requestId,
      topUpId: topUpId,
      transactionId: transactionId,
      ticketId: ticketId,
      ticketNumber: _str(normalized, ['ticketNumber', 'ticket_number']),
      shiftId: _str(normalized, ['shiftId', 'shift_id']),
      shiftPoolId: _str(normalized, ['shiftPoolId', 'shift_pool_id']),
      breakId: _str(normalized, ['breakId', 'break_id']),
      conversationId: conversationId,
      chatType: _str(normalized, ['chatType', 'chat_type']),
      messageType: _str(normalized, ['messageType', 'message_type']),
      mediaUrl: _str(normalized, ['mediaUrl', 'media_url']),
      sentAt: _str(normalized, ['sentAt', 'sent_at']),
      senderId: _str(normalized, ['senderId', 'sender_id']),
      senderName: _str(normalized, ['senderName', 'sender_name']),
      senderTitle: _str(normalized, ['senderTitle', 'sender_title']),
      senderTitleAr: _str(normalized, ['senderTitleAr', 'sender_title_ar']),
      senderAvatar: _str(normalized, ['senderAvatar', 'sender_avatar']),
      estimatedEarnings: _str(normalized, ['estimatedEarnings']),
      distanceKm: _str(normalized, ['distanceKm']),
      pickupLocationName: _str(normalized, ['pickupLocationName']),
      dropoffLocationName: _str(normalized, ['dropoffLocationName']),
      proposedAssistFee: _str(normalized, ['proposedAssistFee']),
      expiresAt: _str(normalized, ['expiresAt']),
      lang: _str(normalized, ['lang']),
      title: _str(normalized, ['title']),
      titleAr: _str(normalized, ['titleAr', 'title_ar']),
      body: _str(normalized, ['body']),
      bodyAr: _str(normalized, ['bodyAr', 'body_ar']),
    );
  }

  bool get isChat =>
      category == OtlobNotificationCategory.chat ||
      (conversationId != null && conversationId!.isNotEmpty);

  bool get isDispatch =>
      (category == OtlobNotificationCategory.dispatch ||
          kind == 'dispatch' ||
          type?.toUpperCase() == 'DISPATCH') &&
      dispatchId != null &&
      dispatchId!.isNotEmpty;

  bool get isAssistOffer =>
      (category == OtlobNotificationCategory.assist ||
          action == 'assist_offer') &&
      requestId != null &&
      requestId!.isNotEmpty;

  bool get isAssistCustomerDecision =>
      action == 'assist_decision' && orderId != null && orderId!.isNotEmpty;

  bool get isCancelledOrder =>
      status?.toUpperCase() == 'CANCELLED' ||
      eventType?.toUpperCase() == 'ORDER_CANCELLED';

  bool get isActiveTrackableOrder {
    if (category != OtlobNotificationCategory.order) return false;
    if (orderId == null || orderId!.isEmpty) return false;
    if (isCancelledOrder) return false;
    final st = status?.toUpperCase();
    final ev = eventType?.toUpperCase();
    if (st == 'DELIVERED') return false;
    if (kind == 'stale_order_alert') return false;
    if (ev == 'ORDER_NEW' || ev == 'DRIVER_REASSIGNED_AWAY') return false;
    return true;
  }

  /// 5-step progress indicator values for active/delivered order lifecycle updates.
  ({int progress, int maxProgress})? get orderProgress {
    if (category != OtlobNotificationCategory.order) return null;
    if (isCancelledOrder) return null;
    final ev = eventType?.toUpperCase();
    if (kind == 'stale_order_alert' ||
        ev == 'ORDER_NEW' ||
        ev == 'DRIVER_REASSIGNED_AWAY') {
      return null;
    }
    final st = status?.toUpperCase();
    if (st == null || st.isEmpty) return null;

    final oType = orderType?.toUpperCase();
    final isRideOrCustom = oType == 'RIDE' || oType == 'CUSTOM_DELIVERY';
    if (isRideOrCustom) {
      switch (st) {
        case 'PENDING':
        case 'LOOKING_FOR_DRIVER':
        case 'PENDING_PAYMENT':
          return (progress: 1, maxProgress: 5);
        case 'DRIVER_ASSIGNED':
          return (progress: 2, maxProgress: 5);
        case 'READY_FOR_PICKUP':
          return (progress: 3, maxProgress: 5);
        case 'PICKED_UP':
        case 'PARTIALLY_PICKED_UP':
          return (progress: 4, maxProgress: 5);
        case 'DELIVERED':
          return (progress: 5, maxProgress: 5);
        default:
          return null;
      }
    }

    switch (st) {
      case 'PENDING':
      case 'LOOKING_FOR_DRIVER':
      case 'PENDING_PAYMENT':
      case 'ACCEPTED':
        return (progress: 1, maxProgress: 5);
      case 'PREPARING':
        return (progress: 2, maxProgress: 5);
      case 'READY_FOR_PICKUP':
      case 'DRIVER_ASSIGNED':
        return (progress: 3, maxProgress: 5);
      case 'PARTIALLY_PICKED_UP':
      case 'PICKED_UP':
        return (progress: 4, maxProgress: 5);
      case 'DELIVERED':
        return (progress: 5, maxProgress: 5);
      default:
        return null;
    }
  }

  bool get isImageMessage =>
      messageType?.toUpperCase() == 'IMAGE' &&
      mediaUrl != null &&
      mediaUrl!.trim().isNotEmpty;

  String? localizedSenderName({required bool isArabic}) {
    final candidates = isArabic
        ? [senderTitleAr, senderTitle, senderName, titleAr, title]
        : [senderTitle, senderName, title, senderTitleAr, titleAr];
    for (final c in candidates) {
      if (c != null && c.trim().isNotEmpty) return c.trim();
    }
    return null;
  }

  DateTime get resolvedTimestamp {
    if (sentAt != null && sentAt!.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(sentAt!.trim());
      if (parsed != null) return parsed.toLocal();
    }
    return DateTime.now();
  }

  String? notificationTag() {
    if (isDispatch && dispatchId != null) return 'dispatch_$dispatchId';
    if (isAssistOffer && requestId != null) return 'assist_offer_$requestId';
    final k = kind?.toLowerCase();
    if (k == 'assist_request' && requestId != null && requestId!.isNotEmpty) {
      return 'assist_req_$requestId';
    }
    if (conversationId != null && conversationId!.isNotEmpty) {
      return 'chat_$conversationId';
    }
    if (ticketId != null && ticketId!.isNotEmpty) return 'ticket_$ticketId';
    if (k == 'assist' && orderId != null && orderId!.isNotEmpty) {
      return 'order_${orderId}_assist';
    }
    if (k == 'stale_order_alert' && orderId != null && orderId!.isNotEmpty) {
      final alertReason = _str(raw, ['alertReason', 'alert_reason']);
      return (alertReason != null && alertReason.isNotEmpty)
          ? 'stale_order_${orderId}_$alertReason'
          : 'stale_order_$orderId';
    }
    if (k == 'coins' && orderId != null && orderId!.isNotEmpty) {
      return 'coins_$orderId';
    }
    if (orderId != null && orderId!.isNotEmpty) return 'order_$orderId';
    if (shiftId != null && shiftId!.isNotEmpty) return 'shift_$shiftId';
    if (shiftPoolId != null && shiftPoolId!.isNotEmpty) {
      return 'shift_waitlist_$shiftPoolId';
    }
    if (breakId != null && breakId!.isNotEmpty) return 'break_$breakId';
    if (topUpId != null && topUpId!.isNotEmpty) return 'wallet_topup_$topUpId';
    if (transactionId != null && transactionId!.isNotEmpty) {
      if (k == 'vendor_wallet') return 'vendor_wallet_$transactionId';
      if (k == 'driver_wallet') return 'driver_wallet_$transactionId';
      return 'driver_manager_payout_$transactionId';
    }
    return notificationId;
  }

  int localNotificationId([String? fallbackMessageId]) {
    final key = notificationTag() ?? fallbackMessageId;
    if (key != null && key.isNotEmpty) {
      return key.hashCode & 0x7fffffff;
    }
    return DateTime.now().millisecondsSinceEpoch.remainder(100000);
  }

  int? remainingTtlMillis() {
    if (expiresAt == null) return null;
    final dt = DateTime.tryParse(expiresAt!);
    if (dt == null) return null;
    final diff = dt.toUtc().difference(DateTime.now().toUtc()).inMilliseconds;
    return diff > 0 ? diff : 1000;
  }

  static Map<String, dynamic> unwrapDataMap(dynamic source) {
    if (source == null) return <String, dynamic>{};
    dynamic current = source;
    for (var depth = 0; depth < 3 && current != null; depth++) {
      if (current is Map) {
        return current.map((k, v) => MapEntry(k.toString(), _unwrapValue(v)));
      }
      var unwrapped = false;
      try {
        final dynamic innerValue = current.value;
        if (innerValue != null && !identical(innerValue, current)) {
          current = innerValue;
          unwrapped = true;
        }
      } catch (_) {}
      if (unwrapped) continue;
      try {
        final dynamic asMap = current.toMap();
        if (asMap is Map) {
          current = asMap;
          unwrapped = true;
        }
      } catch (_) {}
      if (!unwrapped) break;
    }
    return <String, dynamic>{};
  }

  static dynamic _unwrapValue(dynamic val) {
    if (val == null || val is String || val is num || val is bool) return val;
    if (val is Map) {
      return val.map((k, v) => MapEntry(k.toString(), _unwrapValue(v)));
    }
    if (val is List) {
      return val.map(_unwrapValue).toList();
    }
    try {
      final dynamic inner = val.value;
      if (inner != null && !identical(inner, val)) {
        return _unwrapValue(inner);
      }
    } catch (_) {}
    try {
      final dynamic asMap = val.toMap();
      if (asMap is Map) {
        return _unwrapValue(asMap);
      }
    } catch (_) {}
    return val;
  }

  static OtlobNotificationCategory _inferCategory({
    String? rawType,
    String? kind,
    String? action,
    String? dispatchId,
    String? requestId,
    String? conversationId,
    String? ticketId,
    String? orderId,
    String? topUpId,
    String? transactionId,
  }) {
    final normalizedType = rawType?.trim().toUpperCase() ?? '';
    final normalizedKind = kind?.trim().toLowerCase() ?? '';
    if (dispatchId != null ||
        normalizedKind == 'dispatch' ||
        normalizedType == 'DISPATCH') {
      return OtlobNotificationCategory.dispatch;
    }
    if (action == 'assist_offer') {
      return OtlobNotificationCategory.assist;
    }
    if (normalizedType == 'CHAT_MESSAGE' || conversationId != null) {
      return OtlobNotificationCategory.chat;
    }
    if (normalizedType == 'TICKET_UPDATE' ||
        normalizedKind == 'ticket' ||
        ticketId != null) {
      return OtlobNotificationCategory.ticket;
    }
    if (normalizedType == 'PAYMENT' ||
        normalizedKind.contains('wallet') ||
        normalizedKind.contains('payout') ||
        topUpId != null ||
        transactionId != null) {
      return OtlobNotificationCategory.payment;
    }
    if (normalizedType == 'ORDER_UPDATE' ||
        normalizedKind == 'order' ||
        normalizedKind == 'assist' ||
        orderId != null ||
        requestId != null) {
      return OtlobNotificationCategory.order;
    }
    return OtlobNotificationCategory.general;
  }

  static String? _str(Map<String, dynamic> map, List<String> keys) {
    for (final k in keys) {
      final v = map[k];
      if (v == null) continue;
      final str = v.toString().trim();
      if (str.isNotEmpty && str != 'null') return str;
    }
    return null;
  }
}

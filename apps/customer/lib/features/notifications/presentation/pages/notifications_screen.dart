import 'dart:async' show unawaited;

import 'package:api/api.dart';
import 'package:core/core.dart'
    show
        BilingualHelper,
        OrderTypeHelper,
        ParsedNotificationPayload,
        pushNotificationServiceProvider;
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:ui_kit/ui_kit.dart' hide AppColors;

import '../../../../core/router/route_paths.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../../profile/presentation/providers/coin_history_provider.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(sharedNotificationsProvider.notifier).refresh();
      }
    });
    _scrollController.addListener(() {
      if (_scrollController.position.pixels >=
          _scrollController.position.maxScrollExtent - 200) {
        ref.read(sharedNotificationsProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _showPreferencesSheet() async {
    await showOtlobNotificationSettingsSheet(
      context: context,
      builder: (_) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final isAr =
              Localizations.localeOf(sheetContext).languageCode == 'ar';
          final settingsAsync =
              sheetRef.watch(sharedNotificationSettingsProvider);
          final dto = SharedNotificationSettings.asDto(settingsAsync.value);
          final pushEnabled = dto?.pushEnabled ?? true;

          Future<void> updateFlag({
            bool? push,
            bool? orders,
            bool? chat,
            bool? tickets,
            bool? promotions,
            bool? system,
          }) async {
            try {
              await sheetRef
                  .read(sharedNotificationSettingsProvider.notifier)
                  .updateNotificationSetting(
                    pushEnabled: push,
                    orderUpdates: orders,
                    chatMessages: chat,
                    ticketUpdates: tickets,
                    promotions: promotions,
                    system: system,
                  );
            } catch (e) {
              if (sheetContext.mounted) {
                ScaffoldMessenger.of(sheetContext).showSnackBar(
                  SnackBar(
                    content: Text(ErrorUtils.translate(sheetContext, e)),
                    backgroundColor: AppColors.error,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            }
          }

          return OtlobNotificationSettingsSheet(
            title: isAr ? 'تفضيلات الإشعارات' : 'Notification Preferences',
            subtitle: isAr
                ? 'تحكم في التنبيهات التي ترغب في استلامها'
                : 'Choose which alerts you want to receive',
            categoriesHeading: isAr ? 'الفئات' : 'Categories',
            isLoading: settingsAsync.isLoading && dto == null,
            errorMessage: settingsAsync.hasError && dto == null
                ? ErrorUtils.translate(sheetContext, settingsAsync.error)
                : null,
            retryLabel: isAr ? 'إعادة المحاولة' : 'Retry',
            onRetry: () => sheetRef
                .read(sharedNotificationSettingsProvider.notifier)
                .fetchSettings(),
            disabledBannerText: !pushEnabled && dto != null
                ? (isAr
                    ? 'تم إيقاف الإشعارات الفورية. قم بتفعيل المفتاح الرئيسي لاستقبال التنبيهات.'
                    : 'Push notifications are paused. Enable the master switch to receive alerts.')
                : null,
            masterItem: OtlobNotificationSettingItem(
              id: 'push',
              icon: Icons.notifications_active_outlined,
              iconColor: AppColors.primary,
              title: isAr ? 'الإشعارات الفورية' : 'Push Notifications',
              subtitle: isAr
                  ? 'تشغيل أو إيقاف جميع تنبيهات الجهاز'
                  : 'Master toggle for device push alerts',
              value: pushEnabled,
              onChanged: (v) => updateFlag(push: v),
            ),
            items: [
              OtlobNotificationSettingItem(
                id: 'orders',
                icon: Icons.local_shipping_outlined,
                iconColor: Colors.orange,
                title: isAr ? 'تحديثات الطلبات' : 'Order Updates',
                subtitle: isAr
                    ? 'حالة الطلب، الكابتن، ووصول التوصيلة'
                    : 'Order status, driver assignment, and arrival updates',
                value: dto?.orderUpdates ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(orders: v),
              ),
              OtlobNotificationSettingItem(
                id: 'chat',
                icon: Icons.chat_bubble_outline_rounded,
                iconColor: Colors.blue,
                title: isAr ? 'رسائل المحادثات' : 'Chat Messages',
                subtitle: isAr
                    ? 'رسائل المتاجر، الكباتن، والدعم الفني'
                    : 'Messages from stores, drivers, and support',
                value: dto?.chatMessages ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(chat: v),
              ),
              OtlobNotificationSettingItem(
                id: 'tickets',
                icon: Icons.support_agent_outlined,
                iconColor: Colors.teal,
                title: isAr ? 'تذاكر الدعم' : 'Support Tickets',
                subtitle: isAr
                    ? 'الردود وتحديثات حالة تذاكر الدعم الفني'
                    : 'Replies and status changes on your support tickets',
                value: dto?.ticketUpdates ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(tickets: v),
              ),
              OtlobNotificationSettingItem(
                id: 'promotions',
                icon: Icons.local_offer_outlined,
                iconColor: Colors.green,
                title: isAr ? 'العروض والخصومات' : 'Promotions & Offers',
                subtitle: isAr
                    ? 'أحدث العروض، الأكواد الترويجية، ونقاط الولاء'
                    : 'Deals, promo codes, and reward campaigns',
                value: dto?.promotions ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(promotions: v),
              ),
              OtlobNotificationSettingItem(
                id: 'system',
                icon: Icons.campaign_outlined,
                iconColor: Colors.purple,
                title: isAr ? 'تنبيهات النظام' : 'System & Announcements',
                subtitle: isAr
                    ? 'الإعلانات الإدارية وتنبيهات الحساب الهامة'
                    : 'Important service updates and account alerts',
                value: dto?.system ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(system: v),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _confirmAndClearAll(bool isAr) async {
    final confirmed = await AppConfirmDialog.show(
      context,
      title: isAr ? 'مسح جميع الإشعارات؟' : 'Clear all notifications?',
      message: isAr
          ? 'سيتم حذف جميع الإشعارات نهائياً من سجل حسابك.'
          : 'This will permanently remove all notifications from your inbox.',
      confirmLabel: isAr ? 'مسح الكل' : 'Clear All',
      cancelLabel: isAr ? 'إلغاء' : 'Cancel',
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(sharedNotificationsProvider.notifier).clearAll();
      if (!mounted) return;
      _showFeedback(
        isAr ? 'تم مسح جميع الإشعارات' : 'All notifications cleared',
      );
    } catch (e) {
      if (mounted) {
        _showError(ErrorUtils.translate(context, e));
      }
    }
  }

  Future<void> _deleteRead(bool isAr) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).deleteAllRead();
      if (!mounted) return;
      _showFeedback(
        isAr ? 'تم حذف الإشعارات المقروءة' : 'Read notifications removed',
      );
    } catch (e) {
      if (mounted) {
        _showError(ErrorUtils.translate(context, e));
      }
    }
  }

  Future<void> _handleMarkOneRead(String id) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).markAsRead(id);
    } catch (e) {
      if (mounted) {
        _showError(ErrorUtils.translate(context, e));
      }
    }
  }

  Future<void> _handleMarkAllRead(bool isAr) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).markAllAsRead();
      if (!mounted) return;
      _showFeedback(
        isAr ? 'تم تحديد الكل كمقروء' : 'All notifications marked as read',
      );
    } catch (e) {
      if (mounted) {
        _showError(ErrorUtils.translate(context, e));
      }
    }
  }

  Future<void> _handleDeleteOne(String id) async {
    try {
      await ref
          .read(sharedNotificationsProvider.notifier)
          .deleteNotification(id);
    } catch (e) {
      if (mounted) {
        _showError(ErrorUtils.translate(context, e));
      }
    }
  }

  void _showFeedback(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _resolveChatType(ParsedNotificationPayload parsed) {
    final raw = (parsed.chatType ?? '').toLowerCase();
    if (raw == 'order' ||
        raw == 'direct' ||
        raw == 'support' ||
        raw == 'vendor') {
      return raw;
    }
    if (parsed.orderId != null && parsed.orderId!.isNotEmpty) return 'order';
    return 'support';
  }

  void _openChat(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    bool isAr,
  ) {
    final convoId = parsed.conversationId;
    if (convoId == null || convoId.isEmpty) return;
    if (!item.isRead) {
      _handleMarkOneRead(item.id);
    }
    try {
      unawaited(
        ref.read(pushNotificationServiceProvider).cancelChatNotification(convoId),
      );
    } catch (_) {}
    final chatType = _resolveChatType(parsed);
    final localizedTitle = BilingualHelper.getTitle(
      context,
      title: parsed.senderTitle ?? parsed.senderName ?? item.title,
      titleAr: parsed.senderTitleAr ?? item.titleAr,
    );
    context.push(
      '/chat/$chatType/$convoId',
      extra: {
        'title': localizedTitle,
        if (parsed.orderId != null) 'orderId': parsed.orderId,
      },
    );
  }

  Future<void> _openQuickReply(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    bool isAr,
  ) async {
    final convoId = parsed.conversationId;
    if (convoId == null || convoId.isEmpty) return;

    final title = BilingualHelper.getTitle(
      context,
      title: parsed.senderTitle ?? parsed.senderName ?? item.title,
      titleAr: parsed.senderTitleAr ?? item.titleAr,
    );
    final preview = BilingualHelper.getBody(
      context,
      body: item.body,
      bodyAr: item.bodyAr,
    );
    final orderNum = parsed.orderNumber;
    final suggestions = isAr
        ? const [
            QuickReplyChipItem(
              text: 'شكراً لك، في الانتظار',
              icon: Icons.thumb_up_alt_outlined,
            ),
            QuickReplyChipItem(
              text: 'أنا نازل الآن',
              icon: Icons.directions_walk_rounded,
            ),
            QuickReplyChipItem(
              text: 'اترك الطلب عند الباب من فضلك',
              icon: Icons.door_front_door_outlined,
            ),
          ]
        : const [
            QuickReplyChipItem(
              text: 'Thank you, waiting!',
              icon: Icons.thumb_up_alt_outlined,
            ),
            QuickReplyChipItem(
              text: 'Coming down now',
              icon: Icons.directions_walk_rounded,
            ),
            QuickReplyChipItem(
              text: 'Please leave at the door',
              icon: Icons.door_front_door_outlined,
            ),
          ];

    final sent = await showOtlobQuickReplySheet(
      context: context,
      title: title,
      subtitle: orderNum != null
          ? (isAr ? 'طلب #$orderNum' : 'Order #$orderNum')
          : null,
      incomingMessagePreview: preview.isNotEmpty ? preview : null,
      composerHint: isAr ? 'اكتب رداً سريعاً...' : 'Write a quick reply...',
      sendLabel: isAr ? 'إرسال' : 'Send',
      openChatLabel: isAr ? 'فتح المحادثة' : 'Open Chat',
      onOpenChat: () => _openChat(item, parsed, isAr),
      quickSuggestions: suggestions,
      onSend: (text) async {
        try {
          final repo = ref.read(sharedChatRepositoryProvider);
          await repo.sendMessage(convoId, text);
          try {
            await repo.markAsRead(convoId);
          } catch (_) {}
          if (!item.isRead) {
            try {
              await ref
                  .read(sharedNotificationsProvider.notifier)
                  .markAsRead(item.id);
            } catch (_) {}
          }
          try {
            unawaited(
              ref
                  .read(pushNotificationServiceProvider)
                  .cancelChatNotification(convoId),
            );
          } catch (_) {}
          ref.invalidate(
            sharedChatProvider(
              SharedChatArgs(id: convoId, type: _resolveChatType(parsed)),
            ),
          );
          ref.read(sharedInboxProvider.notifier).refresh();
          return null;
        } catch (e) {
          if (!mounted) return 'Failed';
          return ErrorUtils.translate(context, e);
        }
      },
    );

    if (sent == true && mounted) {
      _showFeedback(isAr ? 'تم إرسال الرد' : 'Reply sent');
    }
  }

  void _openOrder(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
  ) {
    final orderId = parsed.orderId;
    if (orderId == null || orderId.isEmpty) return;
    if (!item.isRead) {
      _handleMarkOneRead(item.id);
    }
    try {
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .cancelOrderNotification(orderId),
      );
    } catch (_) {}

    final ordersState = ref.read(ordersProvider);
    Map<String, dynamic>? matchedOrder;
    for (final o in [...ordersState.activeOrders, ...ordersState.pastOrders]) {
      if (o['id']?.toString() == orderId) {
        matchedOrder = o;
        break;
      }
    }
    final rawType = (parsed.orderType ?? matchedOrder?['type'])?.toString();
    if (OrderTypeHelper.resolve(rawType).isNonStandard) {
      context.push('/order-search/$orderId', extra: matchedOrder);
    } else {
      context.push('/order-tracking/$orderId');
    }
  }

  void _handleDefaultTap(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    bool isAr,
  ) {
    if (!item.isRead) {
      _handleMarkOneRead(item.id);
    }
    if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
      _openChat(item, parsed, isAr);
      return;
    }
    if (parsed.ticketId != null && parsed.ticketId!.isNotEmpty) {
      context.push('/support-menu');
      return;
    }
    if (parsed.kind?.toLowerCase() == 'partner_request_status') {
      context.push(RoutePaths.registerPartner);
      return;
    }
    if (parsed.route == '/coin-history' || parsed.kind == 'coins') {
      ref.invalidate(coinHistoryProvider);
      context.push('/coin-history');
      return;
    }
    if (parsed.orderId != null && parsed.orderId!.isNotEmpty) {
      _openOrder(item, parsed);
      return;
    }
    final route = parsed.route?.trim();
    if (route == '/support-menu' || route == '/orders') {
      context.push(route!);
    }
  }

  ({IconData icon, Color color, String? label}) _styleFor(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    bool isAr,
  ) {
    if (parsed.kind?.toLowerCase() == 'partner_request_status') {
      return (
        icon: Icons.storefront_rounded,
        color: AppColors.primary,
        label: isAr ? 'شركاء أطلب' : 'Partner',
      );
    }
    if (parsed.isChat || item.type == NotificationType.CHAT_MESSAGE) {
      return (
        icon: Icons.chat_bubble_outline_rounded,
        color: Colors.blue,
        label: isAr ? 'محادثة' : 'Chat',
      );
    }
    if (parsed.isAssistCustomerDecision ||
        item.type == NotificationType.ORDER_UPDATE ||
        (item.type == NotificationType.PAYMENT && parsed.kind == 'order')) {
      return (
        icon: parsed.isCancelledOrder
            ? Icons.cancel_outlined
            : Icons.local_shipping_rounded,
        color: parsed.isCancelledOrder ? AppColors.error : Colors.orange,
        label: isAr ? 'طلب' : 'Order',
      );
    }
    if (item.type == NotificationType.TICKET_UPDATE ||
        parsed.ticketId != null) {
      return (
        icon: Icons.support_agent_rounded,
        color: Colors.teal,
        label: isAr ? 'الدعم' : 'Support',
      );
    }
    if (parsed.kind == 'coins' || parsed.route == '/coin-history') {
      return (
        icon: Icons.stars_rounded,
        color: AppColors.primary,
        label: isAr ? 'العملات' : 'Coins',
      );
    }
    if (item.type == NotificationType.PAYMENT) {
      return (
        icon: Icons.account_balance_wallet_outlined,
        color: Colors.green,
        label: isAr ? 'رصيد' : 'Wallet',
      );
    }
    if (item.type == NotificationType.PROMOTION) {
      return (
        icon: Icons.local_offer_rounded,
        color: Colors.green,
        label: isAr ? 'عرض' : 'Promo',
      );
    }
    if (item.type == NotificationType.ANNOUNCEMENT) {
      return (
        icon: Icons.campaign_rounded,
        color: Colors.purple,
        label: isAr ? 'إعلان' : 'Announcement',
      );
    }
    return (
      icon: Icons.notifications_rounded,
      color: AppColors.primary,
      label: item.type == NotificationType.SYSTEM
          ? (isAr ? 'النظام' : 'System')
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sharedNotificationsProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final hasReadItems = state.notifications.any((n) => n.isRead);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isAr ? 'الإشعارات' : 'Notifications',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        actions: [
          IconButton(
            icon: const Icon(Icons.tune_rounded),
            tooltip: isAr ? 'تفضيلات الإشعارات' : 'Notification preferences',
            onPressed: _showPreferencesSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          OtlobInboxFilterTabs(
            unreadOnly: state.unreadOnly,
            unreadCount: state.unreadCount,
            allLabel: isAr ? 'الكل' : 'All',
            unreadLabel: isAr ? 'غير مقروء' : 'Unread',
            markAllReadLabel: isAr ? 'تحديد الكل كمقروء' : 'Mark all as read',
            deleteReadLabel: isAr ? 'حذف المقروءة' : 'Delete read',
            clearAllLabel: isAr ? 'مسح الكل' : 'Clear all',
            moreActionsTooltip: isAr ? 'المزيد' : 'More',
            hasItems: state.notifications.isNotEmpty,
            hasReadItems: hasReadItems,
            accentColor: AppColors.primary,
            onSelectUnreadOnly: (unread) => ref
                .read(sharedNotificationsProvider.notifier)
                .setUnreadOnly(unread),
            onMarkAllRead: state.unreadCount > 0
                ? () => _handleMarkAllRead(isAr)
                : null,
            onDeleteRead: hasReadItems ? () => _deleteRead(isAr) : null,
            onClearAll: state.notifications.isNotEmpty
                ? () => _confirmAndClearAll(isAr)
                : null,
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: () =>
                  ref.read(sharedNotificationsProvider.notifier).refresh(),
              child: _buildBody(context, state, isDark, isAr),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SharedNotificationsState state,
    bool isDark,
    bool isAr,
  ) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primary),
      );
    }

    if (state.error != null && state.notifications.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.error,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                ErrorUtils.translate(context, state.error),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.read(sharedNotificationsProvider.notifier).refresh(),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                ),
                child: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (state.notifications.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(height: MediaQuery.sizeOf(context).height * 0.2),
          EmptyStateWidget(
            icon: state.unreadOnly
                ? Icons.mark_email_read_outlined
                : Icons.notifications_none_rounded,
            title: state.unreadOnly
                ? (isAr ? 'لا توجد إشعارات غير مقروءة' : 'No unread notifications')
                : (isAr ? 'لا توجد إشعارات' : 'No notifications yet'),
            subtitle: state.unreadOnly
                ? (isAr
                    ? 'لقد اطلعت على جميع التنبيهات الحديثة.'
                    : "You're all caught up on your alerts.")
                : (isAr
                    ? 'ستظهر هنا تحديثات طلباتك ورسائلك وعروضك.'
                    : 'Order updates, messages, and offers will appear here.'),
          ),
        ],
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount:
          state.notifications.length + (state.isLoadingMore || state.hasMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == state.notifications.length) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: CircularProgressIndicator(color: AppColors.primary),
            ),
          );
        }

        final item = state.notifications[index];
        final parsed = ParsedNotificationPayload.fromNotificationItem(item);
        final visual = _styleFor(item, parsed, isAr);
        final title = BilingualHelper.getTitle(
          context,
          title: item.title,
          titleAr: item.titleAr,
        );
        final body = BilingualHelper.getBody(
          context,
          body: item.body,
          bodyAr: item.bodyAr,
        );
        final timeStr = _formatTimestamp(item.createdAt, isAr);

        final chips = <OtlobNotificationMetaChip>[
          if (parsed.orderNumber != null)
            OtlobNotificationMetaChip(
              label: '#${parsed.orderNumber}',
              icon: Icons.receipt_long_outlined,
              color: parsed.isCancelledOrder ? AppColors.error : visual.color,
            ),
          if (parsed.ticketNumber != null)
            OtlobNotificationMetaChip(
              label: '#${parsed.ticketNumber}',
              icon: Icons.confirmation_number_outlined,
              color: Colors.teal,
            ),
          if (parsed.proposedAssistFee != null)
            OtlobNotificationMetaChip(
              label: isAr
                  ? '${parsed.proposedAssistFee} ج.م'
                  : '${parsed.proposedAssistFee} EGP',
              icon: Icons.payments_outlined,
              color: AppColors.success,
            ),
        ];

        final actions = <OtlobNotificationActionItem>[];
        if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'رد سريع' : 'Reply',
              icon: Icons.reply_rounded,
              isPrimary: true,
              onPressed: () => _openQuickReply(item, parsed, isAr),
            ),
          );
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'فتح المحادثة' : 'Open Chat',
              icon: Icons.open_in_new_rounded,
              onPressed: () => _openChat(item, parsed, isAr),
            ),
          );
        } else if (parsed.ticketId != null && parsed.ticketId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'عرض التذكرة' : 'View Ticket',
              icon: Icons.support_agent_rounded,
              isPrimary: true,
              onPressed: () => _handleDefaultTap(item, parsed, isAr),
            ),
          );
        } else if (parsed.route == '/coin-history' || parsed.kind == 'coins') {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'سجل النقاط' : 'Coin History',
              iconWidget: const OtlobGoldBullionIcon(size: 16),
              isPrimary: true,
              onPressed: () => _handleDefaultTap(item, parsed, isAr),
            ),
          );
        } else if (parsed.orderId != null && parsed.orderId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: parsed.isCancelledOrder
                  ? (isAr ? 'تفاصيل الطلب' : 'View Order')
                  : (isAr ? 'تتبع الطلب' : 'Track Order'),
              icon: parsed.isCancelledOrder
                  ? Icons.visibility_outlined
                  : Icons.location_searching_rounded,
              isPrimary: true,
              onPressed: () => _openOrder(item, parsed),
            ),
          );
        }

        final isCoinNotification =
            parsed.kind == 'coins' || parsed.route == '/coin-history';

        return OtlobNotificationCard(
          itemId: item.id,
          title: title,
          body: body,
          timeLabel: timeStr,
          icon: visual.icon,
          iconWidget:
              isCoinNotification ? const OtlobGoldBullionIcon(size: 24) : null,
          iconColor: visual.color,
          categoryLabel: visual.label,
          isRead: item.isRead,
          markReadTooltip: isAr ? 'تحديد كمقروء' : 'Mark as read',
          deleteTooltip: isAr ? 'حذف' : 'Delete',
          onTap: () => _handleDefaultTap(item, parsed, isAr),
          onMarkRead: item.isRead ? null : () => _handleMarkOneRead(item.id),
          onDelete: () => _handleDeleteOne(item.id),
          metaChips: chips,
          actions: actions,
        );
      },
    );
  }

  String _formatTimestamp(DateTime createdAt, bool isAr) {
    final local = createdAt.toLocal();
    try {
      return DateFormat('MMM d, h:mm a', isAr ? 'ar' : 'en').format(local);
    } catch (_) {
      return DateFormat('MMM d, h:mm a').format(local);
    }
  }
}

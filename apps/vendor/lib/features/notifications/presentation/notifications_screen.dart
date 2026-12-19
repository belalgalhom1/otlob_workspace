import 'dart:async';

import 'package:api/api.dart';
import 'package:core/core.dart'
    show
        BilingualHelper,
        OrderTypeHelper,
        ParsedNotificationPayload,
        VehicleTypeHelper,
        pushNotificationServiceProvider;
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers/notification_router.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

import '../../chat/presentation/pages/admin_chat_screen.dart';
import '../../wallet/presentation/topup_details_screen.dart';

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
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(sharedNotificationsProvider.notifier).loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _showPreferencesSheet(AppLocalizations l10n) async {
    await showOtlobNotificationSettingsSheet(
      context: context,
      builder: (_) => Consumer(
        builder: (sheetContext, sheetRef, _) {
          final sheetL10n = AppLocalizations.of(sheetContext) ?? l10n;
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
            title: sheetL10n.notificationSettings,
            subtitle: sheetL10n.notificationPreferencesSubtitle,
            categoriesHeading: sheetL10n.notificationCategories,
            isLoading: settingsAsync.isLoading && dto == null,
            errorMessage: settingsAsync.hasError && dto == null
                ? ErrorUtils.translate(sheetContext, settingsAsync.error)
                : null,
            retryLabel: sheetL10n.retry,
            onRetry: () => sheetRef
                .read(sharedNotificationSettingsProvider.notifier)
                .fetchSettings(),
            disabledBannerText: !pushEnabled && dto != null
                ? sheetL10n.pushPausedBanner
                : null,
            masterItem: OtlobNotificationSettingItem(
              id: 'push',
              icon: LucideIcons.bellRing,
              iconColor: AppColors.primary,
              title: sheetL10n.pushNotifications,
              subtitle: sheetL10n.pushMasterSubtitle,
              value: pushEnabled,
              onChanged: (v) => updateFlag(push: v),
            ),
            items: [
              OtlobNotificationSettingItem(
                id: 'orders',
                icon: LucideIcons.shoppingBag,
                iconColor: Colors.orange,
                title: sheetL10n.orderUpdates,
                subtitle: sheetL10n.orderUpdatesSubtitle,
                value: dto?.orderUpdates ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(orders: v),
              ),
              OtlobNotificationSettingItem(
                id: 'chat',
                icon: LucideIcons.messageSquare,
                iconColor: Colors.blue,
                title: sheetL10n.chatMessages,
                subtitle: sheetL10n.chatMessagesSubtitle,
                value: dto?.chatMessages ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(chat: v),
              ),
              OtlobNotificationSettingItem(
                id: 'tickets',
                icon: LucideIcons.lifeBuoy,
                iconColor: Colors.teal,
                title: sheetL10n.ticketUpdates,
                subtitle: sheetL10n.ticketUpdatesSubtitle,
                value: dto?.ticketUpdates ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(tickets: v),
              ),
              OtlobNotificationSettingItem(
                id: 'promotions',
                icon: LucideIcons.sparkles,
                iconColor: AppColors.success,
                title: sheetL10n.promotionsAndOffers,
                subtitle: sheetL10n.promotionsSubtitle,
                value: dto?.promotions ?? true,
                enabled: pushEnabled,
                onChanged: (v) => updateFlag(promotions: v),
              ),
              OtlobNotificationSettingItem(
                id: 'system',
                icon: LucideIcons.megaphone,
                iconColor: Colors.purple,
                title: sheetL10n.systemAnnouncements,
                subtitle: sheetL10n.systemSubtitle,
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

  Future<void> _confirmAndClearAll(AppLocalizations l10n) async {
    final confirmed = await AppConfirmDialog.show(
      context,
      title: l10n.clearAllNotificationsConfirmTitle,
      message: l10n.clearAllNotificationsConfirmBody,
      confirmLabel: l10n.clearAllNotifications,
      cancelLabel: l10n.cancelAction,
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(sharedNotificationsProvider.notifier).clearAll();
      if (!mounted) return;
      _showFeedback(l10n.clearAllNotifications);
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    }
  }

  Future<void> _deleteRead(AppLocalizations l10n) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).deleteAllRead();
      if (!mounted) return;
      _showFeedback(l10n.deleteReadNotifications);
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    }
  }

  Future<void> _markOneRead(String id) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).markAsRead(id);
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    }
  }

  Future<void> _markAllRead(AppLocalizations l10n) async {
    try {
      await ref.read(sharedNotificationsProvider.notifier).markAllAsRead();
      if (!mounted) return;
      _showFeedback(l10n.markAllRead);
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    }
  }

  Future<void> _deleteOne(String id) async {
    try {
      await ref
          .read(sharedNotificationsProvider.notifier)
          .deleteNotification(id);
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    }
  }

  void _openChat(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
  ) {
    final convoId = parsed.conversationId;
    if (convoId == null || convoId.isEmpty) return;
    if (!item.isRead) {
      unawaited(_markOneRead(item.id));
    }
    try {
      unawaited(
        ref.read(pushNotificationServiceProvider).cancelChatNotification(convoId),
      );
    } catch (_) {}
    final title = BilingualHelper.getTitle(
      context,
      title: parsed.senderTitle ?? parsed.senderName ?? item.title,
      titleAr: parsed.senderTitleAr ?? item.titleAr,
    );
    final chatType = (parsed.chatType ??
            (parsed.orderId != null ? 'ORDER' : 'SUPPORT'))
        .toUpperCase();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminChatScreen(
          conversationId: convoId,
          title: title,
          type: chatType,
        ),
      ),
    );
  }

  Future<void> _openQuickReply(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    AppLocalizations l10n,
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
              text: 'تم استلام رسالتك وجاري المتابعة',
              icon: LucideIcons.checkCheck,
            ),
            QuickReplyChipItem(
              text: 'الطلب قيد التجهيز الآن',
              icon: LucideIcons.clock,
            ),
            QuickReplyChipItem(
              text: 'نعتذر عن التأخير',
              icon: LucideIcons.messageSquare,
            ),
          ]
        : const [
            QuickReplyChipItem(
              text: 'Received, checking on this now',
              icon: LucideIcons.checkCheck,
            ),
            QuickReplyChipItem(
              text: 'Order is being prepared',
              icon: LucideIcons.clock,
            ),
            QuickReplyChipItem(
              text: 'Thanks for your patience',
              icon: LucideIcons.messageSquare,
            ),
          ];

    final sent = await showOtlobQuickReplySheet(
      context: context,
      title: title,
      subtitle: orderNum != null ? '#$orderNum' : null,
      incomingMessagePreview: preview.isNotEmpty ? preview : null,
      composerHint: l10n.writeQuickReplyHint,
      sendLabel: l10n.sendAction,
      openChatLabel: l10n.openChatAction,
      onOpenChat: () => _openChat(item, parsed),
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
          ref.read(sharedInboxProvider.notifier).refresh();
          return null;
        } catch (e) {
          if (!mounted) return 'Failed';
          return ErrorUtils.translate(context, e);
        }
      },
    );

    if (sent == true && mounted) {
      _showFeedback(l10n.replySentMessage);
    }
  }

  void _handleTap(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
  ) {
    if (!item.isRead) {
      unawaited(_markOneRead(item.id));
    }

    final kind = parsed.kind?.toLowerCase() ?? '';
    final route = parsed.route?.toLowerCase() ?? '';
    final typeUpper = parsed.type?.toUpperCase() ?? '';
    final topUpId = (parsed.topUpId ?? parsed.requestId ?? '').trim();
    final orderId = (parsed.orderId ?? '').trim();

    if (kind == 'partner_request' || route == 'partner_requests') {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'kind': 'partner_request',
        'route': 'partner_requests',
        'requestId': parsed.requestId ?? '',
      });
      return;
    }

    if (kind == 'assist_request' || typeUpper == 'ASSIST_REQUESTED') {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'kind': 'assist_request',
        'type': 'ASSIST_REQUESTED',
        'requestId': parsed.requestId ?? '',
        'orderId': orderId,
      });
      return;
    }

    if (kind == 'driver_rank_evaluation_failed' ||
        typeUpper == 'DRIVER_RANK_EVALUATION_FAILED') {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'kind': 'driver_rank_evaluation_failed',
        'type': 'DRIVER_RANK_EVALUATION_FAILED',
      });
      return;
    }

    if (kind == 'driver_manager_payout' || route == 'driver_manager_wallet') {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'kind': 'driver_manager_payout',
        'route': 'driver_manager_wallet',
        'transactionId': parsed.transactionId ?? '',
      });
      return;
    }

    if (kind == 'vendor_wallet' || route == 'vendor_wallet') {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'kind': 'vendor_wallet',
        'route': 'vendor_wallet',
        'transactionId': parsed.transactionId ?? '',
      });
      return;
    }

    if ((kind == 'wallet_topup' ||
            route == 'wallet_topup_details' ||
            (item.type == NotificationType.PAYMENT && topUpId.isNotEmpty)) &&
        topUpId.isNotEmpty) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DriverAdjustmentDetailsScreen(requestId: topUpId),
        ),
      );
      return;
    }

    if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
      _openChat(item, parsed);
      return;
    }

    if ((item.type == NotificationType.TICKET_UPDATE ||
        parsed.ticketId != null)) {
      ref.read(notificationRouterProvider.notifier).handleTap({
        'type': 'TICKET_UPDATE',
        'ticketId': parsed.ticketId ?? '',
      });
      return;
    }

    if (orderId.isNotEmpty &&
        (item.type == NotificationType.ORDER_UPDATE ||
            kind == 'stale_order_alert' ||
            route.contains('order'))) {
      try {
        unawaited(
          ref
              .read(pushNotificationServiceProvider)
              .cancelOrderNotification(orderId),
        );
      } catch (_) {}
      ref.read(notificationRouterProvider.notifier).handleTap({
        'type': item.type.name,
        if (kind.isNotEmpty) 'kind': kind,
        'orderId': orderId,
      });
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

  ({IconData icon, Color color, String? label}) _styleFor(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    AppLocalizations l10n,
  ) {
    if (parsed.isChat || item.type == NotificationType.CHAT_MESSAGE) {
      return (
        icon: LucideIcons.messageSquare,
        color: Colors.blue,
        label: l10n.notifCategoryChat,
      );
    }
    if (item.type == NotificationType.TICKET_UPDATE ||
        parsed.ticketId != null) {
      return (
        icon: LucideIcons.lifeBuoy,
        color: Colors.teal,
        label: l10n.notifCategoryTicket,
      );
    }
    if (item.type == NotificationType.PAYMENT ||
        parsed.kind == 'wallet_topup' ||
        parsed.kind == 'driver_manager_payout' ||
        parsed.kind == 'vendor_wallet') {
      return (
        icon: LucideIcons.wallet,
        color: AppColors.success,
        label: l10n.notifCategoryWallet,
      );
    }
    if (parsed.kind == 'partner_request' ||
        parsed.route == 'partner_requests') {
      return (
        icon: LucideIcons.store,
        color: AppColors.primary,
        label: l10n.vendors,
      );
    }
    if (parsed.kind == 'assist_request' ||
        parsed.type?.toUpperCase() == 'ASSIST_REQUESTED') {
      return (
        icon: LucideIcons.lifeBuoy,
        color: Colors.orange,
        label: l10n.drivers,
      );
    }
    if (parsed.kind == 'driver_rank_evaluation_failed' ||
        parsed.type?.toUpperCase() == 'DRIVER_RANK_EVALUATION_FAILED') {
      return (
        icon: LucideIcons.trophy,
        color: AppColors.error,
        label: l10n.notifCategorySystem,
      );
    }
    if (item.type == NotificationType.ORDER_UPDATE || parsed.orderId != null) {
      final notifOrderType = OrderTypeHelper.resolve(
        parsed.orderType != null ? {'type': parsed.orderType} : null,
      );
      if (notifOrderType.isRide) {
        return (
          icon: VehicleTypeHelper.icon('CAR'),
          color: AppColors.primary,
          label: l10n.notifCategoryOrder,
        );
      }
      if (notifOrderType.isCustomDelivery) {
        return (
          icon: VehicleTypeHelper.icon('MOTORCYCLE'),
          color: AppColors.primary,
          label: l10n.notifCategoryOrder,
        );
      }
      return (
        icon: parsed.kind == 'stale_order_alert'
            ? LucideIcons.alertTriangle
            : LucideIcons.shoppingBag,
        color: parsed.isCancelledOrder ? AppColors.error : Colors.orange,
        label: l10n.notifCategoryOrder,
      );
    }
    if (item.type == NotificationType.PROMOTION) {
      return (
        icon: LucideIcons.sparkles,
        color: Colors.pink,
        label: l10n.notifCategoryPromo,
      );
    }
    if (item.type == NotificationType.ANNOUNCEMENT ||
        item.type == NotificationType.SYSTEM) {
      return (
        icon: LucideIcons.megaphone,
        color: Colors.purple,
        label: l10n.notifCategorySystem,
      );
    }
    return (
      icon: LucideIcons.bell,
      color: AppColors.primary,
      label: l10n.notifCategorySystem,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sharedNotificationsProvider);
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final hasReadItems = state.notifications.any((n) => n.isRead);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(l10n.notificationsTitle),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.slidersHorizontal),
            tooltip: l10n.notificationSettings,
            onPressed: () => _showPreferencesSheet(l10n),
          ),
        ],
      ),
      body: Column(
        children: [
          OtlobInboxFilterTabs(
            unreadOnly: state.unreadOnly,
            unreadCount: state.unreadCount,
            allLabel: l10n.allNotificationsFilter,
            unreadLabel: l10n.unreadNotificationsFilter,
            markAllReadLabel: l10n.markAllRead,
            deleteReadLabel: l10n.deleteReadNotifications,
            clearAllLabel: l10n.clearAllNotifications,
            hasItems: state.notifications.isNotEmpty,
            hasReadItems: hasReadItems,
            accentColor: AppColors.primary,
            onSelectUnreadOnly: (unread) => ref
                .read(sharedNotificationsProvider.notifier)
                .setUnreadOnly(unread),
            onMarkAllRead: state.unreadCount > 0
                ? () => _markAllRead(l10n)
                : null,
            onDeleteRead: hasReadItems ? () => _deleteRead(l10n) : null,
            onClearAll: state.notifications.isNotEmpty
                ? () => _confirmAndClearAll(l10n)
                : null,
          ),
          Expanded(
            child: AppRefreshIndicator(
              onRefresh: () =>
                  ref.read(sharedNotificationsProvider.notifier).refresh(),
              child: _buildBody(context, state, l10n, isAr),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    SharedNotificationsState state,
    AppLocalizations l10n,
    bool isAr,
  ) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const PullToRefreshStateBox(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (state.error != null && state.notifications.isEmpty) {
      return PullToRefreshStateBox(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  LucideIcons.alertCircle,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: 16),
                Text(
                  ErrorUtils.translate(context, state.error),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () =>
                      ref.read(sharedNotificationsProvider.notifier).refresh(),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (state.notifications.isEmpty) {
      return PullToRefreshStateBox(
        child: Center(
          child: EmptyStateWidget(
            icon: state.unreadOnly
                ? LucideIcons.mailCheck
                : LucideIcons.bellRing,
            title: state.unreadOnly
                ? l10n.noUnreadNotifications
                : l10n.noNotificationsYet,
            subtitle: state.unreadOnly
                ? l10n.allCaughtUpSubtitle
                : l10n.notificationsEmptySubtitle,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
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
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16.0),
              child: CircularProgressIndicator(),
            ),
          );
        }

        final item = state.notifications[index];
        final parsed = ParsedNotificationPayload.fromNotificationItem(item);
        final visual = _styleFor(item, parsed, l10n);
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
        final timeStr = TimeFormatter.formatTimeAgo(
          context,
          item.createdAt.toLocal(),
        );

        final chips = <OtlobNotificationMetaChip>[
          if (parsed.orderNumber != null)
            OtlobNotificationMetaChip(
              label: '#${parsed.orderNumber}',
              icon: LucideIcons.receiptText,
              color: parsed.isCancelledOrder ? AppColors.error : visual.color,
            ),
          if (parsed.ticketNumber != null)
            OtlobNotificationMetaChip(
              label: '#${parsed.ticketNumber}',
              icon: LucideIcons.ticket,
              color: Colors.teal,
            ),
        ];

        final kind = parsed.kind?.toLowerCase() ?? '';
        final route = parsed.route?.toLowerCase() ?? '';
        final topUpId = (parsed.topUpId ?? parsed.requestId ?? '').trim();

        final actions = <OtlobNotificationActionItem>[];
        if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.quickReplyAction,
              icon: Icons.reply_rounded,
              isPrimary: true,
              onPressed: () => _openQuickReply(item, parsed, l10n, isAr),
            ),
          );
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.openChatAction,
              icon: Icons.open_in_new_rounded,
              onPressed: () => _openChat(item, parsed),
            ),
          );
        } else if (kind == 'driver_manager_payout' ||
            route == 'driver_manager_wallet' ||
            kind == 'vendor_wallet' ||
            route == 'vendor_wallet') {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.openWalletAction,
              icon: LucideIcons.wallet,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if ((kind == 'wallet_topup' ||
                route == 'wallet_topup_details' ||
                (item.type == NotificationType.PAYMENT &&
                    topUpId.isNotEmpty)) &&
            topUpId.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.reviewTopUpAction,
              icon: LucideIcons.fileCheck,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (item.type == NotificationType.TICKET_UPDATE ||
            parsed.ticketId != null) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewTicketAction,
              icon: LucideIcons.lifeBuoy,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (kind == 'partner_request' || route == 'partner_requests') {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'عرض طلب الشراكة' : 'View Partner Request',
              icon: LucideIcons.store,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (kind == 'assist_request' ||
            parsed.type?.toUpperCase() == 'ASSIST_REQUESTED') {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'مراجعة الطلبات' : 'Review Requests',
              icon: LucideIcons.lifeBuoy,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (kind == 'driver_rank_evaluation_failed' ||
            parsed.type?.toUpperCase() == 'DRIVER_RANK_EVALUATION_FAILED') {
          actions.add(
            OtlobNotificationActionItem(
              label: isAr ? 'تصنيف السائقين' : 'Driver Ranking',
              icon: LucideIcons.trophy,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (parsed.orderId != null &&
            parsed.orderId!.isNotEmpty &&
            (item.type == NotificationType.ORDER_UPDATE ||
                kind == 'stale_order_alert' ||
                route.contains('order'))) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewOrderAction,
              icon: LucideIcons.shoppingBag,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        }

        return OtlobNotificationCard(
          itemId: item.id,
          title: title,
          body: body,
          timeLabel: timeStr,
          icon: visual.icon,
          iconColor: visual.color,
          categoryLabel: visual.label,
          isRead: item.isRead,
          markReadTooltip: l10n.markAsRead,
          deleteTooltip: l10n.delete,
          onTap: () => _handleTap(item, parsed),
          onMarkRead: item.isRead ? null : () => _markOneRead(item.id),
          onDelete: () => _deleteOne(item.id),
          metaChips: chips,
          actions: actions,
        );
      },
    );
  }
}

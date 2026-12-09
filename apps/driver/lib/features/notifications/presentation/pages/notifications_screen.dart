import 'dart:async';

import 'package:api/api.dart';
import 'package:core/core.dart'
    show
        BilingualHelper,
        ParsedNotificationPayload,
        pushNotificationServiceProvider;
import 'package:data/data.dart';
import 'package:driver/core/providers/configuration_provider.dart';
import 'package:driver/core/providers/driver_dispatch_coordinator.dart';
import 'package:driver/core/providers/notification_router.dart';
import 'package:driver/core/utils/error_utils.dart';
import 'package:driver/features/dashboard/presentation/dashboard_screen.dart'
    show pendingAssistOffersProvider;
import 'package:driver/features/dashboard/presentation/driver_profile_provider.dart';
import 'package:driver/features/order_execution/presentation/order_execution_provider.dart';
import 'package:driver/features/wallet/presentation/wallet_provider.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  final ScrollController _scrollController = ScrollController();
  final Set<String> _busyNotificationIds = <String>{};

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
            retryLabel: sheetL10n.liveMapRetryAction,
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
                icon: LucideIcons.truck,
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
      cancelLabel: MaterialLocalizations.of(context).cancelButtonLabel,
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
      _showFeedback(l10n.common_success_resource_deleted);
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

  Future<void> _respondToDispatch(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    AppLocalizations l10n, {
    required bool accept,
  }) async {
    final dispatchId = parsed.dispatchId;
    if (dispatchId == null || dispatchId.isEmpty) return;
    setState(() => _busyNotificationIds.add(item.id));
    try {
      await ref
          .read(driverDispatchRepositoryProvider)
          .respondToDispatch(dispatchId, accept ? 'ACCEPTED' : 'REJECTED');
      if (!mounted) return;
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .cancelNotificationByTag('dispatch_$dispatchId'),
      );
      ref
          .read(driverDispatchCoordinatorProvider)
          .dismissDispatchModal(dispatchId);
      if (!item.isRead) {
        unawaited(
          ref.read(sharedNotificationsProvider.notifier).markAsRead(item.id).catchError((_) {}),
        );
      }
      if (accept) {
        ref.invalidate(driverProfileProvider);
        await ref.read(orderExecutionProvider.notifier).refresh();
        if (!mounted) return;
        _showFeedback(l10n.dispatchAcceptedMessage);
        context.push('/order-execution');
      } else {
        _showFeedback(l10n.dispatchDeclinedMessage, isInfo: true);
      }
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    } finally {
      if (mounted) {
        setState(() => _busyNotificationIds.remove(item.id));
      }
    }
  }

  Future<void> _respondToAssistOffer(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    AppLocalizations l10n, {
    required bool accept,
  }) async {
    final requestId = parsed.requestId;
    if (requestId == null || requestId.isEmpty) return;
    setState(() => _busyNotificationIds.add(item.id));
    try {
      await ref
          .read(driverOrdersRepositoryProvider)
          .respondToAssistOffer(requestId, accept: accept);
      if (!mounted) return;
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .cancelNotificationByTag('assist_offer_$requestId'),
      );
      ref.invalidate(pendingAssistOffersProvider);
      if (!item.isRead) {
        unawaited(
          ref.read(sharedNotificationsProvider.notifier).markAsRead(item.id).catchError((_) {}),
        );
      }
      if (accept) {
        ref.invalidate(driverProfileProvider);
        await ref.read(orderExecutionProvider.notifier).refresh();
        if (!mounted) return;
        _showFeedback(l10n.assistAcceptedMessage);
        context.push('/order-execution');
      } else {
        _showFeedback(l10n.assistDeclinedMessage, isInfo: true);
      }
    } catch (e) {
      if (mounted) _showError(ErrorUtils.translate(context, e));
    } finally {
      if (mounted) {
        setState(() => _busyNotificationIds.remove(item.id));
      }
    }
  }

  String _resolveChatType(ParsedNotificationPayload parsed) {
    final raw = (parsed.chatType ?? '').toLowerCase();
    if (raw == 'order' || raw == 'support' || raw == 'vendor') return raw;
    if (parsed.orderId != null && parsed.orderId!.isNotEmpty) return 'order';
    return 'support';
  }

  bool _isWalletOrSettlement(ParsedNotificationPayload parsed) {
    if (DriverNotificationRouter.isWalletPayload(parsed.raw)) return true;
    final kindLower = parsed.kind?.toLowerCase() ?? '';
    final reasonUpper =
        (parsed.raw['reason'] ?? '').toString().trim().toUpperCase();
    return kindLower == 'driver_status' &&
        (reasonUpper == 'UNPAID_COMMISSION' ||
            reasonUpper == 'SETTLEMENT_REQUIRED');
  }

  void _openChat(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
  ) {
    final threadId = parsed.conversationId ?? parsed.orderId;
    if (threadId == null || threadId.isEmpty) return;
    if (!item.isRead) {
      unawaited(_markOneRead(item.id));
    }
    try {
      unawaited(
        ref
            .read(pushNotificationServiceProvider)
            .cancelChatNotification(parsed.conversationId ?? threadId),
      );
    } catch (_) {}
    final localizedTitle = BilingualHelper.getTitle(
      context,
      title: parsed.senderTitle ?? parsed.senderName ?? item.title,
      titleAr: parsed.senderTitleAr ?? item.titleAr,
    );
    context.push(
      '/chat/$threadId',
      extra: <String, dynamic>{
        'type': _resolveChatType(parsed),
        if (localizedTitle.isNotEmpty) 'title': localizedTitle,
      },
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
              text: 'وصلت للموقع',
              icon: LucideIcons.mapPin,
            ),
            QuickReplyChipItem(
              text: 'في الطريق إليك',
              icon: LucideIcons.bike,
            ),
            QuickReplyChipItem(
              text: 'تأخير مروري ٥ دقائق',
              icon: LucideIcons.clock,
            ),
          ]
        : const [
            QuickReplyChipItem(
              text: 'I have arrived',
              icon: LucideIcons.mapPin,
            ),
            QuickReplyChipItem(
              text: 'On my way to you',
              icon: LucideIcons.bike,
            ),
            QuickReplyChipItem(
              text: 'Traffic delay ~5 mins',
              icon: LucideIcons.clock,
            ),
          ];

    final sent = await showOtlobQuickReplySheet(
      context: context,
      title: title,
      subtitle: orderNum != null ? '#$orderNum' : null,
      incomingMessagePreview: preview.isNotEmpty ? preview : null,
      composerHint: l10n.writeQuickReplyHint,
      sendLabel: MaterialLocalizations.of(context).okButtonLabel,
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
          ref.invalidate(
            sharedChatProvider(
              SharedChatArgs(id: convoId, type: _resolveChatType(parsed)),
            ),
          );
          if (parsed.orderId != null && parsed.orderId != convoId) {
            ref.invalidate(
              sharedChatProvider(
                SharedChatArgs(
                  id: parsed.orderId!,
                  type: _resolveChatType(parsed),
                ),
              ),
            );
          }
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

  Future<void> _handleTap(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
  ) async {
    if (!item.isRead) {
      unawaited(_markOneRead(item.id));
    }

    if (parsed.isDispatch) {
      final coordinator = ref.read(driverDispatchCoordinatorProvider);
      final res = await coordinator.handleNotificationTap(context, {
        'id': item.id,
        'type': item.type.name,
        'data': parsed.raw,
      });
      if (!mounted || res == DispatchTapResult.pending) return;
    }

    if (parsed.isAssistOffer) {
      ref.invalidate(pendingAssistOffersProvider);
      ref.read(driverDashboardTabProvider.notifier).setTab(0);
      context.go('/dashboard');
      return;
    }

    if (_isWalletOrSettlement(parsed)) {
      ref.invalidate(driverWalletProvider);
      ref.invalidate(driverProfileProvider);
      context.push('/wallet');
      return;
    }

    if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
      _openChat(item, parsed);
      return;
    }

    final kindLower = parsed.kind?.toLowerCase() ?? '';
    final typeUpper = parsed.type?.toUpperCase() ?? '';
    if (kindLower == 'break' ||
        parsed.breakId != null ||
        parsed.route == '/breaks') {
      context.push('/breaks');
      return;
    }
    if (kindLower == 'shift' ||
        typeUpper.contains('SHIFT') ||
        parsed.shiftId != null ||
        parsed.shiftPoolId != null ||
        parsed.route == '/shifts') {
      context.push('/shifts');
      return;
    }
    if (kindLower == 'driver_ranking' ||
        kindLower == 'driver_rank_updated' ||
        parsed.route == '/ranking') {
      context.push('/ranking');
      return;
    }

    if (_isTicket(item, parsed)) {
      context.push('/inbox');
      return;
    }

    if (parsed.orderId != null && parsed.orderId!.isNotEmpty) {
      try {
        unawaited(
          ref
              .read(pushNotificationServiceProvider)
              .cancelOrderNotification(parsed.orderId),
        );
      } catch (_) {}
      if (!parsed.isCancelledOrder &&
          ref.read(orderExecutionProvider).value != null) {
        ref.read(orderExecutionProvider.notifier).selectOrder(parsed.orderId!);
        context.push('/order-execution');
      } else {
        context.push('/deliveries');
      }
      return;
    }
  }

  void _showFeedback(String message, {bool isInfo = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isInfo ? AppColors.info : AppColors.success,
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

  bool _isTicket(NotificationItemDto item, ParsedNotificationPayload parsed) =>
      item.type == NotificationType.TICKET_UPDATE ||
      parsed.kind?.toLowerCase() == 'ticket' ||
      (parsed.ticketId != null && parsed.ticketId!.isNotEmpty);

  ({IconData icon, Color color, String? label}) _styleFor(
    NotificationItemDto item,
    ParsedNotificationPayload parsed,
    AppLocalizations l10n,
  ) {
    final kindLower = parsed.kind?.toLowerCase() ?? '';
    final typeUpper = parsed.type?.toUpperCase() ?? '';

    if (parsed.isDispatch) {
      return (
        icon: LucideIcons.packageCheck,
        color: AppColors.primary,
        label: l10n.notifCategoryDispatch,
      );
    }
    if (parsed.isAssistOffer) {
      return (
        icon: LucideIcons.handHelping,
        color: Colors.purple,
        label: l10n.notifCategoryAssist,
      );
    }
    if (parsed.isChat || item.type == NotificationType.CHAT_MESSAGE) {
      return (
        icon: LucideIcons.messageSquare,
        color: Colors.blue,
        label: l10n.notifCategoryChat,
      );
    }
    if (_isWalletOrSettlement(parsed)) {
      return (
        icon: LucideIcons.wallet,
        color: AppColors.success,
        label: l10n.notifCategoryWallet,
      );
    }
    if (kindLower == 'break' || parsed.breakId != null) {
      return (
        icon: LucideIcons.coffee,
        color: Colors.teal,
        label: l10n.notifCategoryBreak,
      );
    }
    if (kindLower == 'shift' ||
        typeUpper.contains('SHIFT') ||
        parsed.shiftId != null ||
        parsed.shiftPoolId != null) {
      return (
        icon: LucideIcons.calendarClock,
        color: AppColors.info,
        label: l10n.notifCategoryShift,
      );
    }
    if (kindLower == 'driver_ranking' || kindLower == 'driver_rank_updated') {
      return (
        icon: LucideIcons.award,
        color: AppColors.earnings,
        label: l10n.notifCategorySystem,
      );
    }
    if (_isTicket(item, parsed)) {
      return (
        icon: LucideIcons.lifeBuoy,
        color: Colors.teal,
        label: l10n.notifCategoryTicket,
      );
    }
    if (item.type == NotificationType.ORDER_UPDATE || parsed.orderId != null) {
      return (
        icon: parsed.isCancelledOrder ? LucideIcons.xCircle : LucideIcons.truck,
        color: parsed.isCancelledOrder ? AppColors.error : Colors.orange,
        label: l10n.notifCategoryOrder,
      );
    }
    return (
      icon: LucideIcons.bell,
      color: AppColors.primary,
      label: l10n.notifCategorySystem,
    );
  }

  String _formatTimestamp(DateTime createdAt, bool isArabic) {
    final local = createdAt.toLocal();
    try {
      return DateFormat.MMMd(isArabic ? 'ar' : 'en').add_jm().format(local);
    } catch (_) {
      return DateFormat.MMMd().add_jm().format(local);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(sharedNotificationsProvider);
    ref.watch(orderExecutionProvider);
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final currency =
        ref.watch(configurationProvider).value?['currency']?.toString() ??
            (isArabic ? 'ج.م' : 'EGP');
    final hasReadItems = state.notifications.any((n) => n.isRead);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.notificationsTitle),
        backgroundColor: Theme.of(context).colorScheme.surface,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.slidersHorizontal),
            onPressed: () => _showPreferencesSheet(l10n),
            tooltip: l10n.notificationSettings,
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
            child: RefreshIndicator(
              onRefresh: () =>
                  ref.read(sharedNotificationsProvider.notifier).refresh(),
              child: _buildBody(context, state, l10n, isArabic, currency),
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
    bool isArabic,
    String currency,
  ) {
    if (state.isLoading && state.notifications.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.error != null && state.notifications.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                LucideIcons.circleAlert,
                color: AppColors.error,
                size: 48,
              ),
              const SizedBox(height: 14),
              Text(
                ErrorUtils.translate(context, state.error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () =>
                    ref.read(sharedNotificationsProvider.notifier).refresh(),
                child: Text(l10n.liveMapRetryAction),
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
            icon: state.unreadOnly ? LucideIcons.mailCheck : LucideIcons.bell,
            title: state.unreadOnly
                ? l10n.noUnreadNotifications
                : l10n.noNotificationsYet,
            subtitle: state.unreadOnly
                ? l10n.allCaughtUpSubtitle
                : l10n.notificationsEmptySubtitle,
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
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final item = state.notifications[index];
        final parsed = ParsedNotificationPayload.fromNotificationItem(item);
        final visual = _styleFor(item, parsed, l10n);
        final isBusy = _busyNotificationIds.contains(item.id);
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
        final timeStr = _formatTimestamp(item.createdAt, isArabic);

        final chips = <OtlobNotificationMetaChip>[
          if (parsed.estimatedEarnings != null)
            OtlobNotificationMetaChip(
              label: '${parsed.estimatedEarnings} $currency',
              icon: LucideIcons.banknote,
              color: AppColors.success,
            ),
          if (parsed.proposedAssistFee != null)
            OtlobNotificationMetaChip(
              label: '${parsed.proposedAssistFee} $currency',
              icon: LucideIcons.banknote,
              color: Colors.purple,
            ),
          if (parsed.distanceKm != null)
            OtlobNotificationMetaChip(
              label: '${parsed.distanceKm} km',
              icon: LucideIcons.route,
              color: AppColors.info,
            ),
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

        final actions = <OtlobNotificationActionItem>[];
        if (parsed.isDispatch) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.acceptAction,
              icon: Icons.check_rounded,
              isPrimary: true,
              isLoading: isBusy,
              onPressed: () => _respondToDispatch(
                item,
                parsed,
                l10n,
                accept: true,
              ),
            ),
          );
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.decline,
              icon: Icons.close_rounded,
              isDestructive: true,
              isLoading: isBusy,
              onPressed: () => _respondToDispatch(
                item,
                parsed,
                l10n,
                accept: false,
              ),
            ),
          );
        } else if (parsed.isAssistOffer) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.acceptAction,
              icon: Icons.check_rounded,
              isPrimary: true,
              isLoading: isBusy,
              onPressed: () => _respondToAssistOffer(
                item,
                parsed,
                l10n,
                accept: true,
              ),
            ),
          );
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.decline,
              icon: Icons.close_rounded,
              isDestructive: true,
              isLoading: isBusy,
              onPressed: () => _respondToAssistOffer(
                item,
                parsed,
                l10n,
                accept: false,
              ),
            ),
          );
        } else if (parsed.conversationId != null &&
            parsed.conversationId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.quickReplyAction,
              icon: Icons.reply_rounded,
              isPrimary: true,
              onPressed: () => _openQuickReply(item, parsed, l10n, isArabic),
            ),
          );
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.openChatAction,
              icon: Icons.open_in_new_rounded,
              onPressed: () => _openChat(item, parsed),
            ),
          );
        } else if (_isWalletOrSettlement(parsed)) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.openWalletAction,
              icon: LucideIcons.wallet,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (parsed.kind?.toLowerCase() == 'break' ||
            parsed.breakId != null) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewBreaksAction,
              icon: LucideIcons.coffee,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (parsed.kind?.toLowerCase() == 'shift' ||
            (parsed.type?.toUpperCase().contains('SHIFT') == true) ||
            parsed.shiftId != null ||
            parsed.shiftPoolId != null) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewShiftsAction,
              icon: LucideIcons.calendarClock,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (parsed.kind?.toLowerCase() == 'driver_ranking' ||
            parsed.kind?.toLowerCase() == 'driver_rank_updated') {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewRankingAction,
              icon: LucideIcons.award,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (_isTicket(item, parsed)) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewTicketAction,
              icon: LucideIcons.lifeBuoy,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        } else if (parsed.orderId != null && parsed.orderId!.isNotEmpty) {
          actions.add(
            OtlobNotificationActionItem(
              label: l10n.viewOrderAction,
              icon: LucideIcons.truck,
              isPrimary: true,
              onPressed: () => _handleTap(item, parsed),
            ),
          );
        }

        return OtlobNotificationCard(
          itemId: item.id,
          title: title.isNotEmpty ? title : l10n.notificationsTitle,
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

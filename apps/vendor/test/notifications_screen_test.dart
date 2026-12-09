import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/core/providers/notification_router.dart';
import 'package:vendor/features/notifications/presentation/announcements_screen.dart';
import 'package:vendor/features/notifications/presentation/notifications_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

NotificationItemDto _vendorNotif({
  required String id,
  required String title,
  required NotificationType type,
  bool isRead = false,
  Map<String, dynamic> data = const {},
}) {
  return standardSerializers.deserializeWith(
    NotificationItemDto.serializer,
    {
      'id': id,
      'userId': 'vendor-1',
      'title': title,
      'titleAr': title,
      'body': 'Body for $id',
      'bodyAr': 'محتوى $id',
      'type': type.name,
      'isRead': isRead,
      'createdAt': '2026-12-08T10:00:00.000Z',
      'data': data,
    },
  )!;
}

class _FakeVendorNotifications extends SharedNotificationsNotifier {
  final SharedNotificationsState initial;
  int markAllCalls = 0;
  int deleteReadCalls = 0;
  int clearAllCalls = 0;

  _FakeVendorNotifications(this.initial);

  @override
  SharedNotificationsState build() => initial;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> markAsRead(String id) async {}

  @override
  Future<void> markAllAsRead() async {
    markAllCalls++;
    state = state.copyWith(unreadCount: 0);
  }

  @override
  Future<void> deleteAllRead() async {
    deleteReadCalls++;
    state = state.copyWith(
      notifications: state.notifications.where((n) => !n.isRead).toList(),
    );
  }

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    state = const SharedNotificationsState();
  }
}

class _FakeNotificationsRepo extends Fake implements SharedNotificationsRepository {
  final List<DispatchAnnouncementDto> broadcasts = [];

  @override
  Future<dynamic> dispatchAnnouncement(DispatchAnnouncementDto dto) async {
    broadcasts.add(dto);
    return {'sent': true};
  }
}

class _FakeChatRepo extends Fake implements SharedChatRepository {
  final List<(String convoId, String text)> sent = [];

  @override
  Future<dynamic> sendMessage(
    String conversationId,
    String text, {
    Map<String, dynamic>? metadata,
    String type = 'text',
    String? replyToId,
    String? mediaUrl,
  }) async {
    sent.add((conversationId, text));
    return {'id': 'm-1'};
  }

  @override
  Future<dynamic> markAsRead(
    String conversationId, [
    List<String> messageIds = const [],
  ]) async =>
      {'ok': true};
}

class _FakeInboxNotifier extends SharedInbox {
  @override
  InboxState build() => InboxState();

  @override
  Future<void> refresh() async {}
}

class _FakeSettings extends SharedNotificationSettings {
  final ValueNotifier<bool> ticketFlag;

  _FakeSettings(this.ticketFlag);

  @override
  AsyncValue<dynamic> build() => AsyncValue.data(
        UserNotificationSettingsResponseDto(
          (b) => b
            ..pushEnabled = true
            ..orderUpdates = true
            ..chatMessages = true
            ..promotions = true
            ..system = true
            ..ticketUpdates = ticketFlag.value,
        ),
      );

  @override
  Future<void> updateNotificationSetting({
    bool? pushEnabled,
    bool? orderUpdates,
    bool? chatMessages,
    bool? promotions,
    bool? system,
    bool? ticketUpdates,
  }) async {
    if (ticketUpdates != null) ticketFlag.value = ticketUpdates;
  }
}

void main() {
  testWidgets(
    'Vendor NotificationsScreen supports smart actions, quick reply, delete read, and settings',
    (tester) async {
      final chatItem = _vendorNotif(
        id: 'v-chat',
        title: 'Customer Omar',
        type: NotificationType.CHAT_MESSAGE,
        isRead: false,
        data: {
          'conversationId': 'conv-v1',
          'chatType': 'ORDER',
          'orderNumber': 'ORD-77',
        },
      );
      final staleOrderItem = _vendorNotif(
        id: 'v-stale',
        title: 'Stale Order Alert',
        type: NotificationType.ORDER_UPDATE,
        isRead: true,
        data: {
          'kind': 'stale_order_alert',
          'orderId': 'ord-stale-1',
          'orderNumber': 'ORD-88',
        },
      );

      final notificationsNotifier = _FakeVendorNotifications(
        SharedNotificationsState(
          notifications: [chatItem, staleOrderItem],
          unreadCount: 1,
        ),
      );
      final chatRepo = _FakeChatRepo();
      final ticketFlag = ValueNotifier<bool>(true);

      final container = ProviderContainer(
        overrides: [
          sharedNotificationsProvider.overrideWith(() => notificationsNotifier),
          sharedNotificationSettingsProvider
              .overrideWith(() => _FakeSettings(ticketFlag)),
          sharedChatRepositoryProvider.overrideWithValue(chatRepo),
          sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Customer Omar'), findsOneWidget);
      expect(find.text('View Order'), findsOneWidget);

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Checking now');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(chatRepo.sent, [('conv-v1', 'Checking now')]);

      await tester.tap(find.text('View Order'));
      await tester.pump();
      expect(container.read(notificationRouterProvider)?.kind, 'order');
      expect(container.read(notificationRouterProvider)?.id, 'ord-stale-1');

      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete read'));
      await tester.pumpAndSettle();
      expect(notificationsNotifier.deleteReadCalls, 1);
      expect(find.text('Stale Order Alert'), findsNothing);
    },
  );

  testWidgets(
    'AnnouncementsScreen includes Admins Only audience and dispatches ADMINS enum',
    (tester) async {
      final repo = _FakeNotificationsRepo();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsRepositoryProvider.overrideWithValue(repo),
          ],
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AnnouncementsScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Admins Only').last);
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Ops Briefing');
      await tester.enterText(fields.at(1), 'Please review pending queues');
      await tester.pump();

      await tester.ensureVisible(find.text('Broadcast Announcement'));
      await tester.tap(find.text('Broadcast Announcement'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Broadcast Now'));
      await tester.pumpAndSettle();

      expect(repo.broadcasts, hasLength(1));
      expect(
        repo.broadcasts.single.audience,
        DispatchAnnouncementDtoAudienceEnum.ADMINS,
      );
      expect(repo.broadcasts.single.title, 'Ops Briefing');
    },
  );

  testWidgets(
    'Vendor NotificationsScreen routes vendor_wallet notifications via Open Wallet button and notificationRouterProvider',
    (tester) async {
      final vendorWalletItem = _vendorNotif(
        id: 'v-wallet-1',
        title: 'Store Wallet Credited',
        type: NotificationType.PAYMENT,
        isRead: false,
        data: {
          'kind': 'vendor_wallet',
          'route': 'vendor_wallet',
          'transactionId': 'tx-vw-1',
          'vendorId': 'vendor-1',
        },
      );

      final notificationsNotifier = _FakeVendorNotifications(
        SharedNotificationsState(
          notifications: [vendorWalletItem],
          unreadCount: 1,
        ),
      );
      final ticketFlag = ValueNotifier<bool>(true);

      final container = ProviderContainer(
        overrides: [
          sharedNotificationsProvider.overrideWith(() => notificationsNotifier),
          sharedNotificationSettingsProvider
              .overrideWith(() => _FakeSettings(ticketFlag)),
          sharedChatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
          sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Store Wallet Credited'), findsOneWidget);
      expect(find.text('Open Wallet'), findsOneWidget);

      await tester.tap(find.text('Open Wallet'));
      await tester.pump();
      expect(container.read(notificationRouterProvider)?.kind, 'vendor_wallet');
      expect(container.read(notificationRouterProvider)?.id, 'tx-vw-1');
    },
  );

  testWidgets(
    'Vendor NotificationsScreen routes assist_request and driver_rank_evaluation_failed properly',
    (tester) async {
      final assistItem = _vendorNotif(
        id: 'v-assist-1',
        title: 'Assist Requested',
        type: NotificationType.SYSTEM,
        data: {
          'kind': 'assist_request',
          'type': 'ASSIST_REQUESTED',
          'requestId': 'req-ast-1',
          'orderId': 'ord-ast-1',
        },
      );
      final rankFailedItem = _vendorNotif(
        id: 'v-rank-1',
        title: 'Weekly Driver Ranking Failed',
        type: NotificationType.SYSTEM,
        data: {
          'kind': 'driver_rank_evaluation_failed',
          'type': 'DRIVER_RANK_EVALUATION_FAILED',
          'runId': 'run-1',
        },
      );

      final notificationsNotifier = _FakeVendorNotifications(
        SharedNotificationsState(
          notifications: [assistItem, rankFailedItem],
          unreadCount: 2,
        ),
      );
      final ticketFlag = ValueNotifier<bool>(true);

      final container = ProviderContainer(
        overrides: [
          sharedNotificationsProvider.overrideWith(() => notificationsNotifier),
          sharedNotificationSettingsProvider
              .overrideWith(() => _FakeSettings(ticketFlag)),
          sharedChatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
          sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            locale: Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: NotificationsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Review Requests'), findsOneWidget);
      expect(find.text('Driver Ranking'), findsOneWidget);

      await tester.tap(find.text('Review Requests'));
      await tester.pump();
      expect(container.read(notificationRouterProvider)?.kind, 'assist_request');
      expect(container.read(notificationRouterProvider)?.id, 'req-ast-1');

      await tester.tap(find.text('Driver Ranking'));
      await tester.pump();
      expect(container.read(notificationRouterProvider)?.kind, 'driver_ranking');
    },
  );
}

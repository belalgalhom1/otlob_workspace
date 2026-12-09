import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:otlob_customer/features/notifications/presentation/pages/notifications_screen.dart';
import 'package:otlob_customer/features/orders/presentation/providers/orders_provider.dart';

NotificationItemDto _makeNotification({
  required String id,
  required String title,
  required String titleAr,
  required NotificationType type,
  bool isRead = false,
  Map<String, dynamic> data = const {},
}) {
  return standardSerializers.deserializeWith(
    NotificationItemDto.serializer,
    {
      'id': id,
      'userId': 'cust-1',
      'title': title,
      'titleAr': titleAr,
      'body': 'Body for $id',
      'bodyAr': 'محتوى $id',
      'type': type.name,
      'isRead': isRead,
      'createdAt': '2026-12-08T10:00:00.000Z',
      'data': data,
    },
  )!;
}

class _FakeNotificationsNotifier extends SharedNotificationsNotifier {
  final SharedNotificationsState initialState;
  int markReadCalls = 0;
  int markAllCalls = 0;
  int deleteCalls = 0;
  int clearAllCalls = 0;
  bool? lastUnreadFilter;

  _FakeNotificationsNotifier(this.initialState);

  @override
  SharedNotificationsState build() => initialState;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> loadMore() async {}

  @override
  Future<void> setUnreadOnly(bool unreadOnly) async {
    lastUnreadFilter = unreadOnly;
    state = state.copyWith(unreadOnly: unreadOnly);
  }

  @override
  Future<void> markAsRead(String id) async {
    markReadCalls++;
    state = state.copyWith(
      notifications: state.notifications
          .map((n) => n.id == id ? n.rebuild((b) => b..isRead = true) : n)
          .toList(),
      unreadCount: (state.unreadCount - 1).clamp(0, 999),
    );
  }

  @override
  Future<void> markAllAsRead() async {
    markAllCalls++;
    state = state.copyWith(
      notifications: state.notifications
          .map((n) => n.rebuild((b) => b..isRead = true))
          .toList(),
      unreadCount: 0,
    );
  }

  @override
  Future<void> deleteNotification(String id) async {
    deleteCalls++;
    state = state.copyWith(
      notifications: state.notifications.where((n) => n.id != id).toList(),
    );
  }

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    state = const SharedNotificationsState();
  }
}

class _FakeNotificationSettings extends SharedNotificationSettings {
  final ValueNotifier<bool> ticketUpdatesHolder;

  _FakeNotificationSettings(this.ticketUpdatesHolder);

  @override
  AsyncValue<dynamic> build() => AsyncValue.data(
        UserNotificationSettingsResponseDto(
          (b) => b
            ..pushEnabled = true
            ..orderUpdates = true
            ..chatMessages = true
            ..promotions = true
            ..system = true
            ..ticketUpdates = ticketUpdatesHolder.value,
        ),
      );

  @override
  Future<void> fetchSettings() async {}

  @override
  Future<void> updateNotificationSetting({
    bool? pushEnabled,
    bool? orderUpdates,
    bool? chatMessages,
    bool? promotions,
    bool? system,
    bool? ticketUpdates,
  }) async {
    if (ticketUpdates != null) {
      ticketUpdatesHolder.value = ticketUpdates;
    }
    state = AsyncValue.data(
      UserNotificationSettingsResponseDto(
        (b) => b
          ..pushEnabled = pushEnabled ?? true
          ..orderUpdates = orderUpdates ?? true
          ..chatMessages = chatMessages ?? true
          ..promotions = promotions ?? true
          ..system = system ?? true
          ..ticketUpdates = ticketUpdatesHolder.value,
      ),
    );
  }
}

class _FakeOrdersNotifier extends Orders {
  @override
  OrdersState build() => OrdersState();

  @override
  Future<void> refresh() async {}
}

class _FakeChatRepo extends Fake implements SharedChatRepository {
  final List<(String convoId, String text)> sentMessages = [];
  final List<String> markedReadConvos = [];

  @override
  Future<dynamic> sendMessage(
    String conversationId,
    String text, {
    Map<String, dynamic>? metadata,
    String type = 'text',
    String? replyToId,
    String? mediaUrl,
  }) async {
    sentMessages.add((conversationId, text));
    return {'id': 'msg-1'};
  }

  @override
  Future<dynamic> markAsRead(
    String conversationId, [
    List<String> messageIds = const [],
  ]) async {
    markedReadConvos.add(conversationId);
    return {'ok': true};
  }
}

class _FakeChatNotifier extends SharedChat {
  @override
  Future<List<Message>> build(SharedChatArgs args) async => const [];
}

class _FakeInboxNotifier extends SharedInbox {
  @override
  InboxState build() => InboxState();

  @override
  Future<void> refresh() async {}
}

void main() {
  testWidgets(
    'Customer NotificationsScreen supports filter tabs, quick reply, mark read, clear confirmation, and settings',
    (tester) async {
      await initializeDateFormatting('en');
      await initializeDateFormatting('ar');
      final chatItem = _makeNotification(
        id: 'n-chat',
        title: 'Driver Kareem',
        titleAr: 'السائق كريم',
        type: NotificationType.CHAT_MESSAGE,
        isRead: false,
        data: {
          'conversationId': 'conv-1',
          'chatType': 'order',
          'orderId': 'ord-1',
          'orderNumber': 'ORD-101',
        },
      );
      final orderItem = _makeNotification(
        id: 'n-order',
        title: 'Order Delivered',
        titleAr: 'تم التوصيل',
        type: NotificationType.ORDER_UPDATE,
        isRead: true,
        data: {'orderId': 'ord-2', 'orderNumber': 'ORD-202'},
      );
      final ticketItem = _makeNotification(
        id: 'n-ticket',
        title: 'Ticket Updated',
        titleAr: 'تحديث التذكرة',
        type: NotificationType.TICKET_UPDATE,
        isRead: false,
        data: {'ticketId': 't-1', 'ticketNumber': 'TCK-77'},
      );

      final notificationsNotifier = _FakeNotificationsNotifier(
        SharedNotificationsState(
          notifications: [chatItem, orderItem, ticketItem],
          unreadCount: 2,
        ),
      );
      final ticketUpdatesValue = ValueNotifier<bool>(true);
      final chatRepo = _FakeChatRepo();
      String? pushedRoute;

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/order-tracking/:id',
            builder: (_, state) {
              pushedRoute = '/order-tracking/${state.pathParameters['id']}';
              return const Scaffold(body: Text('Order Tracking'));
            },
          ),
          GoRoute(
            path: '/coin-history',
            builder: (_, _) {
              pushedRoute = '/coin-history';
              return const Scaffold(body: Text('Coin History Screen'));
            },
          ),
          GoRoute(
            path: '/support-menu',
            builder: (_, _) {
              pushedRoute = '/support-menu';
              return const Scaffold(body: Text('Support Menu'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsProvider.overrideWith(() => notificationsNotifier),
            sharedNotificationSettingsProvider
                .overrideWith(() => _FakeNotificationSettings(ticketUpdatesValue)),
            ordersProvider.overrideWith(() => _FakeOrdersNotifier()),
            sharedChatRepositoryProvider.overrideWithValue(chatRepo),
            sharedInboxProvider.overrideWith(() => _FakeInboxNotifier()),
            sharedChatProvider.overrideWith(_FakeChatNotifier.new),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Driver Kareem'), findsOneWidget);
      expect(find.text('#ORD-101'), findsOneWidget);
      expect(find.text('Reply'), findsOneWidget);
      expect(find.text('View Ticket'), findsOneWidget);
      expect(find.text('Track Order'), findsOneWidget);

      // Quick Reply sends message cleanly and closes sheet.
      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Waiting outside');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(chatRepo.sentMessages, [('conv-1', 'Waiting outside')]);
      expect(chatRepo.markedReadConvos, ['conv-1']);
      expect(notificationsNotifier.markReadCalls, 1);

      // Toggle filter to Unread.
      await tester.tap(find.text('Unread'));
      await tester.pump();
      expect(notificationsNotifier.lastUnreadFilter, isTrue);

      // Open Notification Settings sheet and toggle Support Tickets.
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Support Tickets'), findsOneWidget);
      await tester.tap(find.text('Support Tickets'));
      await tester.pumpAndSettle();
      expect(ticketUpdatesValue.value, isFalse);

      // Close preferences sheet & clear all with confirmation.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.more_vert_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(find.text('Clear all notifications?'), findsOneWidget);
      await tester.tap(find.text('Clear All'));
      await tester.pumpAndSettle();
      expect(notificationsNotifier.clearAllCalls, 1);
      expect(pushedRoute, isNull);
    },
  );

  testWidgets(
    'Customer NotificationsScreen routes coins notifications with orderId to Coin History instead of Track Order',
    (tester) async {
      await initializeDateFormatting('en');
      await initializeDateFormatting('ar');
      final coinsItem = _makeNotification(
        id: 'n-coins',
        title: 'Coins Earned!',
        titleAr: 'ربحت عملات مكافأة!',
        type: NotificationType.PAYMENT,
        isRead: false,
        data: {
          'kind': 'coins',
          'route': '/coin-history',
          'orderId': 'ord-99',
          'orderNumber': 'ORD-99',
          'coinsEarned': '35',
        },
      );
      final notificationsNotifier = _FakeNotificationsNotifier(
        SharedNotificationsState(
          notifications: [coinsItem],
          unreadCount: 1,
        ),
      );
      final ticketUpdatesValue = ValueNotifier<bool>(true);
      String? pushedRoute;

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/order-tracking/:id',
            builder: (_, state) {
              pushedRoute = '/order-tracking/${state.pathParameters['id']}';
              return const Scaffold(body: Text('Order Tracking'));
            },
          ),
          GoRoute(
            path: '/coin-history',
            builder: (_, _) {
              pushedRoute = '/coin-history';
              return const Scaffold(body: Text('Coin History Screen'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsProvider.overrideWith(() => notificationsNotifier),
            sharedNotificationSettingsProvider
                .overrideWith(() => _FakeNotificationSettings(ticketUpdatesValue)),
            ordersProvider.overrideWith(() => _FakeOrdersNotifier()),
            sharedChatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
            sharedInboxProvider.overrideWith(() => _FakeInboxNotifier()),
            sharedChatProvider.overrideWith(_FakeChatNotifier.new),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Coins Earned!'), findsOneWidget);
      expect(find.text('Coin History'), findsOneWidget);
      expect(find.text('Track Order'), findsNothing);

      await tester.tap(find.text('Coin History'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/coin-history');
    },
  );
}

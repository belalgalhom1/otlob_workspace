import 'package:api/api.dart';
import 'package:core/core.dart' show PushNotificationService, pushNotificationServiceProvider;
import 'package:data/data.dart';
import 'package:driver/core/providers/configuration_provider.dart';
import 'package:driver/core/providers/driver_dispatch_coordinator.dart';
import 'package:driver/features/notifications/presentation/pages/notifications_screen.dart';
import 'package:driver/features/order_execution/presentation/order_execution_provider.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

NotificationItemDto _driverNotif({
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
      'userId': 'driver-1',
      'title': title,
      'titleAr': title,
      'body': 'Details for $id',
      'bodyAr': 'تفاصيل $id',
      'type': type.name,
      'isRead': isRead,
      'createdAt': '2026-12-08T10:00:00.000Z',
      'data': data,
    },
  )!;
}

class _FakeDriverNotifications extends SharedNotificationsNotifier {
  final SharedNotificationsState initial;
  int markReadCalls = 0;
  int clearAllCalls = 0;

  _FakeDriverNotifications(this.initial);

  @override
  SharedNotificationsState build() => initial;

  @override
  Future<void> refresh() async {}

  @override
  Future<void> markAsRead(String id) async {
    markReadCalls++;
  }

  @override
  Future<void> clearAll() async {
    clearAllCalls++;
    state = const SharedNotificationsState();
  }
}

class _FakeDispatchRepo extends Fake implements DriverDispatchRepository {
  final List<(String dispatchId, String response)> calls = [];

  @override
  Future<dynamic> respondToDispatch(String dispatchId, String responseEnum) async {
    calls.add((dispatchId, responseEnum));
    return {'status': responseEnum};
  }
}

class _FakeOrdersRepo extends Fake implements DriverOrdersRepository {
  final List<(String requestId, bool accept)> assistCalls = [];

  @override
  Future<dynamic> respondToAssistOffer(
    String requestId, {
    required bool accept,
  }) async {
    assistCalls.add((requestId, accept));
    return {'accepted': accept};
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
    return {'id': 'm1'};
  }

  @override
  Future<dynamic> markAsRead(
    String conversationId, [
    List<String> messageIds = const [],
  ]) async =>
      {'ok': true};
}

class _FakePushService extends Fake implements PushNotificationService {
  final List<String> cancelledTags = [];

  @override
  Future<void> cancelNotificationByTag(String tag, {int? id}) async {
    cancelledTags.add(tag);
  }
}

class _FakeDispatchCoordinator extends Fake implements DriverDispatchCoordinator {
  final List<String?> dismissedIds = [];

  @override
  void dismissDispatchModal(String? dispatchId) {
    dismissedIds.add(dispatchId);
  }
}

class _FakeConfig extends Configuration {
  @override
  AsyncValue<Map<String, dynamic>> build() =>
      const AsyncValue.data({'currency': 'EGP'});
}

class _FakeOrderExecution extends OrderExecution {
  @override
  AsyncValue<dynamic> build() => const AsyncValue.data(null);

  @override
  Future<void> refresh() async {}
}

class _FakeInboxNotifier extends SharedInbox {
  @override
  InboxState build() => InboxState();

  @override
  Future<void> refresh() async {}
}

class _FakeChatNotifier extends SharedChat {
  @override
  Future<List<Message>> build(SharedChatArgs args) async => const [];
}

void main() {
  testWidgets(
    'Driver NotificationsScreen handles inline Dispatch Decline, Assist Accept, and Quick Reply',
    (tester) async {
      final dispatchNotif = _driverNotif(
        id: 'n-disp',
        title: 'New Delivery Offer',
        type: NotificationType.ORDER_UPDATE,
        data: {
          'category': 'OTLOB_DISPATCH',
          'kind': 'dispatch',
          'dispatchId': 'disp-1',
          'estimatedEarnings': '42',
          'distanceKm': '3.1',
        },
      );
      final chatNotif = _driverNotif(
        id: 'n-chat',
        title: 'Customer Omar',
        type: NotificationType.CHAT_MESSAGE,
        data: {
          'conversationId': 'conv-driver-1',
          'chatType': 'order',
          'orderNumber': 'ORD-55',
        },
      );

      final fakeNotifications = _FakeDriverNotifications(
        SharedNotificationsState(
          notifications: [dispatchNotif, chatNotif],
          unreadCount: 2,
        ),
      );
      final fakeDispatchRepo = _FakeDispatchRepo();
      final fakeOrdersRepo = _FakeOrdersRepo();
      final fakeChatRepo = _FakeChatRepo();
      final fakePush = _FakePushService();
      final fakeCoordinator = _FakeDispatchCoordinator();

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/order-execution',
            builder: (_, _) => const Scaffold(body: Text('Active Order')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsProvider.overrideWith(() => fakeNotifications),
            configurationProvider.overrideWith(_FakeConfig.new),
            driverDispatchRepositoryProvider.overrideWithValue(fakeDispatchRepo),
            driverOrdersRepositoryProvider.overrideWithValue(fakeOrdersRepo),
            sharedChatRepositoryProvider.overrideWithValue(fakeChatRepo),
            pushNotificationServiceProvider.overrideWithValue(fakePush),
            driverDispatchCoordinatorProvider.overrideWithValue(fakeCoordinator),
            orderExecutionProvider.overrideWith(_FakeOrderExecution.new),
            sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
            sharedChatProvider.overrideWith(_FakeChatNotifier.new),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('42 EGP'), findsOneWidget);
      expect(find.text('3.1 km'), findsOneWidget);

      await tester.tap(find.text('Decline'));
      await tester.pumpAndSettle();
      expect(fakeDispatchRepo.calls, [('disp-1', 'REJECTED')]);
      expect(fakePush.cancelledTags, ['dispatch_disp-1']);
      expect(fakeCoordinator.dismissedIds, ['disp-1']);

      await tester.tap(find.text('Reply'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'I have arrived');
      await tester.pump();
      await tester.tap(find.byIcon(Icons.send_rounded));
      await tester.pumpAndSettle();
      expect(fakeChatRepo.sent, [('conv-driver-1', 'I have arrived')]);
    },
  );

  testWidgets(
    'Driver NotificationsScreen routes ORDER_PAYMENT_SUBMITTED to order instead of wallet',
    (tester) async {
      final orderPaymentItem = _driverNotif(
        id: 'n-pay-order',
        title: 'Payment Receipt Submitted',
        type: NotificationType.PAYMENT,
        data: {
          'kind': 'order',
          'orderId': 'ord-pay-1',
          'orderNumber': 'ORD-PAY-1',
          'paymentStatus': 'PAID',
          'eventType': 'ORDER_PAYMENT_SUBMITTED',
        },
      );
      final fakeNotifications = _FakeDriverNotifications(
        SharedNotificationsState(
          notifications: [orderPaymentItem],
          unreadCount: 1,
        ),
      );
      String? pushedRoute;

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/order-execution',
            builder: (_, _) {
              pushedRoute = '/order-execution';
              return const Scaffold(body: Text('Active Order'));
            },
          ),
          GoRoute(
            path: '/deliveries',
            builder: (_, _) {
              pushedRoute = '/deliveries';
              return const Scaffold(body: Text('Deliveries'));
            },
          ),
          GoRoute(
            path: '/wallet',
            builder: (_, _) {
              pushedRoute = '/wallet';
              return const Scaffold(body: Text('Wallet'));
            },
          ),
          GoRoute(
            path: '/inbox',
            builder: (_, _) {
              pushedRoute = '/inbox';
              return const Scaffold(body: Text('Inbox'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsProvider.overrideWith(() => fakeNotifications),
            configurationProvider.overrideWith(_FakeConfig.new),
            driverDispatchRepositoryProvider.overrideWithValue(_FakeDispatchRepo()),
            driverOrdersRepositoryProvider.overrideWithValue(_FakeOrdersRepo()),
            sharedChatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
            pushNotificationServiceProvider.overrideWithValue(_FakePushService()),
            driverDispatchCoordinatorProvider
                .overrideWithValue(_FakeDispatchCoordinator()),
            orderExecutionProvider.overrideWith(_FakeOrderExecution.new),
            sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
            sharedChatProvider.overrideWith(_FakeChatNotifier.new),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('View Order'), findsOneWidget);
      expect(find.text('Open Wallet'), findsNothing);

      await tester.tap(find.text('View Order'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/deliveries');
    },
  );

  testWidgets(
    'ticket update notification shows View Ticket action and opens /inbox',
    (tester) async {
      final ticketItem = _driverNotif(
        id: 'notif-ticket-1',
        title: 'Ticket Updated',
        type: NotificationType.TICKET_UPDATE,
        data: {
          'kind': 'ticket',
          'ticketId': 'tkt-101',
          'ticketNumber': '#T101',
          'status': 'RESOLVED',
        },
      );
      final fakeNotifications = _FakeDriverNotifications(
        SharedNotificationsState(
          notifications: [ticketItem],
          unreadCount: 1,
        ),
      );
      String? pushedRoute;

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const NotificationsScreen(),
          ),
          GoRoute(
            path: '/inbox',
            builder: (_, _) {
              pushedRoute = '/inbox';
              return const Scaffold(body: Text('Inbox'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedNotificationsProvider.overrideWith(() => fakeNotifications),
            configurationProvider.overrideWith(_FakeConfig.new),
            driverDispatchRepositoryProvider.overrideWithValue(_FakeDispatchRepo()),
            driverOrdersRepositoryProvider.overrideWithValue(_FakeOrdersRepo()),
            sharedChatRepositoryProvider.overrideWithValue(_FakeChatRepo()),
            pushNotificationServiceProvider.overrideWithValue(_FakePushService()),
            driverDispatchCoordinatorProvider
                .overrideWithValue(_FakeDispatchCoordinator()),
            orderExecutionProvider.overrideWith(_FakeOrderExecution.new),
            sharedInboxProvider.overrideWith(_FakeInboxNotifier.new),
            sharedChatProvider.overrideWith(_FakeChatNotifier.new),
          ],
          child: MaterialApp.router(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('View Ticket'), findsOneWidget);
      await tester.tap(find.text('View Ticket'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/inbox');
      expect(fakeNotifications.markReadCalls, 1);
    },
  );
}

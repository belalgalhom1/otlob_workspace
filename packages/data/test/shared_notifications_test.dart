import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:api/api.dart';
import 'package:core/core.dart';
import 'package:data/data.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) onFetch;

  _MockAdapter(this.onFetch);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) =>
      onFetch(options);

  @override
  void close({bool force = false}) {}
}

ResponseBody _jsonResponse(
  dynamic data, {
  int statusCode = 200,
}) {
  return ResponseBody.fromString(
    jsonEncode({
      'success': statusCode >= 200 && statusCode < 300,
      'statusCode': statusCode,
      'message': 'OK',
      'timestamp': '2026-12-08T12:00:00.000Z',
      'data': data,
    }),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Map<String, dynamic> _notifJson(
  String id, {
  bool isRead = false,
  String type = 'ORDER_UPDATE',
}) {
  return {
    'id': id,
    'userId': 'user-1',
    'title': 'Notification $id',
    'titleAr': 'إشعار $id',
    'body': 'Body for $id',
    'bodyAr': 'محتوى $id',
    'type': type,
    'isRead': isRead,
    'data': {'orderId': 'ord-$id'},
    'createdAt': '2026-12-08T10:00:00.000Z',
  };
}

class _FakeTokenService implements TokenService {
  bool signedIn = true;

  @override
  Future<bool> hasSession() async => signedIn;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeSocketService implements CoreSocketService {
  final Map<SocketEvent, StreamController<dynamic>> controllers = {
    for (final e in SocketEvent.values) e: StreamController<dynamic>.broadcast(),
  };
  final StreamController<void> connectController =
      StreamController<void>.broadcast();

  @override
  Stream<dynamic> onEvent(SocketEvent event) => controllers[event]!.stream;

  @override
  Stream<void> get onConnect => connectController.stream;

  Future<void> disposeControllers() async {
    for (final c in controllers.values) {
      await c.close();
    }
    await connectController.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('SharedNotificationsRepository', () {
    test('typed endpoints parse paginated list, mark read, delete one, delete read, and clear all', () async {
      final recordedRequests = <String>[];
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
        ..httpClientAdapter = _MockAdapter((options) async {
          recordedRequests.add('${options.method} ${options.path}');
          if (options.method == 'GET' && options.path == '/notifications') {
            return _jsonResponse({
              'notifications': [
                _notifJson('n1', isRead: false),
                _notifJson('n2', isRead: true),
              ],
              'total': 2,
              'page': 1,
              'limit': 20,
              'totalPages': 1,
              'unreadCount': 1,
            });
          }
          if (options.method == 'PATCH' && options.path == '/notifications/n1/read') {
            return _jsonResponse(_notifJson('n1', isRead: true));
          }
          if (options.method == 'PATCH' && options.path == '/notifications/read') {
            return _jsonResponse({'marked': 2});
          }
          if (options.method == 'DELETE' && options.path == '/notifications/n2') {
            return _jsonResponse({'deleted': true});
          }
          if (options.method == 'DELETE' && options.path == '/notifications/read') {
            return _jsonResponse({'deleted': 1});
          }
          if (options.method == 'DELETE' && options.path == '/notifications') {
            return _jsonResponse({'deleted': 3});
          }
          return _jsonResponse(null, statusCode: 404);
        });

      final repo = SharedNotificationsRepository(
        Api(dio: dio, serializers: standardSerializers).getNotificationsApi(),
      );

      final page = await repo.listPage(page: 1, limit: 20);
      expect(page.notifications, hasLength(2));
      expect(page.unreadCount, 1);

      final markedOne = await repo.markOneRead('n1');
      expect(markedOne.isRead, isTrue);

      final markedAll = await repo.markRead();
      expect(markedAll.marked, 2);

      final deletedOne = await repo.deleteOne('n2');
      expect(deletedOne.deleted, isTrue);

      final deletedRead = await repo.deleteAllRead();
      expect(deletedRead.deleted, 1);

      final deletedAll = await repo.deleteAll();
      expect(deletedAll.deleted, 3);
      expect(recordedRequests, [
        'GET /notifications',
        'PATCH /notifications/n1/read',
        'PATCH /notifications/read',
        'DELETE /notifications/n2',
        'DELETE /notifications/read',
        'DELETE /notifications',
      ]);
    });
  });

  group('SharedNotificationsNotifier & SharedInboxCountsNotifier', () {
    late _FakeTokenService tokenService;
    late _FakeSocketService socketService;
    late bool failDeleteOne;
    late int countsFetches;

    setUp(() {
      tokenService = _FakeTokenService();
      socketService = _FakeSocketService();
      failDeleteOne = false;
      countsFetches = 0;
    });

    tearDown(() async {
      await socketService.disposeControllers();
    });

    ProviderContainer createContainer() {
      final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
        ..httpClientAdapter = _MockAdapter((options) async {
          if (options.method == 'GET' && options.path == '/notifications') {
            final page = int.tryParse('${options.queryParameters['page']}') ?? 1;
            final unreadOnly = options.queryParameters['unreadOnly'] == true ||
                '${options.queryParameters['unreadOnly']}' == 'true';
            if (unreadOnly) {
              return _jsonResponse({
                'notifications': [_notifJson('n1', isRead: false)],
                'total': 1,
                'page': 1,
                'limit': 20,
                'totalPages': 1,
                'unreadCount': 1,
              });
            }
            if (page == 2) {
              return _jsonResponse({
                'notifications': [_notifJson('n3', isRead: true)],
                'total': 3,
                'page': 2,
                'limit': 20,
                'totalPages': 2,
                'unreadCount': 1,
              });
            }
            return _jsonResponse({
              'notifications': [
                _notifJson('n1', isRead: false),
                _notifJson('n2', isRead: true),
              ],
              'total': 3,
              'page': 1,
              'limit': 20,
              'totalPages': 2,
              'unreadCount': 1,
            });
          }
          if (options.method == 'GET' && options.path == '/inbox/counts') {
            countsFetches++;
            return _jsonResponse({
              'chat': 2,
              'notifications': countsFetches,
              'total': 2 + countsFetches,
            });
          }
          if (options.method == 'PATCH' && options.path == '/notifications/n1/read') {
            return _jsonResponse(_notifJson('n1', isRead: true));
          }
          if (options.method == 'PATCH' && options.path == '/notifications/read') {
            return _jsonResponse({'marked': 1});
          }
          if (options.method == 'DELETE' && options.path.startsWith('/notifications/n')) {
            if (failDeleteOne) {
              return _jsonResponse(
                {'message': 'notification.error.not_found'},
                statusCode: 404,
              );
            }
            return _jsonResponse({'deleted': true});
          }
          if (options.method == 'DELETE' && options.path == '/notifications/read') {
            return _jsonResponse({'deleted': 1});
          }
          if (options.method == 'DELETE' && options.path == '/notifications') {
            return _jsonResponse({'deleted': 2});
          }
          return _jsonResponse(null, statusCode: 404);
        });

      final api = Api(dio: dio, serializers: standardSerializers);
      return ProviderContainer(
        overrides: [
          apiClientProvider.overrideWithValue(api),
          dioProvider.overrideWithValue(dio),
          tokenServiceProvider.overrideWithValue(tokenService),
          coreSocketServiceProvider.overrideWithValue(socketService),
        ],
      );
    }

    test('paginates All/Unread, supports optimistic read/delete rollback, deleteAllRead, and clearAll', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      container.listen(sharedNotificationsProvider, (_, _) {}, fireImmediately: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      var state = container.read(sharedNotificationsProvider);
      expect(state.notifications.map((n) => n.id), ['n1', 'n2']);
      expect(state.unreadCount, 1);
      expect(state.hasMore, isTrue);

      await container.read(sharedNotificationsProvider.notifier).loadMore();
      state = container.read(sharedNotificationsProvider);
      expect(state.notifications.map((n) => n.id), ['n1', 'n2', 'n3']);
      expect(state.hasMore, isFalse);

      // Optimistic delete rolls back when backend returns 404.
      failDeleteOne = true;
      await expectLater(
        () => container
            .read(sharedNotificationsProvider.notifier)
            .deleteNotification('n2'),
        throwsA(anything),
      );
      expect(
        container.read(sharedNotificationsProvider).notifications.map((n) => n.id),
        ['n1', 'n2', 'n3'],
      );

      failDeleteOne = false;
      await container
          .read(sharedNotificationsProvider.notifier)
          .deleteAllRead();
      expect(
        container.read(sharedNotificationsProvider).notifications.map((n) => n.id),
        ['n1'],
      );

      // Unread tab hides item immediately upon markAsRead.
      await container
          .read(sharedNotificationsProvider.notifier)
          .setUnreadOnly(true);
      expect(container.read(sharedNotificationsProvider).unreadOnly, isTrue);
      await container
          .read(sharedNotificationsProvider.notifier)
          .markAsRead('n1');
      expect(container.read(sharedNotificationsProvider).notifications, isEmpty);
      expect(container.read(sharedNotificationsProvider).unreadCount, 0);

      // Reload All tab and verify clearAll.
      await container
          .read(sharedNotificationsProvider.notifier)
          .setUnreadOnly(false);
      await container.read(sharedNotificationsProvider.notifier).clearAll();
      state = container.read(sharedNotificationsProvider);
      expect(state.notifications, isEmpty);
      expect(state.unreadCount, 0);
      expect(state.hasMore, isFalse);
    });

    test('SharedInboxCountsNotifier refreshes when SocketEvent.notificationRead arrives', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      container.listen(sharedInboxCountsProvider, (_, _) {}, fireImmediately: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(countsFetches, 1);
      expect(container.read(sharedInboxCountsProvider).notificationsUnread, 1);

      socketService.controllers[SocketEvent.notificationRead]!.add({'all': true});
      await Future<void>.delayed(const Duration(milliseconds: 320));
      expect(countsFetches, 2);
      expect(container.read(sharedInboxCountsProvider).notificationsUnread, 2);
    });

    test('SharedNotificationSettings.asDto handles typed DTO and nested Map fixtures', () {
      final fromMap = SharedNotificationSettings.asDto({
        'data': {
          'pushEnabled': true,
          'orderUpdates': false,
          'chatMessages': true,
          'promotions': false,
          'system': true,
          'ticketUpdates': false,
        },
      });
      expect(fromMap, isNotNull);
      expect(fromMap!.pushEnabled, isTrue);
      expect(fromMap.orderUpdates, isFalse);
      expect(fromMap.ticketUpdates, isFalse);

      final direct = UserNotificationSettingsResponseDto(
        (b) => b
          ..pushEnabled = true
          ..orderUpdates = true
          ..chatMessages = true
          ..promotions = true
          ..system = true
          ..ticketUpdates = true,
      );
      expect(identical(SharedNotificationSettings.asDto(direct), direct), isTrue);
    });

    test(
      'SharedNotificationSettings applies optimistic updates, rolls back on error, and drops stale out-of-order responses',
      () async {
        var patchCalls = 0;
        var failSecondPatch = false;
        final firstPatchGate = Completer<void>();

        final dio = Dio(BaseOptions(baseUrl: 'https://example.test'))
          ..httpClientAdapter = _MockAdapter((options) async {
            if (options.method == 'GET' &&
                options.path == '/users/me/notification-settings') {
              return _jsonResponse({
                'pushEnabled': true,
                'orderUpdates': true,
                'chatMessages': true,
                'promotions': true,
                'system': true,
                'ticketUpdates': true,
              });
            }
            if (options.method == 'PATCH' &&
                options.path == '/users/me/notification-settings') {
              patchCalls++;
              final callNum = patchCalls;
              if (callNum == 1) {
                await firstPatchGate.future;
                return _jsonResponse({
                  'pushEnabled': true,
                  'orderUpdates': false,
                  'chatMessages': true,
                  'promotions': true,
                  'system': true,
                  'ticketUpdates': true,
                });
              }
              if (failSecondPatch) {
                return _jsonResponse(
                  {'message': 'common.error.internal'},
                  statusCode: 500,
                );
              }
              return _jsonResponse({
                'pushEnabled': true,
                'orderUpdates': false,
                'chatMessages': false,
                'promotions': true,
                'system': true,
                'ticketUpdates': true,
              });
            }
            return _jsonResponse(null, statusCode: 404);
          });

        final api = Api(dio: dio, serializers: standardSerializers);
        final container = ProviderContainer(
          overrides: [
            apiClientProvider.overrideWithValue(api),
            dioProvider.overrideWithValue(dio),
            tokenServiceProvider.overrideWithValue(tokenService),
            coreSocketServiceProvider.overrideWithValue(socketService),
          ],
        );
        addTearDown(container.dispose);

        container.listen(
          sharedNotificationSettingsProvider,
          (_, _) {},
          fireImmediately: true,
        );
        await Future<void>.delayed(const Duration(milliseconds: 30));

        // 1) Toggle orderUpdates=false (blocked on network), verify immediate optimistic update.
        final notifier =
            container.read(sharedNotificationSettingsProvider.notifier);
        final firstFuture = notifier.updateNotificationSetting(orderUpdates: false);
        expect(
          SharedNotificationSettings.asDto(
            container.read(sharedNotificationSettingsProvider).value,
          )?.orderUpdates,
          isFalse,
        );

        // 2) Rapid second toggle chatMessages=false before first completes.
        await notifier.updateNotificationSetting(chatMessages: false);
        expect(
          SharedNotificationSettings.asDto(
            container.read(sharedNotificationSettingsProvider).value,
          )?.chatMessages,
          isFalse,
        );

        // 3) Stale first response must NOT flip chatMessages back to true.
        firstPatchGate.complete();
        await firstFuture;
        final settled = SharedNotificationSettings.asDto(
          container.read(sharedNotificationSettingsProvider).value,
        );
        expect(settled?.orderUpdates, isFalse);
        expect(settled?.chatMessages, isFalse);

        // 4) Failed update rolls back to previous settled state cleanly.
        failSecondPatch = true;
        await expectLater(
          () => notifier.updateNotificationSetting(pushEnabled: false),
          throwsA(anything),
        );
        final rolledBack = SharedNotificationSettings.asDto(
          container.read(sharedNotificationSettingsProvider).value,
        );
        expect(rolledBack?.pushEnabled, isTrue);
      },
    );
  });
}

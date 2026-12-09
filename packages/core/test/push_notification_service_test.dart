import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:api/api.dart';
import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:test/test.dart';

class _FakeDevicesPushNotificationsApi implements DevicesPushNotificationsApi {
  final List<RegisterDeviceDto> registeredDevices = [];
  final List<String> removedTokens = [];
  bool failRegister = false;

  @override
  Future<Response<ApiControllerRoot200Response>> devicesControllerRegister({
    required RegisterDeviceDto registerDeviceDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (failRegister) {
      throw DioException(
        requestOptions: RequestOptions(path: '/devices'),
        type: DioExceptionType.connectionError,
        message: 'Simulated network failure',
      );
    }
    registeredDevices.add(registerDeviceDto);
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(path: '/devices'),
      statusCode: 201,
    );
  }

  @override
  Future<Response<ApiControllerRoot200Response>> devicesControllerRemove({
    required String token,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    removedTokens.add(token);
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(path: '/devices/$token'),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeUsersApi implements UsersApi {
  final List<UpdateUserDto> updates = [];
  int getUserCalls = 0;
  bool failUpdate = false;
  String? storedLanguage = 'AR';
  Completer<void>? getUserGate;

  @override
  Future<Response<ApiControllerRoot200Response>> usersControllerGetUser({
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    getUserCalls++;
    final gate = getUserGate;
    if (gate != null) {
      await gate.future;
    }
    final payload = standardSerializers.deserializeWith(
      ApiControllerRoot200Response.serializer,
      {
        'success': true,
        'statusCode': 200,
        'message': 'ok',
        'timestamp': '2026-12-06T00:00:00Z',
        'data': {'language': storedLanguage},
      },
    );
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(path: '/users/me'),
      statusCode: 200,
      data: payload,
    );
  }

  @override
  Future<Response<ApiControllerRoot200Response>> usersControllerUpdateUser({
    required UpdateUserDto updateUserDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (failUpdate) {
      throw DioException(
        requestOptions: RequestOptions(path: '/users/me'),
        type: DioExceptionType.connectionError,
        message: 'Simulated offline failure',
      );
    }
    updates.add(updateUserDto);
    if (updateUserDto.language != null) {
      storedLanguage = updateUserDto.language!.name;
    }
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(path: '/users/me'),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirebaseMessaging implements FirebaseMessaging {
  String? currentToken;
  String? currentApnsToken;
  RemoteMessage? initialMessage;
  final StreamController<String> tokenRefreshController =
      StreamController<String>.broadcast();
  final List<String> subscribedTopics = [];
  final List<String> unsubscribedTopics = [];
  int permissionRequests = 0;

  @override
  Future<String?> getToken({
    String? serviceWorkerScriptPath,
    String? vapidKey,
  }) async => currentToken;

  @override
  Future<String?> getAPNSToken() async => currentApnsToken;

  @override
  Future<RemoteMessage?> getInitialMessage() async => initialMessage;

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Future<void> subscribeToTopic(String topic) async {
    subscribedTopics.add(topic);
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    unsubscribedTopics.add(topic);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #requestPermission) {
      permissionRequests++;
      return Future<NotificationSettings>.value(
        const NotificationSettings(
          alert: AppleNotificationSetting.enabled,
          announcement: AppleNotificationSetting.notSupported,
          badge: AppleNotificationSetting.enabled,
          carPlay: AppleNotificationSetting.notSupported,
          lockScreen: AppleNotificationSetting.enabled,
          notificationCenter: AppleNotificationSetting.enabled,
          showPreviews: AppleShowPreviewSetting.always,
          timeSensitive: AppleNotificationSetting.notSupported,
          criticalAlert: AppleNotificationSetting.disabled,
          sound: AppleNotificationSetting.enabled,
          authorizationStatus: AuthorizationStatus.authorized,
          providesAppNotificationSettings: AppleNotificationSetting.disabled,
        ),
      );
    }
    if (invocation.memberName == #setForegroundNotificationPresentationOptions ||
        invocation.memberName == #deleteToken) {
      return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

class _FakeLocalNotificationsPlugin implements FlutterLocalNotificationsPlugin {
  void Function(NotificationResponse)? onTap;
  NotificationAppLaunchDetails? launchDetails;
  final List<Map<String, dynamic>> shown = [];
  final List<Map<String, dynamic>> cancelled = [];
  int cancelAllCalls = 0;
  int initializeCalls = 0;

  @override
  Future<NotificationAppLaunchDetails?> getNotificationAppLaunchDetails() async =>
      launchDetails;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #initialize) {
      initializeCalls++;
      onTap =
          invocation.namedArguments[#onDidReceiveNotificationResponse]
              as void Function(NotificationResponse)?;
      return Future<bool?>.value(true);
    }
    if (invocation.memberName == #resolvePlatformSpecificImplementation) {
      return null;
    }
    if (invocation.memberName == #show) {
      shown.add({
        'id': invocation.namedArguments[#id],
        'title': invocation.namedArguments[#title],
        'body': invocation.namedArguments[#body],
        'notificationDetails': invocation.namedArguments[#notificationDetails],
        'payload': invocation.namedArguments[#payload],
      });
      return Future<void>.value();
    }
    if (invocation.memberName == #cancelAll) {
      cancelAllCalls++;
      return Future<void>.value();
    }
    if (invocation.memberName == #cancel) {
      cancelled.add({
        'id': invocation.namedArguments[#id],
        'tag': invocation.namedArguments[#tag],
      });
      return Future<void>.value();
    }
    return Future<void>.value();
  }
}

class _FakeChatMessagesApi implements ChatMessagesApi {
  final List<({String conversationId, SendMessageDto dto})> sent = [];
  final List<String> markedRead = [];
  Object? sendError;

  @override
  Future<Response<ApiControllerRoot200Response>> messagesControllerSend({
    required String conversationId,
    required SendMessageDto sendMessageDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (sendError != null) throw sendError!;
    sent.add((conversationId: conversationId, dto: sendMessageDto));
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(
        path: '/chat/conversations/$conversationId/messages',
      ),
      statusCode: 201,
    );
  }

  @override
  Future<Response<ApiControllerRoot200Response>> messagesControllerMarkRead({
    required String conversationId,
    required MarkReadDto markReadDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    markedRead.add(conversationId);
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(
        path: '/chat/conversations/$conversationId/messages/read',
      ),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeOrdersApi implements OrdersApi {
  final List<({String dispatchId, RespondToDispatchDtoResponseEnum response})>
      dispatchResponses = [];
  Object? respondError;

  @override
  Future<Response<ApiControllerRoot200Response>>
      ordersControllerRespondToDispatch({
    required String dispatchId,
    required RespondToDispatchDto respondToDispatchDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (respondError != null) throw respondError!;
    dispatchResponses.add((
      dispatchId: dispatchId,
      response: respondToDispatchDto.response,
    ));
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(
        path: '/orders/driver/dispatches/$dispatchId/respond',
      ),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeDriversApi implements DriversApi {
  final List<({String requestId, bool accept})> assistResponses = [];
  Object? respondError;

  @override
  Future<Response<ApiControllerRoot200Response>>
      driversControllerRespondToAssistOffer({
    required String requestId,
    required RespondAssistOfferDto respondAssistOfferDto,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    if (respondError != null) throw respondError!;
    assistResponses.add((
      requestId: requestId,
      accept: respondAssistOfferDto.accept,
    ));
    return Response<ApiControllerRoot200Response>(
      requestOptions: RequestOptions(
        path: '/drivers/assist/$requestId/offer/respond',
      ),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeNotificationsApi implements NotificationsApi {
  final List<String> markedOneReadIds = [];

  @override
  Future<Response<NotificationsControllerGetOne200Response>>
      notificationsControllerMarkOneRead({
    required String id,
    CancelToken? cancelToken,
    Map<String, dynamic>? headers,
    Map<String, dynamic>? extra,
    ValidateStatus? validateStatus,
    ProgressCallback? onSendProgress,
    ProgressCallback? onReceiveProgress,
  }) async {
    markedOneReadIds.add(id);
    return Response<NotificationsControllerGetOne200Response>(
      requestOptions: RequestOptions(path: '/notifications/$id/read'),
      statusCode: 200,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeActionApi implements Api {
  final _FakeChatMessagesApi chatMessagesApi = _FakeChatMessagesApi();
  final _FakeOrdersApi ordersApi = _FakeOrdersApi();
  final _FakeDriversApi driversApi = _FakeDriversApi();
  final _FakeNotificationsApi notificationsApi = _FakeNotificationsApi();

  @override
  ChatMessagesApi getChatMessagesApi() => chatMessagesApi;

  @override
  OrdersApi getOrdersApi() => ordersApi;

  @override
  DriversApi getDriversApi() => driversApi;

  @override
  NotificationsApi getNotificationsApi() => notificationsApi;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('PushNotificationService', () {
    late _FakeDevicesPushNotificationsApi api;
    late _FakeFirebaseMessaging messaging;
    late _FakeLocalNotificationsPlugin localNotifications;
    late StreamController<RemoteMessage> onMessageController;
    late StreamController<RemoteMessage> onMessageOpenedAppController;
    late StreamController<bool> connectivityController;
    late PushNotificationService service;

    setUp(() {
      api = _FakeDevicesPushNotificationsApi();
      messaging = _FakeFirebaseMessaging();
      localNotifications = _FakeLocalNotificationsPlugin();
      onMessageController = StreamController<RemoteMessage>.broadcast();
      onMessageOpenedAppController =
          StreamController<RemoteMessage>.broadcast();
      connectivityController = StreamController<bool>.broadcast();

      service = PushNotificationService(
        api,
        messaging: messaging,
        localNotifications: localNotifications,
        onMessageStream: onMessageController.stream,
        onMessageOpenedAppStream: onMessageOpenedAppController.stream,
        connectivityChanges: connectivityController.stream,
      );
    });

    tearDown(() async {
      service.dispose();
      await onMessageController.close();
      await onMessageOpenedAppController.close();
      await connectivityController.close();
      await messaging.tokenRefreshController.close();
    });

    test(
      'ensureTapListenersInitialized attaches background and local tap listeners once without duplicates',
      () async {
        final received = <RemoteMessage>[];
        final sub = service.onMessageOpenedApp.listen(received.add);
        addTearDown(sub.cancel);

        await service.ensureTapListenersInitialized();
        await service.ensureTapListenersInitialized();

        expect(localNotifications.initializeCalls, 1);
        expect(localNotifications.onTap, isNotNull);

        onMessageOpenedAppController.add(
          const RemoteMessage(
            messageId: 'msg-fcm-tap',
            data: {'kind': 'wallet_topup', 'route': '/wallet'},
          ),
        );
        await Future<void>.delayed(Duration.zero);

        localNotifications.onTap!(
          NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
            payload: jsonEncode({'kind': 'wallet_topup', 'topUpId': 'topup-1'}),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        expect(received, hasLength(2));
        expect(received[0].data['route'], '/wallet');
        expect(received[1].data['topUpId'], 'topup-1');
      },
    );

    test(
      'initialize attaches tokenRefresh listener and registers delayed token on refresh',
      () async {
        // Delayed token scenario: initialized before token exists.
        messaging.currentToken = null;
        await service.initialize();
        expect(messaging.permissionRequests, 1);
        expect(api.registeredDevices, isEmpty);

        // Later token refresh (e.g., delayed APNs / FCM rotation) registers it.
        messaging.currentToken = 'fcm-token-delayed-123';
        messaging.tokenRefreshController.add('fcm-token-delayed-123');
        await Future<void>.delayed(Duration.zero);

        expect(api.registeredDevices, hasLength(1));
        expect(api.registeredDevices.first.token, 'fcm-token-delayed-123');
      },
    );

    test(
      'ensureTokenRegistered and connectivity recovery retry failed backend registration',
      () async {
        messaging.currentToken = 'fcm-token-retry';
        api.failRegister = true;

        await service.initialize();
        await service.ensureTokenRegistered();

        // Registration failed while offline, so no registered device yet.
        expect(api.registeredDevices, isEmpty);

        // Connectivity recovery resets failure and retries registration.
        api.failRegister = false;
        connectivityController.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(api.registeredDevices, hasLength(1));
        expect(api.registeredDevices.first.token, 'fcm-token-retry');

        // When token rotates, ensureTokenRegistered registers the new token.
        messaging.currentToken = 'fcm-token-retry-2';
        await service.ensureTokenRegistered();
        expect(api.registeredDevices, hasLength(2));
        expect(api.registeredDevices.last.token, 'fcm-token-retry-2');
      },
    );

    test(
      'getInitialMessage prefers FCM initialMessage and falls back to local launch payload on cold start',
      () async {
        localNotifications.launchDetails = NotificationAppLaunchDetails(
          true,
          notificationResponse: NotificationResponse(
            notificationResponseType:
                NotificationResponseType.selectedNotification,
            payload: jsonEncode({
              'kind': 'wallet_topup',
              'route': '/wallet',
              'requestId': 'req-42',
            }),
          ),
        );

        final localInitial = await service.getInitialMessage();
        expect(localInitial, isNotNull);
        expect(localInitial!.data['kind'], 'wallet_topup');
        expect(localInitial.data['requestId'], 'req-42');

        messaging.initialMessage = const RemoteMessage(
          messageId: 'fcm-initial',
          data: {'kind': 'wallet_topup', 'topUpId': 'req-99'},
        );
        final fcmInitial = await service.getInitialMessage();
        expect(fcmInitial, isNotNull);
        expect(fcmInitial!.data['topUpId'], 'req-99');
      },
    );

    test(
      'clearSessionState stops background device registration until re-initialized',
      () async {
        messaging.currentToken = 'token-1';
        await service.initialize();
        api.registeredDevices.clear();

        service.clearSessionState();

        messaging.tokenRefreshController.add('token-2');
        connectivityController.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(api.registeredDevices, isEmpty);
        expect(localNotifications.cancelAllCalls, 1);
      },
    );

    test(
      'hasActiveSession guard prevents unauthenticated /devices POST calls',
      () async {
        var loggedIn = false;
        final guardedService = PushNotificationService(
          api,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => loggedIn,
        );
        addTearDown(guardedService.dispose);

        messaging.currentToken = 'token-guarded';
        await guardedService.initialize();
        await guardedService.ensureTokenRegistered();
        expect(api.registeredDevices, isEmpty);

        loggedIn = true;
        await guardedService.ensureTokenRegistered();
        expect(api.registeredDevices, hasLength(1));
        expect(api.registeredDevices.first.token, 'token-guarded');
      },
    );

    test(
      'buffers notification taps arriving before onMessageOpenedApp listener attaches',
      () async {
        await service.ensureTapListenersInitialized();

        // Simulate tap arriving before the UI subscribes to onMessageOpenedApp.
        onMessageOpenedAppController.add(
          const RemoteMessage(
            messageId: 'early-settlement-tap',
            data: {
              'kind': 'wallet_topup',
              'route': 'wallet_topup_details',
              'requestId': 'req-early-1',
              'topUpId': 'req-early-1',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));

        final received = <RemoteMessage>[];
        final sub = service.onMessageOpenedApp.listen(received.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(received, hasLength(1));
        expect(received.first.data['kind'], 'wallet_topup');
        expect(received.first.data['requestId'], 'req-early-1');
      },
    );

    test(
      'fresh install startup and login pull saved account language without overwriting backend',
      () async {
        final usersApi = _FakeUsersApi()..storedLanguage = 'EN';
        messaging.currentToken = 'fresh-device-token';
        final localeService = PushNotificationService(
          api,
          usersApi: usersApi,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
        );
        addTearDown(localeService.dispose);

        // Fresh install defaults locally to Arabic; passive startup/push init
        // must NEVER push 'AR' to PATCH /users/me and overwrite saved 'EN'.
        localeService.setLocalLocale('ar');
        await localeService.initialize();
        await localeService.ensureTokenRegistered();
        expect(usersApi.updates, isEmpty);
        expect(usersApi.storedLanguage, 'EN');

        // Login/startup hydration pulls the user's saved 'EN' from GET /users/me.
        final accountLang = await localeService.fetchAndApplyAccountLocale();
        expect(accountLang, 'en');
        expect(localeService.localeCode, 'en');
        expect(usersApi.getUserCalls, 1);
        expect(usersApi.updates, isEmpty);
      },
    );

    test(
      'saveUserLocale persists explicit switches, retries on reconnect, and never leaks across logout',
      () async {
        var loggedIn = false;
        final usersApi = _FakeUsersApi()..storedLanguage = 'AR';
        final localeService = PushNotificationService(
          api,
          usersApi: usersApi,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => loggedIn,
        );
        addTearDown(localeService.dispose);

        // Unauthenticated: updates local localeCode without calling PATCH /users/me.
        await localeService.saveUserLocale('en');
        expect(localeService.localeCode, 'en');
        expect(usersApi.updates, isEmpty);

        // Authenticated: explicit switch saves EN, deduplicates repeat EN, then saves AR.
        loggedIn = true;
        await localeService.saveUserLocale('en');
        await localeService.saveUserLocale('en');
        expect(usersApi.updates, hasLength(1));
        expect(usersApi.updates.last.language, UpdateUserDtoLanguageEnum.EN);

        // Simulate offline failure on switch to AR, then reconnect retries automatically.
        usersApi.failUpdate = true;
        await localeService.saveUserLocale('ar');
        expect(localeService.localeCode, 'ar');
        expect(usersApi.updates, hasLength(1));

        usersApi.failUpdate = false;
        connectivityController.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(usersApi.updates, hasLength(2));
        expect(usersApi.updates.last.language, UpdateUserDtoLanguageEnum.AR);

        // Logging out clears synced/pending state so next account starts clean.
        usersApi.failUpdate = true;
        await localeService.saveUserLocale('en');
        await localeService.unregisterToken(token: 'token-1');
        usersApi.failUpdate = false;
        connectivityController.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        // Pending offline write from logged-out user must NOT fire after logout.
        expect(usersApi.updates, hasLength(2));
      },
    );

    test(
      'in-flight fetchAndApplyAccountLocale is discarded if user switches language mid-flight',
      () async {
        final gate = Completer<void>();
        final usersApi = _FakeUsersApi()
          ..storedLanguage = 'AR'
          ..getUserGate = gate;
        final localeService = PushNotificationService(
          api,
          usersApi: usersApi,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
        );
        addTearDown(localeService.dispose);

        final fetchFuture = localeService.fetchAndApplyAccountLocale();
        await Future<void>.delayed(Duration.zero);

        // User explicitly switches to English while GET /users/me is still in flight.
        await localeService.saveUserLocale('en');
        gate.complete();

        final staleResult = await fetchFuture;
        expect(staleResult, isNull);
        expect(localeService.localeCode, 'en');
        expect(usersApi.updates, hasLength(1));
        expect(usersApi.updates.last.language, UpdateUserDtoLanguageEnum.EN);
      },
    );

    test(
      'foreground local notification prefers titleAr/bodyAr in Arabic and title/body in English',
      () async {
        await service.initialize();
        await service.syncLocale('ar');

        onMessageController.add(
          const RemoteMessage(
            messageId: 'bilingual-1',
            notification: RemoteNotification(
              title: 'New Order Received',
              body: 'Order #ORD-1',
            ),
            data: {
              'title': 'New Order Received',
              'titleAr': 'طلب جديد',
              'body': 'Order #ORD-1',
              'bodyAr': 'طلب #ORD-1',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(localNotifications.shown, hasLength(1));
        expect(localNotifications.shown.last['title'], 'طلب جديد');
        expect(localNotifications.shown.last['body'], 'طلب #ORD-1');

        await service.syncLocale('en');
        onMessageController.add(
          const RemoteMessage(
            messageId: 'bilingual-2',
            notification: RemoteNotification(
              title: 'طلب جديد',
              body: 'طلب #ORD-2',
            ),
            data: {
              'title': 'New Order Received',
              'titleAr': 'طلب جديد',
              'body': 'Order #ORD-2',
              'bodyAr': 'طلب #ORD-2',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(localNotifications.shown, hasLength(2));
        expect(localNotifications.shown.last['title'], 'New Order Received');
        expect(localNotifications.shown.last['body'], 'Order #ORD-2');
      },
    );

    test('BilingualHelper falls back safely in both AR and EN when one side is blank', () {
      expect(
        BilingualHelper.getLocalizedTextStatic(
          isArabic: true,
          enText: 'Order Assigned',
          arText: '   ',
        ),
        'Order Assigned',
      );
      expect(
        BilingualHelper.getLocalizedTextStatic(
          isArabic: false,
          enText: '',
          arText: 'تم تعيين طلب',
        ),
        'تم تعيين طلب',
      );
    });

    test(
      'renders data-only chat message with Reply/Mark-as-read actions and respects shouldSuppressForeground',
      () async {
        await service.initialize();
        await service.syncLocale('en');
        service.shouldSuppressForeground = (msg) =>
            msg.data['conversationId'] == 'conv-open';

        // Suppressed when viewing conv-open.
        onMessageController.add(
          const RemoteMessage(
            messageId: 'chat-suppressed',
            data: {
              'category': 'OTLOB_CHAT',
              'type': 'CHAT_MESSAGE',
              'conversationId': 'conv-open',
              'title': 'New message',
              'body': 'Hello there',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(localNotifications.shown, isEmpty);

        // Shown for a different conversation, data-only (notification == null).
        onMessageController.add(
          const RemoteMessage(
            messageId: 'chat-data-only',
            data: {
              'category': 'OTLOB_CHAT',
              'type': 'CHAT_MESSAGE',
              'conversationId': 'conv-2',
              'notificationId': 'notif-chat-2',
              'title': 'Driver Ahmed',
              'titleAr': 'السائق أحمد',
              'body': 'I arrived outside',
              'bodyAr': 'وصلت بالخارج',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(localNotifications.shown, hasLength(1));
        final entry = localNotifications.shown.single;
        expect(entry['title'], 'Driver Ahmed');
        expect(entry['body'], 'I arrived outside');
        final details = entry['notificationDetails'] as NotificationDetails;
        expect(details.android!.channelId, PushNotificationService.chatAndroidChannelId);
        expect(details.android!.tag, 'chat_conv-2');
        expect(details.android!.actions, hasLength(2));
        expect(details.android!.actions![0].id, PushActionIds.chatReply);
        expect(details.android!.actions![0].inputs, hasLength(1));
        expect(details.android!.actions![1].id, PushActionIds.chatMarkRead);
        expect(details.iOS!.categoryIdentifier, 'OTLOB_CHAT');
      },
    );

    test(
      'renders dispatch & assist notifications with Accept/Decline actions and TTL timeoutAfter',
      () async {
        await service.initialize();
        await service.syncLocale('ar');
        final expiresAt = DateTime.now()
            .toUtc()
            .add(const Duration(seconds: 40))
            .toIso8601String();

        onMessageController.add(
          RemoteMessage(
            messageId: 'dispatch-1',
            data: {
              'category': 'OTLOB_DISPATCH',
              'type': 'ORDER_UPDATE',
              'kind': 'dispatch',
              'dispatchId': 'disp-77',
              'orderId': 'ord-77',
              'expiresAt': expiresAt,
              'title': 'New Delivery Offer',
              'titleAr': 'عرض توصيل جديد',
              'body': '25 EGP • 1.8 km',
              'bodyAr': '25 ج.م • 1.8 كم',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(localNotifications.shown, hasLength(1));
        final dispatchDetails =
            localNotifications.shown.last['notificationDetails']
                as NotificationDetails;
        expect(
          dispatchDetails.android!.channelId,
          PushNotificationService.dispatchAndroidChannelId,
        );
        expect(dispatchDetails.android!.tag, 'dispatch_disp-77');
        expect(dispatchDetails.android!.timeoutAfter, isNotNull);
        expect(dispatchDetails.android!.timeoutAfter!, greaterThan(1000));
        expect(dispatchDetails.android!.actions, hasLength(2));
        expect(
          dispatchDetails.android!.actions!.map((a) => a.id),
          [PushActionIds.dispatchAccept, PushActionIds.dispatchDecline],
        );

        onMessageController.add(
          RemoteMessage(
            messageId: 'assist-1',
            data: {
              'category': 'OTLOB_ASSIST',
              'action': 'assist_offer',
              'requestId': 'assist-9',
              'expiresAt': expiresAt,
              'title': 'Assist Request',
              'titleAr': 'طلب مساعدة',
              'body': 'Special assistance',
              'bodyAr': 'مساعدة خاصة',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final assistDetails =
            localNotifications.shown.last['notificationDetails']
                as NotificationDetails;
        expect(assistDetails.android!.tag, 'assist_offer_assist-9');
        expect(
          assistDetails.android!.actions!.map((a) => a.id),
          [PushActionIds.assistAccept, PushActionIds.assistDecline],
        );
      },
    );

    test('cancelNotificationByTag and cancelChatNotification forward id and tag to plugin', () async {
      await service.cancelNotificationByTag('dispatch_disp-9');
      await service.cancelChatNotification('conv-77');
      expect(localNotifications.cancelled, hasLength(2));
      expect(localNotifications.cancelled.first['tag'], 'dispatch_disp-9');
      expect(
        localNotifications.cancelled.first['id'],
        'dispatch_disp-9'.hashCode & 0x7fffffff,
      );
      expect(localNotifications.cancelled.last['tag'], 'chat_conv-77');
      expect(
        localNotifications.cancelled.last['id'],
        'chat_conv-77'.hashCode & 0x7fffffff,
      );
    });

    test(
      'builds stacked MessagingStyleInformation, avatar largeIcon, BigPictureStyle for photos, and BigTextStyle for alerts',
      () async {
        final fakeImage = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
        final existingPrior = MessagingStyleInformation(
          const Person(key: 'me', name: 'You'),
          messages: [
            Message(
              'Earlier text',
              DateTime.utc(2026, 12, 9, 1, 0, 0),
              const Person(key: 'driver-1', name: 'Driver Ahmed'),
            ),
          ],
        );

        final richService = PushNotificationService(
          api,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
          imageFetcher: (_) async => fakeImage,
          activeMessagingStyleLookup: (_, _) async => existingPrior,
        );
        addTearDown(richService.dispose);
        await richService.initialize();
        await richService.syncLocale('en');

        onMessageController.add(
          const RemoteMessage(
            messageId: 'rich-chat-1',
            data: {
              'category': 'OTLOB_CHAT',
              'type': 'CHAT_MESSAGE',
              'conversationId': 'conv-rich',
              'senderId': 'driver-1',
              'senderName': 'Driver Ahmed',
              'senderAvatar': 'https://cdn.example.com/avatar.png',
              'orderNumber': 'OTL-1042',
              'sentAt': '2026-12-09T01:01:00Z',
              'title': 'Driver Ahmed',
              'body': 'At the main gate now',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));

        expect(localNotifications.shown, hasLength(1));
        final chatDetails =
            localNotifications.shown.single['notificationDetails']
                as NotificationDetails;
        expect(chatDetails.android!.subText, '#OTL-1042');
        expect(
          chatDetails.android!.groupKey,
          NotificationStyleHelper.chatGroupKey,
        );
        expect(chatDetails.android!.largeIcon, isA<ByteArrayAndroidBitmap>());
        expect(chatDetails.iOS!.subtitle, '#OTL-1042');

        final messagingStyle =
            chatDetails.android!.styleInformation as MessagingStyleInformation;
        expect(messagingStyle.messages, hasLength(2));
        expect(messagingStyle.messages!.first.text, 'Earlier text');
        expect(messagingStyle.messages!.last.text, 'At the main gate now');
        expect(
          messagingStyle.messages!.last.person?.icon,
          isA<ByteArrayAndroidIcon>(),
        );

        onMessageController.add(
          const RemoteMessage(
            messageId: 'rich-chat-photo',
            data: {
              'category': 'OTLOB_CHAT',
              'type': 'CHAT_MESSAGE',
              'conversationId': 'conv-rich',
              'senderId': 'driver-1',
              'senderName': 'Driver Ahmed',
              'senderAvatar': 'https://cdn.example.com/avatar.png',
              'messageType': 'IMAGE',
              'mediaUrl': 'https://cdn.example.com/photo.jpg',
              'orderNumber': 'OTL-1042',
              'title': 'Driver Ahmed',
              'body': 'Sent a photo',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));

        expect(localNotifications.shown, hasLength(2));
        final photoDetails =
            localNotifications.shown.last['notificationDetails']
                as NotificationDetails;
        expect(
          photoDetails.android!.styleInformation,
          isA<BigPictureStyleInformation>(),
        );
        final bigPicture =
            photoDetails.android!.styleInformation as BigPictureStyleInformation;
        expect(bigPicture.showBigPictureWhenCollapsed, isTrue);
        expect(bigPicture.summaryText, 'Sent a photo');

        onMessageController.add(
          const RemoteMessage(
            messageId: 'rich-order-preparing',
            data: {
              'category': 'OTLOB_ORDER',
              'type': 'ORDER_UPDATE',
              'kind': 'order',
              'orderId': 'ord-99',
              'orderNumber': 'OTL-99',
              'orderType': 'STANDARD',
              'status': 'PREPARING',
              'vendorName': 'Burger House',
              'vendorNameAr': 'برجر هاوس',
              'title': 'Order is being prepared',
              'body': 'Order OTL-99 • Burger House',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));

        final activeOrderDetails =
            localNotifications.shown.last['notificationDetails']
                as NotificationDetails;
        expect(
          activeOrderDetails.android!.channelId,
          PushNotificationService.ordersAndroidChannelId,
        );
        expect(
          activeOrderDetails.android!.groupKey,
          NotificationStyleHelper.updatesGroupKey,
        );
        expect(activeOrderDetails.android!.subText, '#OTL-99');
        expect(activeOrderDetails.android!.showProgress, isTrue);
        expect(activeOrderDetails.android!.maxProgress, 5);
        expect(activeOrderDetails.android!.progress, 2);
        expect(activeOrderDetails.android!.actions, hasLength(1));
        expect(
          activeOrderDetails.android!.actions!.single.id,
          PushActionIds.orderView,
        );
        expect(activeOrderDetails.android!.actions!.single.title, 'Track Order');
        expect(activeOrderDetails.iOS!.categoryIdentifier, 'OTLOB_ORDER');
        expect(
          activeOrderDetails.android!.styleInformation,
          isA<BigTextStyleInformation>(),
        );
        final activeBigText =
            activeOrderDetails.android!.styleInformation as BigTextStyleInformation;
        expect(activeBigText.summaryText, 'Burger House');

        onMessageController.add(
          const RemoteMessage(
            messageId: 'rich-order-delivered',
            data: {
              'category': 'OTLOB_ORDER',
              'type': 'ORDER_UPDATE',
              'kind': 'order',
              'orderId': 'ord-99',
              'orderNumber': 'OTL-99',
              'orderType': 'STANDARD',
              'status': 'DELIVERED',
              'title': 'Order Delivered',
              'body': 'Your order arrived safely. Thank you for ordering with Otlob!',
            },
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 25));

        final orderDetails =
            localNotifications.shown.last['notificationDetails']
                as NotificationDetails;
        expect(
          orderDetails.android!.channelId,
          PushNotificationService.ordersAndroidChannelId,
        );
        expect(orderDetails.android!.showProgress, isTrue);
        expect(orderDetails.android!.progress, 5);
        expect(orderDetails.android!.actions!.single.title, 'View Order');

        await richService.cancelOrderNotification('ord-99');
        expect(localNotifications.cancelled.last['tag'], 'order_ord-99');
      },
    );

    test(
      'tapping orderView OS button routes payload to onMessageOpenedApp without invoking PushActionExecutor',
      () async {
        final fakeApi = _FakeActionApi();
        final navService = PushNotificationService(
          api,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
          actionExecutor: PushActionExecutor(
            api: fakeApi,
            localNotifications: localNotifications,
            hasSession: () async => true,
          ),
        );
        addTearDown(navService.dispose);

        final opened = <RemoteMessage>[];
        final outcomes = <PushActionOutcome>[];
        final subOpened = navService.onMessageOpenedApp.listen(opened.add);
        final subOutcome = navService.onActionOutcome.listen(outcomes.add);
        addTearDown(subOpened.cancel);
        addTearDown(subOutcome.cancel);

        await navService.ensureTapListenersInitialized();
        localNotifications.onTap!(
          NotificationResponse(
            id: 77,
            actionId: PushActionIds.orderView,
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            payload: jsonEncode({
              'category': 'OTLOB_ORDER',
              'orderId': 'ord-99',
              'orderNumber': 'OTL-99',
              'status': 'PREPARING',
            }),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(outcomes, isEmpty);
        expect(opened, hasLength(1));
        expect(opened.single.data['orderId'], 'ord-99');
      },
    );

    test(
      'inline NotificationResponse action emits PushActionOutcome without opening tap stream',
      () async {
        final fakeApi = _FakeActionApi();
        final actionService = PushNotificationService(
          api,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
          actionExecutor: PushActionExecutor(
            api: fakeApi,
            localNotifications: localNotifications,
            hasSession: () async => true,
          ),
        );
        addTearDown(actionService.dispose);

        final opened = <RemoteMessage>[];
        final outcomes = <PushActionOutcome>[];
        final subOpened = actionService.onMessageOpenedApp.listen(opened.add);
        final subOutcome = actionService.onActionOutcome.listen(outcomes.add);
        addTearDown(subOpened.cancel);
        addTearDown(subOutcome.cancel);

        await actionService.ensureTapListenersInitialized();
        localNotifications.onTap!(
          NotificationResponse(
            id: 42,
            actionId: PushActionIds.chatReply,
            input: 'On my way!',
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            payload: jsonEncode({
              'category': 'OTLOB_CHAT',
              'conversationId': 'conv-abc',
              'notificationId': 'notif-abc',
            }),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(opened, isEmpty);
        expect(outcomes, hasLength(1));
        expect(outcomes.single.kind, PushActionKind.chatReply);
        expect(outcomes.single.success, isTrue);
        expect(outcomes.single.replyText, 'On my way!');
        expect(fakeApi.chatMessagesApi.sent, hasLength(1));
        expect(fakeApi.chatMessagesApi.sent.single.conversationId, 'conv-abc');
        expect(fakeApi.chatMessagesApi.sent.single.dto.text, 'On my way!');
        expect(fakeApi.chatMessagesApi.markedRead, ['conv-abc']);
        expect(fakeApi.notificationsApi.markedOneReadIds, ['notif-abc']);
      },
    );

    test(
      'buffers pre-listener onActionOutcome events until UI listener subscribes',
      () async {
        final fakeApi = _FakeActionApi();
        final bufferedService = PushNotificationService(
          api,
          messaging: messaging,
          localNotifications: localNotifications,
          onMessageStream: onMessageController.stream,
          onMessageOpenedAppStream: onMessageOpenedAppController.stream,
          connectivityChanges: connectivityController.stream,
          hasActiveSession: () async => true,
          actionExecutor: PushActionExecutor(
            api: fakeApi,
            localNotifications: localNotifications,
            hasSession: () async => true,
          ),
        );
        addTearDown(bufferedService.dispose);

        await bufferedService.ensureTapListenersInitialized();
        // Fire action before any listener attaches to onActionOutcome.
        localNotifications.onTap!(
          NotificationResponse(
            id: 55,
            actionId: PushActionIds.dispatchAccept,
            notificationResponseType:
                NotificationResponseType.selectedNotificationAction,
            payload: jsonEncode({
              'category': 'OTLOB_DISPATCH',
              'dispatchId': 'disp-buf-1',
              'orderId': 'ord-buf-1',
            }),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));

        final flushed = <PushActionOutcome>[];
        final sub = bufferedService.onActionOutcome.listen(flushed.add);
        addTearDown(sub.cancel);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(flushed, hasLength(1));
        expect(flushed.single.kind, PushActionKind.dispatchAccept);
        expect(flushed.single.success, isTrue);
        expect(flushed.single.payload.orderId, 'ord-buf-1');
      },
    );
  });

  group('ParsedNotificationPayload', () {
    test('extracts categories, snake_case fields, and NotificationItemDto data', () {
      final item = standardSerializers.deserializeWith(
        NotificationItemDto.serializer,
        {
          'id': 'notif-dto-1',
          'userId': 'user-1',
          'title': 'Order update',
          'titleAr': 'تحديث طلب',
          'body': 'Out for delivery',
          'bodyAr': 'خرج للتوصيل',
          'type': 'ORDER_UPDATE',
          'isRead': false,
          'createdAt': '2026-12-08T00:00:00.000Z',
          'data': {
            'kind': 'order',
            'order_id': 'ord-99',
            'order_number': 'ORD-99',
            'status': 'CANCELLED',
          },
        },
      )!;

      final parsedItem = ParsedNotificationPayload.fromNotificationItem(item);
      expect(parsedItem.category, OtlobNotificationCategory.order);
      expect(parsedItem.notificationId, 'notif-dto-1');
      expect(parsedItem.orderId, 'ord-99');
      expect(parsedItem.orderNumber, 'ORD-99');
      expect(parsedItem.isCancelledOrder, isTrue);
      expect(parsedItem.notificationTag(), 'order_ord-99');

      final ticketParsed = ParsedNotificationPayload.fromMap({
        'type': 'TICKET_UPDATE',
        'ticket_id': 'tick-5',
        'ticket_number': 'TCK-5',
      });
      expect(ticketParsed.category, OtlobNotificationCategory.ticket);
      expect(ticketParsed.ticketId, 'tick-5');
      expect(ticketParsed.ticketNumber, 'TCK-5');
      expect(ticketParsed.notificationTag(), 'ticket_tick-5');

      final chatMediaParsed = ParsedNotificationPayload.fromMap({
        'category': 'OTLOB_CHAT',
        'conversationId': 'conv-5',
        'senderTitle': 'Burger House',
        'senderTitleAr': 'برجر هاوس',
        'messageType': 'IMAGE',
        'media_url': 'https://cdn.example.com/pic.jpg',
        'sent_at': '2026-12-09T01:30:00Z',
      });
      expect(chatMediaParsed.isImageMessage, isTrue);
      expect(chatMediaParsed.mediaUrl, 'https://cdn.example.com/pic.jpg');
      expect(chatMediaParsed.localizedSenderName(isArabic: true), 'برجر هاوس');
      expect(chatMediaParsed.localizedSenderName(isArabic: false), 'Burger House');
    });
  });

  group('PushActionExecutor', () {
    late _FakeActionApi fakeApi;
    late _FakeLocalNotificationsPlugin localNotifications;
    late PushActionExecutor executor;
    var hasSession = true;

    setUp(() {
      hasSession = true;
      fakeApi = _FakeActionApi();
      localNotifications = _FakeLocalNotificationsPlugin();
      executor = PushActionExecutor(
        api: fakeApi,
        localNotifications: localNotifications,
        hasSession: () async => hasSession,
      );
    });

    test('executes dispatch_accept, dispatch_decline, assist_accept, assist_decline, and chat_mark_read', () async {
      final acceptDispatch = await executor.execute(
        actionId: PushActionIds.dispatchAccept,
        rawPayload: {'dispatchId': 'd-1', 'orderId': 'o-1'},
      );
      expect(acceptDispatch?.success, isTrue);
      expect(acceptDispatch?.kind, PushActionKind.dispatchAccept);
      expect(
        fakeApi.ordersApi.dispatchResponses.single.response,
        RespondToDispatchDtoResponseEnum.ACCEPTED,
      );

      final declineDispatch = await executor.execute(
        actionId: PushActionIds.dispatchDecline,
        rawPayload: {'dispatchId': 'd-2'},
      );
      expect(declineDispatch?.success, isTrue);
      expect(declineDispatch?.kind, PushActionKind.dispatchDecline);
      expect(
        fakeApi.ordersApi.dispatchResponses.last.response,
        RespondToDispatchDtoResponseEnum.REJECTED,
      );

      final acceptAssist = await executor.execute(
        actionId: PushActionIds.assistAccept,
        rawPayload: {'action': 'assist_offer', 'requestId': 'req-1'},
      );
      expect(acceptAssist?.success, isTrue);
      expect(acceptAssist?.kind, PushActionKind.assistAccept);
      expect(fakeApi.driversApi.assistResponses.single.accept, isTrue);

      final declineAssist = await executor.execute(
        actionId: PushActionIds.assistDecline,
        rawPayload: {'action': 'assist_offer', 'requestId': 'req-2'},
      );
      expect(declineAssist?.success, isTrue);
      expect(declineAssist?.kind, PushActionKind.assistDecline);
      expect(fakeApi.driversApi.assistResponses.last.accept, isFalse);

      final markRead = await executor.execute(
        actionId: PushActionIds.chatMarkRead,
        rawPayload: {'conversationId': 'conv-9', 'notificationId': 'notif-9'},
      );
      expect(markRead?.success, isTrue);
      expect(markRead?.kind, PushActionKind.chatMarkRead);
      expect(fakeApi.chatMessagesApi.markedRead, ['conv-9']);
      expect(fakeApi.notificationsApi.markedOneReadIds, ['notif-9']);
    });

    test('handles unauthenticated, blank reply, and backend dispatch conflict cleanly', () async {
      hasSession = false;
      final unauth = await executor.execute(
        actionId: PushActionIds.dispatchAccept,
        rawPayload: {'dispatchId': 'd-unauth'},
      );
      expect(unauth?.success, isFalse);
      expect(unauth?.errorKey, 'auth_error_unauthorized');

      hasSession = true;
      final blankReply = await executor.execute(
        actionId: PushActionIds.chatReply,
        rawPayload: {'conversationId': 'conv-1'},
        inputText: '   ',
      );
      expect(blankReply, isNull);

      fakeApi.ordersApi.respondError = DioException(
        requestOptions: RequestOptions(
          path: '/orders/driver/dispatches/d-exp/respond',
        ),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(
            path: '/orders/driver/dispatches/d-exp/respond',
          ),
          statusCode: 400,
          data: {'message': 'order.error.dispatch_expired'},
        ),
      );
      final failed = await executor.execute(
        actionId: PushActionIds.dispatchAccept,
        rawPayload: {'dispatchId': 'd-exp'},
      );
      expect(failed?.success, isFalse);
      expect(failed?.errorKey, 'order_error_dispatch_expired');
      expect(
        PushActionExecutor.backgroundErrorBody('en', failed!.kind, failed.errorKey),
        contains('expired'),
      );
      expect(localNotifications.cancelled, isNotEmpty);
    });

    test('notificationTag separates coins, vendor_wallet, and driver_wallet tags from order_ tags', () {
      final coinsPayload = ParsedNotificationPayload.fromMap({
        'kind': 'coins',
        'route': '/coin-history',
        'orderId': 'ord-55',
      });
      final orderPayload = ParsedNotificationPayload.fromMap({
        'kind': 'order',
        'orderId': 'ord-55',
      });
      final vendorWalletPayload = ParsedNotificationPayload.fromMap({
        'kind': 'vendor_wallet',
        'transactionId': 'vtx-1',
      });
      final driverWalletPayload = ParsedNotificationPayload.fromMap({
        'kind': 'driver_wallet',
        'transactionId': 'dtx-1',
      });

      expect(coinsPayload.notificationTag(), 'coins_ord-55');
      expect(orderPayload.notificationTag(), 'order_ord-55');
      expect(
        coinsPayload.localNotificationId(),
        isNot(orderPayload.localNotificationId()),
      );
      expect(vendorWalletPayload.notificationTag(), 'vendor_wallet_vtx-1');
      expect(driverWalletPayload.notificationTag(), 'driver_wallet_dtx-1');

      final assistReq = ParsedNotificationPayload.fromMap({
        'kind': 'assist_request',
        'requestId': 'req-42',
        'orderId': 'ord-55',
      });
      final assistDecision = ParsedNotificationPayload.fromMap({
        'kind': 'assist',
        'orderId': 'ord-55',
      });
      final staleAlert = ParsedNotificationPayload.fromMap({
        'kind': 'stale_order_alert',
        'orderId': 'ord-55',
        'alertReason': 'VENDOR_PENDING_TOO_LONG',
      });
      final waitlistShift = ParsedNotificationPayload.fromMap({
        'shiftPoolId': 'pool-9',
        'type': 'WAITLIST_PROMOTED',
      });

      expect(assistReq.notificationTag(), 'assist_req_req-42');
      expect(assistDecision.notificationTag(), 'order_ord-55_assist');
      expect(
        staleAlert.notificationTag(),
        'stale_order_ord-55_VENDOR_PENDING_TOO_LONG',
      );
      expect(waitlistShift.notificationTag(), 'shift_waitlist_pool-9');
    });
  });
}

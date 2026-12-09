import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:api/api.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'notification_payload.dart';
import 'notification_style_helper.dart';
import 'push_action_executor.dart';

class PushNotificationService {
  static const String defaultAndroidChannelId = 'otlob_notifications_v2';
  static const String defaultAndroidChannelName = 'Otlob Notifications';
  static const String defaultAndroidChannelDescription =
      'Used for order updates, delivery requests, chat messages, and important alerts.';

  static const String chatAndroidChannelId = 'otlob_chat_v1';
  static const String chatAndroidChannelName = 'Messages & Chat';
  static const String chatAndroidChannelDescription =
      'Real-time chat notifications with quick reply actions.';

  static const String dispatchAndroidChannelId = 'otlob_dispatch_v1';
  static const String dispatchAndroidChannelName = 'Delivery & Assist Requests';
  static const String dispatchAndroidChannelDescription =
      'Urgent driver dispatch and assist offers with instant response actions.';

  static const String ordersAndroidChannelId = 'otlob_orders_v1';
  static const String ordersAndroidChannelName = 'Order Status & Updates';
  static const String ordersAndroidChannelDescription =
      'Live order progress, driver updates, and delivery alerts.';

  static const String _legacyAndroidChannelId = 'high_importance_channel';
  static const String _pushActionsChannelName = 'com.otlobegy/push_actions';

  static const AndroidNotificationChannel defaultAndroidChannel =
      AndroidNotificationChannel(
    defaultAndroidChannelId,
    defaultAndroidChannelName,
    description: defaultAndroidChannelDescription,
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.notification,
  );

  static const AndroidNotificationChannel chatAndroidChannel =
      AndroidNotificationChannel(
    chatAndroidChannelId,
    chatAndroidChannelName,
    description: chatAndroidChannelDescription,
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.notification,
  );

  static const AndroidNotificationChannel dispatchAndroidChannel =
      AndroidNotificationChannel(
    dispatchAndroidChannelId,
    dispatchAndroidChannelName,
    description: dispatchAndroidChannelDescription,
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.notification,
  );

  static const AndroidNotificationChannel ordersAndroidChannel =
      AndroidNotificationChannel(
    ordersAndroidChannelId,
    ordersAndroidChannelName,
    description: ordersAndroidChannelDescription,
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    audioAttributesUsage: AudioAttributesUsage.notification,
  );

  final FirebaseMessaging? _messagingOverride;
  final FlutterLocalNotificationsPlugin? _localNotificationsOverride;
  final Stream<RemoteMessage>? _onMessageOverride;
  final Stream<RemoteMessage>? _onMessageOpenedAppOverride;
  final PushActionExecutor _actionExecutor;
  final String? _apiBaseUrl;
  final NotificationImageFetcher? _imageFetcherOverride;
  final ActiveMessagingStyleLookup? _activeMessagingStyleLookupOverride;
  FlutterLocalNotificationsPlugin? _localNotificationsLazy;

  FirebaseMessaging get _messaging =>
      _messagingOverride ?? FirebaseMessaging.instance;
  FlutterLocalNotificationsPlugin get _localNotifications =>
      _localNotificationsOverride ??
      (_localNotificationsLazy ??= FlutterLocalNotificationsPlugin());

  final DevicesPushNotificationsApi _devicesApi;
  final UsersApi? _usersApi;
  final Future<bool> Function()? _hasActiveSession;
  final List<RemoteMessage> _bufferedOpenedMessages = [];
  late final StreamController<RemoteMessage> _openedAppController =
      StreamController<RemoteMessage>.broadcast(
        onListen: _flushBufferedOpenedMessages,
      );
  final List<PushActionOutcome> _bufferedActionOutcomes = [];
  late final StreamController<PushActionOutcome> _actionOutcomeController =
      StreamController<PushActionOutcome>.broadcast(
        onListen: _flushBufferedActionOutcomes,
      );

  /// Optional predicate allowing active screens (e.g. open chat room) to
  /// suppress duplicate foreground banners for the currently visible thread.
  bool Function(RemoteMessage message)? shouldSuppressForeground;

  bool _initialized = false;
  bool _tapListenersInitialized = false;
  bool _listenersInitialized = false;
  bool _iosMethodChannelAttached = false;
  RemoteMessage? _pendingInitialLocalMessage;
  String? _registeredToken;
  String _localeCode = 'ar';
  String? _syncedBackendLocale;
  String? _syncingBackendLocale;
  String? _pendingPersistLocale;
  int _localeMutationEpoch = 0;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundMessageSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<bool>? _connectivitySub;

  PushNotificationService(
    this._devicesApi, {
    UsersApi? usersApi,
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    Stream<RemoteMessage>? onMessageStream,
    Stream<RemoteMessage>? onMessageOpenedAppStream,
    Stream<bool>? connectivityChanges,
    Future<bool> Function()? hasActiveSession,
    PushActionExecutor? actionExecutor,
    String? apiBaseUrl,
    NotificationImageFetcher? imageFetcher,
    ActiveMessagingStyleLookup? activeMessagingStyleLookup,
  })  : _usersApi = usersApi,
        _messagingOverride = messaging,
        _localNotificationsOverride = localNotifications,
        _onMessageOverride = onMessageStream,
        _onMessageOpenedAppOverride = onMessageOpenedAppStream,
        _hasActiveSession = hasActiveSession,
        _apiBaseUrl = apiBaseUrl,
        _imageFetcherOverride = imageFetcher,
        _activeMessagingStyleLookupOverride = activeMessagingStyleLookup,
        _actionExecutor = actionExecutor ??
            PushActionExecutor(
              localNotifications: localNotifications,
              hasSession: hasActiveSession,
            ) {
    if (apiBaseUrl != null && apiBaseUrl.trim().isNotEmpty) {
      unawaited(PushActionExecutor.persistApiBaseUrl(apiBaseUrl));
    }
    if (connectivityChanges != null) {
      _connectivitySub = connectivityChanges.listen((isOnline) {
        if (!isOnline) return;
        if (_initialized) {
          unawaited(ensureTokenRegistered());
        } else if (_pendingPersistLocale != null) {
          unawaited(_flushPendingLocalePersist());
        }
      });
    }
  }

  /// Currently active UI language code (`'ar'` or `'en'`).
  String get localeCode => _localeCode;

  /// Last FCM token successfully registered with the backend in this session.
  String? get registeredToken => _registeredToken;

  /// Broadcast stream of OS notification inline button execution results
  /// (reply, mark read, dispatch accept/decline, assist accept/decline).
  Stream<PushActionOutcome> get onActionOutcome =>
      _actionOutcomeController.stream;

  static String? _parseLanguageCode(Object? raw) {
    if (raw == null) return null;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized == 'ar' ||
        normalized.startsWith('ar_') ||
        normalized.startsWith('ar-')) {
      return 'ar';
    }
    if (normalized == 'en' ||
        normalized.startsWith('en_') ||
        normalized.startsWith('en-')) {
      return 'en';
    }
    return null;
  }

  static String? _extractLanguageFromPayload(dynamic payload) {
    if (payload == null) return null;
    dynamic current = payload;

    for (var depth = 0; depth < 4 && current != null; depth++) {
      if (current is Map) {
        final direct = _parseLanguageCode(current['language']);
        if (direct != null) return direct;
        if (current.containsKey('data')) {
          current = current['data'];
          continue;
        }
        return null;
      }
      var unwrapped = false;
      try {
        final dynamic innerData = current.data;
        if (innerData != null) {
          current = innerData;
          unwrapped = true;
        }
      } catch (_) {}
      if (unwrapped) continue;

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

    return current is Map ? _parseLanguageCode(current['language']) : null;
  }

  /// Updates the local locale used for foreground notification rendering
  /// WITHOUT writing to `PATCH /users/me`.
  void setLocalLocale(String languageCode) {
    final normalized = _parseLanguageCode(languageCode) ?? 'ar';
    unawaited(PushActionExecutor.persistLocaleCode(normalized));
    if (_localeCode == normalized) return;
    _localeCode = normalized;
    if (!kIsWeb && Platform.isIOS && _tapListenersInitialized) {
      unawaited(_refreshIosCategories());
    }
  }

  /// Persists an EXPLICIT user-initiated language switch to `User.language`
  /// (`PATCH /users/me`) whenever an authenticated session is active, and
  /// updates the local locale for foreground/OS notification rendering.
  Future<void> saveUserLocale(String languageCode, {bool force = false}) async {
    final normalized = _parseLanguageCode(languageCode) ?? 'ar';
    _localeMutationEpoch++;
    setLocalLocale(normalized);

    final usersApi = _usersApi;
    if (usersApi == null) return;

    final sessionCheck = _hasActiveSession;
    if (sessionCheck != null) {
      try {
        if (!await sessionCheck()) {
          _pendingPersistLocale = null;
          return;
        }
      } catch (_) {
        return;
      }
    }

    if (!force &&
        _pendingPersistLocale == null &&
        (_syncedBackendLocale == normalized ||
            _syncingBackendLocale == normalized)) {
      return;
    }

    _pendingPersistLocale = normalized;
    await _persistLocaleToBackend(normalized);
  }

  /// Backward-compatible alias for [saveUserLocale].
  Future<void> syncLocale(String languageCode, {bool force = false}) =>
      saveUserLocale(languageCode, force: force);

  Future<void> _persistLocaleToBackend(String normalized) async {
    final usersApi = _usersApi;
    if (usersApi == null) return;
    if (_syncingBackendLocale == normalized) return;

    final sessionCheck = _hasActiveSession;
    if (sessionCheck != null) {
      try {
        if (!await sessionCheck()) {
          _pendingPersistLocale = null;
          return;
        }
      } catch (_) {
        return;
      }
    }

    _syncingBackendLocale = normalized;
    try {
      final dto = UpdateUserDto(
        (b) => b
          ..language = normalized == 'ar'
              ? UpdateUserDtoLanguageEnum.AR
              : UpdateUserDtoLanguageEnum.EN,
      );
      await usersApi
          .usersControllerUpdateUser(updateUserDto: dto)
          .timeout(const Duration(seconds: 4));
      _syncedBackendLocale = normalized;
      if (_pendingPersistLocale == normalized) {
        _pendingPersistLocale = null;
      }
      debugPrint('FCM: Saved user language ($normalized) to backend account');
    } catch (e) {
      debugPrint('FCM: Failed to save user language ($normalized): $e');
    } finally {
      if (_syncingBackendLocale == normalized) {
        _syncingBackendLocale = null;
      }
    }
  }

  Future<void> _flushPendingLocalePersist() async {
    final pending = _pendingPersistLocale;
    if (pending == null) return;
    await _persistLocaleToBackend(pending);
  }

  /// Fetches the authenticated user's saved `User.language` from `GET /users/me`
  /// and applies it locally WITHOUT overwriting the backend value.
  Future<String?> fetchAndApplyAccountLocale() async {
    final usersApi = _usersApi;
    if (usersApi == null) return null;

    final sessionCheck = _hasActiveSession;
    if (sessionCheck != null) {
      try {
        if (!await sessionCheck()) return null;
      } catch (_) {
        return null;
      }
    }

    final pending = _pendingPersistLocale;
    if (pending != null) {
      await _persistLocaleToBackend(pending);
      return pending;
    }

    final epoch = _localeMutationEpoch;
    try {
      final response = await usersApi
          .usersControllerGetUser()
          .timeout(const Duration(seconds: 5));
      final backendLang = _extractLanguageFromPayload(response.data);
      if (backendLang == null) return null;

      if (_localeMutationEpoch != epoch) return null;
      if (sessionCheck != null) {
        try {
          if (!await sessionCheck()) return null;
        } catch (_) {
          return null;
        }
      }

      setLocalLocale(backendLang);
      _syncedBackendLocale = backendLang;
      debugPrint('FCM: Hydrated account language ($backendLang) from backend');
      return backendLang;
    } catch (e) {
      debugPrint('FCM: Failed to fetch account language: $e');
      return null;
    }
  }

  /// Clears per-account locale sync state on logout so pending writes do not
  /// leak across accounts.
  void clearAccountLocaleState() {
    _localeMutationEpoch++;
    _syncedBackendLocale = null;
    _syncingBackendLocale = null;
    _pendingPersistLocale = null;
  }

  /// Clears session push registration state on logout so background token
  /// refresh or connectivity recovery never re-registers after sign-out.
  void clearSessionState() {
    clearAccountLocaleState();
    _initialized = false;
    _registeredToken = null;
    _bufferedOpenedMessages.clear();
    _bufferedActionOutcomes.clear();
    _pendingInitialLocalMessage = null;
    try {
      unawaited(
        _localNotifications
            .cancelAll()
            .timeout(const Duration(seconds: 2))
            .catchError((_) {}),
      );
    } catch (_) {}
  }

  /// Attaches notification tap & OS action listeners early without prompting
  /// for runtime notification permissions.
  Future<void> ensureTapListenersInitialized() async {
    if (_tapListenersInitialized) return;
    _tapListenersInitialized = true;

    try {
      final initSettings = _buildInitializationSettings(_localeCode);
      await _localNotifications
          .initialize(
            settings: initSettings,
            onDidReceiveNotificationResponse: _handleLocalNotificationResponse,
            onDidReceiveBackgroundNotificationResponse:
                firebaseMessagingBackgroundNotificationResponse,
          )
          .timeout(const Duration(seconds: 3));

      final launchDetails = await _localNotifications
          .getNotificationAppLaunchDetails()
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse != null) {
        final launchResponse = launchDetails!.notificationResponse!;
        final actionId = launchResponse.actionId;
        if (PushActionIds.isKnown(actionId)) {
          unawaited(_handleLocalActionResponse(launchResponse));
        } else {
          _pendingInitialLocalMessage ??=
              _decodeLocalPayload(launchResponse.payload);
        }
      }
    } catch (e) {
      debugPrint('FCM: Local notification tap setup warning: $e');
    }

    _attachIosPushActionsBridge();

    try {
      final openedStream =
          _onMessageOpenedAppOverride ?? FirebaseMessaging.onMessageOpenedApp;
      _openedAppSub ??= openedStream.listen((RemoteMessage message) {
        debugPrint('Message clicked! Routing to payload: ${message.data}');
        _emitOpenedApp(message);
      });
    } catch (e) {
      debugPrint('FCM: onMessageOpenedApp listener warning: $e');
    }
  }

  void _attachIosPushActionsBridge() {
    if (_iosMethodChannelAttached || kIsWeb || !Platform.isIOS) return;
    _iosMethodChannelAttached = true;
    try {
      const channel = MethodChannel(_pushActionsChannelName);
      channel.setMethodCallHandler((call) async {
        if (call.method == 'onPushAction' && call.arguments is Map) {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          await _handleBridgedIosAction(args);
        }
      });
      unawaited(() async {
        try {
          final pending =
              await channel.invokeMethod<dynamic>('getPendingPushAction');
          if (pending is List) {
            for (final entry in pending) {
              if (entry is Map) {
                await _handleBridgedIosAction(Map<String, dynamic>.from(entry));
              }
            }
          } else if (pending is Map) {
            await _handleBridgedIosAction(Map<String, dynamic>.from(pending));
          }
        } catch (_) {}
      }());
    } catch (e) {
      debugPrint('FCM: iOS action channel setup warning: $e');
    }
  }

  Future<void> _handleBridgedIosAction(Map<String, dynamic> args) async {
    final actionId = args['actionId']?.toString();
    final rawPayload = args['payload'] is Map
        ? Map<String, dynamic>.from(args['payload'] as Map)
        : <String, dynamic>{};
    if (PushActionIds.isNavigationAction(actionId)) {
      if (rawPayload.isNotEmpty) {
        _emitOpenedApp(RemoteMessage(data: rawPayload));
      }
      return;
    }
    if (actionId == null || !PushActionIds.isKnown(actionId)) return;
    final input = args['input']?.toString();
    final outcome = await _actionExecutor.execute(
      actionId: actionId,
      rawPayload: rawPayload,
      inputText: input,
    );
    if (outcome != null) {
      _emitActionOutcome(outcome);
    }
  }

  Future<void> _refreshIosCategories() async {
    try {
      await _localNotifications
          .initialize(
            settings: _buildInitializationSettings(_localeCode),
            onDidReceiveNotificationResponse: _handleLocalNotificationResponse,
            onDidReceiveBackgroundNotificationResponse:
                firebaseMessagingBackgroundNotificationResponse,
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  void _emitOpenedApp(RemoteMessage message) {
    if (_openedAppController.isClosed) return;
    if (_openedAppController.hasListener) {
      _openedAppController.add(message);
    } else {
      _bufferedOpenedMessages.add(message);
    }
  }

  void _emitActionOutcome(PushActionOutcome outcome) {
    if (_actionOutcomeController.isClosed) return;
    if (_actionOutcomeController.hasListener) {
      _actionOutcomeController.add(outcome);
    } else {
      _bufferedActionOutcomes.add(outcome);
    }
  }

  void _flushBufferedActionOutcomes() {
    if (_bufferedActionOutcomes.isEmpty || _actionOutcomeController.isClosed) {
      return;
    }
    final pending = List<PushActionOutcome>.from(_bufferedActionOutcomes);
    _bufferedActionOutcomes.clear();
    scheduleMicrotask(() {
      if (_actionOutcomeController.isClosed) return;
      for (final outcome in pending) {
        _actionOutcomeController.add(outcome);
      }
    });
  }

  void _flushBufferedOpenedMessages() {
    if (_bufferedOpenedMessages.isEmpty || _openedAppController.isClosed) {
      return;
    }
    final pending = List<RemoteMessage>.from(_bufferedOpenedMessages);
    _bufferedOpenedMessages.clear();
    scheduleMicrotask(() {
      if (_openedAppController.isClosed) return;
      for (final msg in pending) {
        _openedAppController.add(msg);
      }
    });
  }

  Future<void> initialize() async {
    _initialized = true;
    if (_apiBaseUrl != null && _apiBaseUrl.trim().isNotEmpty) {
      await PushActionExecutor.persistApiBaseUrl(_apiBaseUrl);
    }

    try {
      final settings = await _messaging
          .requestPermission(
            alert: true,
            badge: true,
            sound: true,
          )
          .timeout(const Duration(seconds: 5));

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        debugPrint('User granted permission for push notifications');
      }
    } catch (e) {
      debugPrint('FCM: Permission request skipped or timed out: $e');
    }

    if (!kIsWeb && Platform.isIOS) {
      try {
        await _messaging
            .setForegroundNotificationPresentationOptions(
              alert: true,
              badge: true,
              sound: true,
            )
            .timeout(const Duration(seconds: 3));
      } catch (e) {
        debugPrint('FCM: Failed to set iOS foreground presentation options: $e');
      }
    }

    await ensureTapListenersInitialized();

    if (!_listenersInitialized) {
      try {
        await _createAndroidNotificationChannels(_localNotifications);
      } catch (e) {
        debugPrint('FCM: Android notification channel warning: $e');
      }

      _tokenRefreshSub ??= _messaging.onTokenRefresh.listen((newToken) async {
        if (!_initialized) return;
        debugPrint('FCM Token refreshed: $newToken');
        await _registerToken(newToken);
      });

      final msgStream = _onMessageOverride ?? FirebaseMessaging.onMessage;
      _foregroundMessageSub ??= msgStream.listen((RemoteMessage message) {
        debugPrint(
          'Received foreground message: ${message.notification?.title ?? message.data['title']}',
        );
        _handleRemoteMessage(message);
      });

      _listenersInitialized = true;
    }

    final token = await getToken();
    if (token != null) {
      debugPrint('FCM Token: $token');
      await _registerToken(token);
    }
    unawaited(_flushPendingLocalePersist());
  }

  /// Retries FCM token registration if a previous attempt failed or iOS APNs
  /// registration completed asynchronously after startup.
  Future<void> ensureTokenRegistered() async {
    final token = await getToken(waitForApns: false);
    if (token != null && _registeredToken != token) {
      await _registerToken(token);
    }
    unawaited(_flushPendingLocalePersist());
  }

  Stream<RemoteMessage> get onMessage =>
      _onMessageOverride ?? FirebaseMessaging.onMessage;
  Stream<RemoteMessage> get onMessageOpenedApp => _openedAppController.stream;

  Future<RemoteMessage?> getInitialMessage() async {
    try {
      final fcmInitial = await _messaging.getInitialMessage();
      if (fcmInitial != null) return fcmInitial;
    } catch (e) {
      debugPrint('FCM: getInitialMessage warning: $e');
    }

    final pendingLocal = _pendingInitialLocalMessage;
    _pendingInitialLocalMessage = null;
    if (pendingLocal != null) return pendingLocal;

    try {
      final launchDetails =
          await _localNotifications.getNotificationAppLaunchDetails();
      if (launchDetails?.didNotificationLaunchApp == true &&
          launchDetails?.notificationResponse != null &&
          !PushActionIds.isKnown(launchDetails!.notificationResponse!.actionId)) {
        return _decodeLocalPayload(launchDetails.notificationResponse!.payload);
      }
    } catch (_) {}
    return null;
  }

  void _handleLocalNotificationResponse(NotificationResponse response) {
    final actionId = response.actionId;
    if (PushActionIds.isKnown(actionId)) {
      unawaited(_handleLocalActionResponse(response));
      return;
    }

    final message = _decodeLocalPayload(response.payload);
    if (message != null) {
      _emitOpenedApp(message);
    }
  }

  Future<void> _handleLocalActionResponse(NotificationResponse response) async {
    final actionId = response.actionId;
    if (actionId == null || !PushActionIds.isKnown(actionId)) return;
    final payload = PushActionExecutor.decodePayloadJson(response.payload);
    if (payload == null) return;

    final outcome = await _actionExecutor.execute(
      actionId: actionId,
      rawPayload: payload,
      inputText: response.input,
      notificationId: response.id,
    );
    if (outcome != null) {
      _emitActionOutcome(outcome);
    }
  }

  RemoteMessage? _decodeLocalPayload(String? payload) {
    final map = PushActionExecutor.decodePayloadJson(payload);
    return map != null ? RemoteMessage(data: map) : null;
  }

  Future<bool> _registerToken(String token) async {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return false;
    final sessionCheck = _hasActiveSession;
    if (sessionCheck != null) {
      try {
        if (!await sessionCheck()) return false;
      } catch (_) {
        return false;
      }
    }
    try {
      final platform = kIsWeb
          ? RegisterDeviceDtoPlatformEnum.WEB
          : (Platform.isIOS
              ? RegisterDeviceDtoPlatformEnum.IOS
              : RegisterDeviceDtoPlatformEnum.ANDROID);

      final dto = RegisterDeviceDto((b) => b
        ..token = trimmed
        ..platform = platform);

      await _devicesApi
          .devicesControllerRegister(registerDeviceDto: dto)
          .timeout(const Duration(seconds: 5));
      _registeredToken = trimmed;
      debugPrint('FCM Token registered with backend successfully ($platform)');
      return true;
    } catch (e) {
      _registeredToken = null;
      debugPrint('Failed to register FCM token: $e');
      return false;
    }
  }

  Future<void> unregisterToken({
    String? token,
    bool waitForApns = true,
  }) async {
    clearSessionState();
    try {
      final resolvedToken = token ?? await getToken(waitForApns: waitForApns);
      if (resolvedToken != null) {
        await _devicesApi
            .devicesControllerRemove(token: resolvedToken)
            .timeout(const Duration(seconds: 3));
        _registeredToken = null;
        debugPrint('FCM Token removed from backend successfully');
      }
    } catch (e) {
      debugPrint('Failed to unregister FCM token: $e');
    }
  }

  Future<void> cancelNotificationByTag(String tag, {int? id}) async {
    try {
      await _localNotifications
          .cancel(id: id ?? (tag.hashCode & 0x7fffffff), tag: tag)
          .timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  /// Clears any stacked chat OS notification for [conversationId] once the user
  /// opens or reads that conversation inside the app.
  Future<void> cancelChatNotification(String? conversationId) async {
    final clean = conversationId?.trim();
    if (clean == null || clean.isEmpty) return;
    await cancelNotificationByTag('chat_$clean');
  }

  /// Clears any active order OS notification for [orderId] once the user
  /// opens the corresponding order tracking or details screen inside the app.
  Future<void> cancelOrderNotification(String? orderId) async {
    final clean = orderId?.trim();
    if (clean == null || clean.isEmpty) return;
    await cancelNotificationByTag('order_$clean');
  }

  void showLocalNotification({
    required String title,
    required String body,
    int? id,
    Map<String, dynamic>? data,
  }) {
    final parsed = ParsedNotificationPayload.fromMap(data ?? const {});
    final details = buildNotificationDetails(
      parsed,
      localeCode: _localeCode,
      title: title,
      body: body,
    );

    _localNotifications.show(
      id: id ?? parsed.localNotificationId(),
      title: title,
      body: body,
      notificationDetails: details,
      payload: data != null && data.isNotEmpty ? jsonEncode(data) : null,
    );
  }

  static String _firstNonEmpty(List<Object?> candidates) {
    for (final candidate in candidates) {
      if (candidate == null) continue;
      final value = candidate.toString();
      if (value.trim().isNotEmpty) return value;
    }
    return '';
  }

  static ({String title, String body}) resolveLocalizedCopy(
    RemoteMessage message, {
    required String localeCode,
  }) {
    final data = message.data;
    final notification = message.notification;
    final isArabic = localeCode == 'ar';
    final resolvedTitle = isArabic
        ? _firstNonEmpty([
            data['titleAr'],
            notification?.title,
            data['title'],
          ])
        : _firstNonEmpty([
            data['title'],
            notification?.title,
            data['titleAr'],
          ]);
    final resolvedBody = isArabic
        ? _firstNonEmpty([
            data['bodyAr'],
            notification?.body,
            data['body'],
            resolvedTitle,
          ])
        : _firstNonEmpty([
            data['body'],
            notification?.body,
            data['bodyAr'],
            resolvedTitle,
          ]);
    return (title: resolvedTitle, body: resolvedBody);
  }

  void _handleRemoteMessage(RemoteMessage message) {
    if (shouldSuppressForeground?.call(message) == true) return;

    final notification = message.notification;
    // On iOS, native APNs banner presentation already handles messages that
    // carry a notification payload in foreground. Only render locally on iOS
    // when the push has no APNs alert payload (`notification == null`).
    if (!kIsWeb && Platform.isIOS && notification != null) return;

    final copy = resolveLocalizedCopy(message, localeCode: _localeCode);
    if (copy.title.isEmpty && copy.body.isEmpty) return;

    final parsed = ParsedNotificationPayload.fromMap(message.data);
    final notificationId = parsed.localNotificationId(message.messageId);
    final hasRemoteVisuals = NotificationStyleHelper.resolveImageUrl(
              parsed.senderAvatar,
              apiBaseUrl: _apiBaseUrl,
            ) !=
            null ||
        (parsed.isImageMessage &&
            NotificationStyleHelper.resolveImageUrl(
                  parsed.mediaUrl,
                  apiBaseUrl: _apiBaseUrl,
                ) !=
                null);
    final needsAsyncEnrichment = _imageFetcherOverride != null ||
        _activeMessagingStyleLookupOverride != null ||
        (!kIsWeb && Platform.isAndroid && (parsed.isChat || hasRemoteVisuals));

    if (!needsAsyncEnrichment) {
      showLocalNotification(
        title: copy.title,
        body: copy.body,
        id: notificationId,
        data: message.data,
      );
      return;
    }

    unawaited(
      showEnrichedLocalNotification(
        plugin: _localNotifications,
        parsed: parsed,
        notificationId: notificationId,
        title: copy.title,
        body: copy.body,
        localeCode: _localeCode,
        data: message.data,
        apiBaseUrl: _apiBaseUrl,
        imageFetcher: _imageFetcherOverride,
        activeMessagingStyleLookup: _activeMessagingStyleLookupOverride,
      ),
    );
  }

  static Future<void> showEnrichedLocalNotification({
    required FlutterLocalNotificationsPlugin plugin,
    required ParsedNotificationPayload parsed,
    required int notificationId,
    required String title,
    required String body,
    required String localeCode,
    required Map<String, dynamic> data,
    String? apiBaseUrl,
    NotificationImageFetcher? imageFetcher,
    ActiveMessagingStyleLookup? activeMessagingStyleLookup,
  }) async {
    final assets = await NotificationStyleHelper.loadRichAssets(
      plugin: plugin,
      parsed: parsed,
      notificationId: notificationId,
      apiBaseUrl: apiBaseUrl,
      imageFetcher: imageFetcher,
      activeMessagingStyleLookup: activeMessagingStyleLookup,
    );

    final details = buildNotificationDetails(
      parsed,
      localeCode: localeCode,
      title: title,
      body: body,
      avatarBytes: assets.avatarBytes,
      mediaBytes: assets.mediaBytes,
      existingMessagingStyle: assets.existingMessagingStyle,
    );

    await plugin.show(
      id: notificationId,
      title: title,
      body: body,
      notificationDetails: details,
      payload: data.isNotEmpty ? jsonEncode(data) : null,
    );
  }

  Future<String?> getToken({bool waitForApns = true}) async {
    try {
      if (!kIsWeb && Platform.isIOS) {
        String? apnsToken = await _messaging
            .getAPNSToken()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (waitForApns && apnsToken == null) {
          for (var i = 0; i < 3 && apnsToken == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            apnsToken = await _messaging
                .getAPNSToken()
                .timeout(const Duration(seconds: 2), onTimeout: () => null);
          }
        }
        if (apnsToken == null) {
          debugPrint(
            'FCM: APNs token not yet available on iOS; deferring to onTokenRefresh.',
          );
          return null;
        }
      }
      return await _messaging
          .getToken()
          .timeout(const Duration(seconds: 5), onTimeout: () => null);
    } catch (e) {
      debugPrint('FCM: Failed to retrieve token: $e');
      return null;
    }
  }

  void dispose() {
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_foregroundMessageSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    unawaited(_connectivitySub?.cancel());
    unawaited(_openedAppController.close());
    unawaited(_actionOutcomeController.close());
  }

  static InitializationSettings _buildInitializationSettings(String localeCode) {
    const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
    final darwinInit = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
      notificationCategories: buildDarwinCategories(localeCode),
    );
    return InitializationSettings(
      android: androidInit,
      iOS: darwinInit,
    );
  }

  static List<DarwinNotificationCategory> buildDarwinCategories(
    String localeCode,
  ) {
    final isAr = localeCode == 'ar';
    return [
      DarwinNotificationCategory(
        OtlobNotificationCategory.chat.wireValue,
        actions: [
          DarwinNotificationAction.text(
            PushActionIds.chatReply,
            isAr ? 'رد' : 'Reply',
            buttonTitle: isAr ? 'إرسال' : 'Send',
            placeholder: isAr ? 'اكتب رسالة...' : 'Type a message...',
            options: const {DarwinNotificationActionOption.authenticationRequired},
          ),
          DarwinNotificationAction.plain(
            PushActionIds.chatMarkRead,
            isAr ? 'تحديد كمقروء' : 'Mark as read',
          ),
        ],
      ),
      DarwinNotificationCategory(
        OtlobNotificationCategory.dispatch.wireValue,
        actions: [
          DarwinNotificationAction.plain(
            PushActionIds.dispatchAccept,
            isAr ? 'قبول' : 'Accept',
            options: const {
              DarwinNotificationActionOption.foreground,
              DarwinNotificationActionOption.authenticationRequired,
            },
          ),
          DarwinNotificationAction.plain(
            PushActionIds.dispatchDecline,
            isAr ? 'رفض' : 'Decline',
            options: const {DarwinNotificationActionOption.destructive},
          ),
        ],
      ),
      DarwinNotificationCategory(
        OtlobNotificationCategory.assist.wireValue,
        actions: [
          DarwinNotificationAction.plain(
            PushActionIds.assistAccept,
            isAr ? 'قبول' : 'Accept',
            options: const {
              DarwinNotificationActionOption.foreground,
              DarwinNotificationActionOption.authenticationRequired,
            },
          ),
          DarwinNotificationAction.plain(
            PushActionIds.assistDecline,
            isAr ? 'رفض' : 'Decline',
            options: const {DarwinNotificationActionOption.destructive},
          ),
        ],
      ),
      DarwinNotificationCategory(
        OtlobNotificationCategory.order.wireValue,
        actions: [
          DarwinNotificationAction.plain(
            PushActionIds.orderView,
            isAr ? 'عرض الطلب' : 'View Order',
            options: const {DarwinNotificationActionOption.foreground},
          ),
        ],
      ),
    ];
  }

  static NotificationDetails buildNotificationDetails(
    ParsedNotificationPayload parsed, {
    required String localeCode,
    String? title,
    String? body,
    Uint8List? avatarBytes,
    Uint8List? mediaBytes,
    MessagingStyleInformation? existingMessagingStyle,
  }) {
    final isAr = localeCode == 'ar';
    String channelId = defaultAndroidChannelId;
    String channelName = defaultAndroidChannelName;
    String channelDescription = defaultAndroidChannelDescription;
    List<AndroidNotificationAction>? actions;
    int? timeoutAfter;

    if (parsed.isChat) {
      channelId = chatAndroidChannelId;
      channelName = chatAndroidChannelName;
      channelDescription = chatAndroidChannelDescription;
      actions = [
        AndroidNotificationAction(
          PushActionIds.chatReply,
          isAr ? 'رد' : 'Reply',
          allowGeneratedReplies: true,
          cancelNotification: true,
          inputs: [
            AndroidNotificationActionInput(
              allowFreeFormInput: true,
              label: isAr ? 'اكتب رسالة...' : 'Type a message...',
            ),
          ],
        ),
        AndroidNotificationAction(
          PushActionIds.chatMarkRead,
          isAr ? 'تحديد كمقروء' : 'Mark as read',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ];
    } else if (parsed.isDispatch) {
      channelId = dispatchAndroidChannelId;
      channelName = dispatchAndroidChannelName;
      channelDescription = dispatchAndroidChannelDescription;
      timeoutAfter = parsed.remainingTtlMillis();
      actions = [
        AndroidNotificationAction(
          PushActionIds.dispatchAccept,
          isAr ? 'قبول' : 'Accept',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          PushActionIds.dispatchDecline,
          isAr ? 'رفض' : 'Decline',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ];
    } else if (parsed.isAssistOffer) {
      channelId = dispatchAndroidChannelId;
      channelName = dispatchAndroidChannelName;
      channelDescription = dispatchAndroidChannelDescription;
      timeoutAfter = parsed.remainingTtlMillis();
      actions = [
        AndroidNotificationAction(
          PushActionIds.assistAccept,
          isAr ? 'قبول' : 'Accept',
          showsUserInterface: true,
          cancelNotification: true,
        ),
        AndroidNotificationAction(
          PushActionIds.assistDecline,
          isAr ? 'رفض' : 'Decline',
          showsUserInterface: false,
          cancelNotification: true,
        ),
      ];
    } else if (parsed.category == OtlobNotificationCategory.order) {
      channelId = ordersAndroidChannelId;
      channelName = ordersAndroidChannelName;
      channelDescription = ordersAndroidChannelDescription;
      if (parsed.orderId != null && parsed.orderId!.isNotEmpty) {
        final actionLabel = parsed.isActiveTrackableOrder
            ? (isAr ? 'تتبع الطلب' : 'Track Order')
            : (isAr ? 'عرض الطلب' : 'View Order');
        actions = [
          AndroidNotificationAction(
            PushActionIds.orderView,
            actionLabel,
            showsUserInterface: true,
            cancelNotification: true,
          ),
        ];
      }
    }

    final tag = parsed.notificationTag();
    final subText = NotificationStyleHelper.subTextFor(parsed);
    final orderProg = NotificationStyleHelper.androidProgressFor(parsed);
    final styleInformation = NotificationStyleHelper.buildStyleInformation(
      parsed: parsed,
      localeCode: localeCode,
      title: title,
      body: body,
      avatarBytes: avatarBytes,
      mediaBytes: mediaBytes,
      existingMessagingStyle: existingMessagingStyle,
    );
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.notification,
      styleInformation: styleInformation,
      largeIcon:
          avatarBytes != null ? ByteArrayAndroidBitmap(avatarBytes) : null,
      showProgress: orderProg != null,
      maxProgress: orderProg?.maxProgress ?? 0,
      progress: orderProg?.progress ?? 0,
      groupKey: NotificationStyleHelper.androidGroupKeyFor(parsed),
      subText: subText,
      tag: tag,
      timeoutAfter: timeoutAfter,
      actions: actions,
    );

    final iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
      subtitle: subText,
      categoryIdentifier: parsed.category.wireValue,
      threadIdentifier: tag,
    );

    return NotificationDetails(android: androidDetails, iOS: iosDetails);
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundNotificationResponse(
  NotificationResponse response,
) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
  } catch (_) {}

  final actionId = response.actionId;
  if (actionId == null || !PushActionIds.isKnown(actionId)) return;
  final payload = PushActionExecutor.decodePayloadJson(response.payload);
  if (payload == null) return;

  final outcome = await const PushActionExecutor().execute(
    actionId: actionId,
    rawPayload: payload,
    inputText: response.input,
    notificationId: response.id,
  );

  if (outcome != null && !outcome.success) {
    try {
      final localeCode = await PushActionExecutor.resolveLocaleCode(
        fallbackLang: payload['lang']?.toString(),
      );
      final plugin = FlutterLocalNotificationsPlugin();
      await plugin.initialize(
        settings: PushNotificationService._buildInitializationSettings(localeCode),
        onDidReceiveBackgroundNotificationResponse:
            firebaseMessagingBackgroundNotificationResponse,
      );
      await _createAndroidNotificationChannels(plugin);
      await plugin.show(
        id: (outcome.payload.localNotificationId() ^ 0x3f) & 0x7fffffff,
        title: PushActionExecutor.backgroundErrorTitle(localeCode),
        body: PushActionExecutor.backgroundErrorBody(
          localeCode,
          outcome.kind,
          outcome.errorKey,
        ),
        notificationDetails: PushNotificationService.buildNotificationDetails(
          ParsedNotificationPayload.fromMap(const {}),
          localeCode: localeCode,
        ),
      );
    } catch (e) {
      debugPrint('FCM background error alert failed: $e');
    }
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
  } catch (_) {}
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('Background Firebase initialization warning: $e');
  }

  // Only data-only messages (e.g. Android OTLOB_CHAT / OTLOB_DISPATCH /
  // OTLOB_ASSIST) need manual local notification rendering with OS buttons.
  if (message.notification != null || message.data.isEmpty) {
    debugPrint('Handling a background message: ${message.messageId}');
    return;
  }

  try {
    final localeCode = await PushActionExecutor.resolveLocaleCode(
      fallbackLang: message.data['lang']?.toString(),
    );
    final copy = PushNotificationService.resolveLocalizedCopy(
      message,
      localeCode: localeCode,
    );
    if (copy.title.isEmpty && copy.body.isEmpty) return;

    final parsed = ParsedNotificationPayload.fromMap(message.data);
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: PushNotificationService._buildInitializationSettings(localeCode),
      onDidReceiveBackgroundNotificationResponse:
          firebaseMessagingBackgroundNotificationResponse,
    );
    await _createAndroidNotificationChannels(plugin);
    final needsRelativeBaseUrl =
        (parsed.senderAvatar != null &&
            parsed.senderAvatar!.trim().startsWith('/')) ||
        (parsed.isImageMessage &&
            parsed.mediaUrl != null &&
            parsed.mediaUrl!.trim().startsWith('/'));
    final baseUrl =
        needsRelativeBaseUrl ? await PushActionExecutor.resolveBaseUrl() : null;
    await PushNotificationService.showEnrichedLocalNotification(
      plugin: plugin,
      parsed: parsed,
      notificationId: parsed.localNotificationId(message.messageId),
      title: copy.title,
      body: copy.body,
      localeCode: localeCode,
      data: message.data,
      apiBaseUrl: baseUrl,
    );
  } catch (e) {
    debugPrint('FCM background data-only render warning: $e');
  }
}

void registerPushNotificationBackgroundHandler() {
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
}

Future<void> _createAndroidNotificationChannels(
  FlutterLocalNotificationsPlugin plugin,
) async {
  if (kIsWeb || !Platform.isAndroid) return;
  final androidPlugin = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  if (androidPlugin == null) return;

  for (final channel in const [
    PushNotificationService.defaultAndroidChannel,
    PushNotificationService.chatAndroidChannel,
    PushNotificationService.dispatchAndroidChannel,
    PushNotificationService.ordersAndroidChannel,
  ]) {
    await androidPlugin
        .createNotificationChannel(channel)
        .timeout(const Duration(seconds: 2));
  }

  try {
    await androidPlugin
        .deleteNotificationChannel(
          channelId: PushNotificationService._legacyAndroidChannelId,
        )
        .timeout(const Duration(seconds: 2));
  } catch (_) {}
}

/// Ensures high-importance Android notification channels (with default sound
/// & vibration enabled) exist before background pushes arrive.
Future<void> ensurePushNotificationChannel() async {
  try {
    await _createAndroidNotificationChannels(FlutterLocalNotificationsPlugin());
  } catch (e) {
    debugPrint('FCM: Notification channel setup warning: $e');
  }
}

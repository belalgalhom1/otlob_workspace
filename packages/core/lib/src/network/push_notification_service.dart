import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:api/api.dart';
import 'package:firebase_core/firebase_core.dart';

class PushNotificationService {
  static const String defaultAndroidChannelId = 'otlob_notifications_v2';
  static const String defaultAndroidChannelName = 'Otlob Notifications';
  static const String defaultAndroidChannelDescription =
      'Used for order updates, delivery requests, chat messages, and important alerts.';
  static const String _legacyAndroidChannelId = 'high_importance_channel';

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

  final FirebaseMessaging? _messagingOverride;
  final FlutterLocalNotificationsPlugin? _localNotificationsOverride;
  final Stream<RemoteMessage>? _onMessageOverride;
  final Stream<RemoteMessage>? _onMessageOpenedAppOverride;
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
  bool _initialized = false;
  bool _tapListenersInitialized = false;
  bool _listenersInitialized = false;
  bool _topicsSubscribed = false;
  RemoteMessage? _pendingInitialLocalMessage;
  String? _registeredToken;
  String? _pendingTopicRole;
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
  })  : _usersApi = usersApi,
        _messagingOverride = messaging,
        _localNotificationsOverride = localNotifications,
        _onMessageOverride = onMessageStream,
        _onMessageOpenedAppOverride = onMessageOpenedAppStream,
        _hasActiveSession = hasActiveSession {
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

  static String? _parseLanguageCode(Object? raw) {
    if (raw == null) return null;
    final normalized = raw.toString().trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized == 'ar' || normalized.startsWith('ar_') || normalized.startsWith('ar-')) {
      return 'ar';
    }
    if (normalized == 'en' || normalized.startsWith('en_') || normalized.startsWith('en-')) {
      return 'en';
    }
    return null;
  }

  static String? _extractLanguageFromPayload(dynamic payload) {
    if (payload == null) return null;
    dynamic current = payload;

    // Unwrap ApiControllerRoot200Response / JsonObject / BuiltMap wrappers
    // without depending directly on built_value / built_collection.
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
      bool unwrapped = false;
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
  ///
  /// Use this during app startup or passive UI sync so a fresh install or new
  /// device never overwrites an existing user's saved account language.
  void setLocalLocale(String languageCode) {
    final normalized = _parseLanguageCode(languageCode) ?? 'ar';
    _localeCode = normalized;
  }

  /// Persists an EXPLICIT user-initiated language switch to `User.language`
  /// (`PATCH /users/me`) whenever an authenticated session is active, and
  /// updates the local locale for foreground notification rendering.
  ///
  /// If the network request fails while authenticated (e.g., offline), the
  /// chosen language is queued and retried automatically once connectivity
  /// returns.
  Future<void> saveUserLocale(String languageCode, {bool force = false}) async {
    final normalized = _parseLanguageCode(languageCode) ?? 'ar';
    _localeMutationEpoch++;
    _localeCode = normalized;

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
  ///
  /// Returns `'ar'` or `'en'` if a saved language was resolved and should be
  /// applied to the app UI, or `null` if unavailable / superseded by a newer
  /// user-initiated language switch or logout.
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

    // If the user explicitly changed language while offline in this session,
    // flush their choice to the server instead of reverting it to a stale read.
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

      // Discard stale fetch if user switched language or logged out mid-flight.
      if (_localeMutationEpoch != epoch) return null;
      if (sessionCheck != null) {
        try {
          if (!await sessionCheck()) return null;
        } catch (_) {
          return null;
        }
      }

      _localeCode = backendLang;
      _syncedBackendLocale = backendLang;
      debugPrint('FCM: Hydrated account language ($backendLang) from backend');
      return backendLang;
    } catch (e) {
      debugPrint('FCM: Failed to fetch account language: $e');
      return null;
    }
  }

  /// Clears per-account locale sync state when a user logs out so no pending
  /// writes or in-flight fetches leak across accounts.
  void clearAccountLocaleState() {
    _localeMutationEpoch++;
    _syncedBackendLocale = null;
    _syncingBackendLocale = null;
    _pendingPersistLocale = null;
  }

  /// Attaches notification tap listeners (background onMessageOpenedApp and local
  /// notification launch payloads) early without prompting for OS permissions.
  Future<void> ensureTapListenersInitialized() async {
    if (_tapListenersInitialized) return;
    _tapListenersInitialized = true;

    try {
      const androidInit = AndroidInitializationSettings('@mipmap/launcher_icon');
      const iosInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const initSettings = InitializationSettings(
        android: androidInit,
        iOS: iosInit,
      );
      await _localNotifications
          .initialize(
            settings: initSettings,
            onDidReceiveNotificationResponse: _handleLocalNotificationResponse,
          )
          .timeout(const Duration(seconds: 3));

      final launchDetails = await _localNotifications
          .getNotificationAppLaunchDetails()
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      if (launchDetails?.didNotificationLaunchApp == true) {
        _pendingInitialLocalMessage ??=
            _decodeLocalPayload(launchDetails?.notificationResponse?.payload);
      }
    } catch (e) {
      debugPrint('FCM: Local notification tap setup warning: $e');
    }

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

  void _emitOpenedApp(RemoteMessage message) {
    if (_openedAppController.isClosed) return;
    if (_openedAppController.hasListener) {
      _openedAppController.add(message);
    } else {
      _bufferedOpenedMessages.add(message);
    }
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
    try {
      // Request permission (iOS specifically, Android 13+)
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
        // Allow iOS to present APNs banners with sound natively in the foreground
        // so taps reliably route through FirebaseMessaging.onMessageOpenedApp.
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
        await _createAndroidNotificationChannel(_localNotifications);
      } catch (e) {
        debugPrint('FCM: Android notification channel warning: $e');
      }

      // Attach listeners before fetching token so delayed APNs registration
      // on iOS never prevents token refresh, registration, or topic subscription.
      _tokenRefreshSub ??= _messaging.onTokenRefresh.listen((newToken) async {
        if (!_initialized) return;
        debugPrint('FCM Token refreshed: $newToken');
        _topicsSubscribed = false;
        await _registerToken(newToken);
        final role = _pendingTopicRole;
        if (role != null) {
          await subscribeToRoleTopics(role);
        }
      });

      final msgStream = _onMessageOverride ?? FirebaseMessaging.onMessage;
      _foregroundMessageSub ??= msgStream.listen((RemoteMessage message) {
        debugPrint(
            'Received foreground message: ${message.notification?.title}');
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

  /// Retries FCM token registration and pending role topic subscription if a
  /// previous attempt failed or iOS APNs registration completed later.
  Future<void> ensureTokenRegistered({String? role}) async {
    if (role != null && role.trim().isNotEmpty) {
      _pendingTopicRole = role;
    }
    final token = await getToken(waitForApns: false);
    if (token != null && _registeredToken != token) {
      await _registerToken(token);
    }
    final pendingRole = _pendingTopicRole;
    if (pendingRole != null && !_topicsSubscribed) {
      await subscribeToRoleTopics(pendingRole);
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
      if (launchDetails?.didNotificationLaunchApp == true) {
        return _decodeLocalPayload(launchDetails?.notificationResponse?.payload);
      }
    } catch (_) {}
    return null;
  }

  void _handleLocalNotificationResponse(NotificationResponse response) {
    final message = _decodeLocalPayload(response.payload);
    if (message != null) {
      _emitOpenedApp(message);
    }
  }

  RemoteMessage? _decodeLocalPayload(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) {
        return RemoteMessage(data: decoded);
      }
      if (decoded is Map) {
        return RemoteMessage(
          data: decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (e) {
      debugPrint('Failed to decode local notification payload: $e');
    }
    return null;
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
    clearAccountLocaleState();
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

  void showLocalNotification({
    required String title,
    required String body,
    int? id,
    Map<String, dynamic>? data,
  }) {
    const androidDetails = AndroidNotificationDetails(
      defaultAndroidChannelId,
      defaultAndroidChannelName,
      channelDescription: defaultAndroidChannelDescription,
      importance: Importance.max,
      priority: Priority.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.notification,
    );
    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      presentBanner: true,
      presentList: true,
    );
    const details = NotificationDetails(android: androidDetails, iOS: iosDetails);

    _localNotifications.show(
      id: id ?? DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title: title,
      body: body,
      notificationDetails: details,
      payload: data != null && data.isNotEmpty ? jsonEncode(data) : null,
    );
  }

  String _firstNonEmpty(List<Object?> candidates) {
    for (final candidate in candidates) {
      if (candidate == null) continue;
      final value = candidate.toString();
      if (value.trim().isNotEmpty) return value;
    }
    return '';
  }

  void _handleRemoteMessage(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    // On iOS, foreground alert/badge/sound presentation is handled by APNs via
    // setForegroundNotificationPresentationOptions to prevent duplicate banners.
    if (!kIsWeb && Platform.isIOS) return;

    final isArabic = _localeCode == 'ar';
    final data = message.data;
    final resolvedTitle = isArabic
        ? _firstNonEmpty([
            data['titleAr'],
            notification.title,
            data['title'],
          ])
        : _firstNonEmpty([
            data['title'],
            notification.title,
            data['titleAr'],
          ]);
    final resolvedBody = isArabic
        ? _firstNonEmpty([
            data['bodyAr'],
            notification.body,
            data['body'],
          ])
        : _firstNonEmpty([
            data['body'],
            notification.body,
            data['bodyAr'],
          ]);

    showLocalNotification(
      title: resolvedTitle,
      body: resolvedBody,
      id: message.messageId?.hashCode ?? notification.hashCode,
      data: message.data,
    );
  }

  /// Subscribes the device to the global 'topic_all' and a role-specific topic.
  /// Allowed roles: 'CUSTOMER', 'DRIVER', 'VENDOR', 'ADMIN'.
  Future<void> subscribeToRoleTopics(String role) async {
    _pendingTopicRole = role;
    try {
      if (!kIsWeb && Platform.isIOS) {
        String? apnsToken = await _messaging
            .getAPNSToken()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (apnsToken == null) {
          for (var i = 0; i < 2 && apnsToken == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            apnsToken = await _messaging
                .getAPNSToken()
                .timeout(const Duration(seconds: 2), onTimeout: () => null);
          }
        }
        if (apnsToken == null) {
          _topicsSubscribed = false;
          debugPrint(
            'FCM: APNs token not yet available on iOS; deferring topic subscription ($role) to token refresh.',
          );
          return;
        }
      }

      String? specificTopic;
      switch (role.toUpperCase()) {
        case 'CUSTOMER':
          specificTopic = 'topic_customers';
          break;
        case 'DRIVER':
          specificTopic = 'topic_drivers';
          break;
        case 'VENDOR':
        case 'VENDOR_MEMBER':
        case 'VENDOR_OWNER':
          specificTopic = 'topic_vendors';
          break;
        case 'ADMIN':
        case 'SUPER_ADMIN':
        case 'DRIVER_MANAGER':
          specificTopic = 'topic_admin'; // Optional: if backend ever targets admins
          break;
      }

      final subscriptions = <Future<void>>[
        _messaging.subscribeToTopic('topic_all'),
        if (specificTopic != null) _messaging.subscribeToTopic(specificTopic),
      ];

      await Future.wait(subscriptions).timeout(const Duration(seconds: 5));
      _topicsSubscribed = true;
      debugPrint(
        specificTopic != null
            ? 'FCM: Subscribed to topic_all and $specificTopic'
            : 'FCM: Subscribed to topic_all',
      );
    } catch (e) {
      _topicsSubscribed = false;
      debugPrint('FCM: Failed to subscribe to topics: $e');
    }
  }

  Future<String?> getToken({bool waitForApns = true}) async {
    try {
      if (!kIsWeb && Platform.isIOS) {
        String? apnsToken = await _messaging
            .getAPNSToken()
            .timeout(const Duration(seconds: 2), onTimeout: () => null);
        if (waitForApns && apnsToken == null) {
          // Wait briefly for iOS APNs registration during cold startup.
          for (var i = 0; i < 3 && apnsToken == null; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 500));
            apnsToken = await _messaging
                .getAPNSToken()
                .timeout(const Duration(seconds: 2), onTimeout: () => null);
          }
        }
        if (apnsToken == null) {
          debugPrint('FCM: APNs token not yet available on iOS; deferring to onTokenRefresh.');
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

  Future<void> unsubscribeFromRoleTopics(String? role) async {
    clearAccountLocaleState();
    _initialized = false;
    _pendingTopicRole = null;
    _topicsSubscribed = false;
    _registeredToken = null;
    try {
      final unsubscribes = <Future<void>>[
        _messaging.unsubscribeFromTopic('topic_all'),
      ];

      String? specificTopic;
      if (role != null) {
        switch (role.toUpperCase()) {
          case 'CUSTOMER':
            specificTopic = 'topic_customers';
            break;
          case 'DRIVER':
            specificTopic = 'topic_drivers';
            break;
          case 'VENDOR':
          case 'VENDOR_MEMBER':
          case 'VENDOR_OWNER':
            specificTopic = 'topic_vendors';
            break;
          case 'ADMIN':
          case 'SUPER_ADMIN':
          case 'DRIVER_MANAGER':
            specificTopic = 'topic_admin';
            break;
        }
      }

      if (specificTopic != null) {
        unsubscribes.add(_messaging.unsubscribeFromTopic(specificTopic));
      }

      await Future.wait(unsubscribes).timeout(const Duration(seconds: 2));
      debugPrint(
        specificTopic != null
            ? 'FCM: Unsubscribed from topic_all and $specificTopic'
            : 'FCM: Unsubscribed from topic_all',
      );
    } catch (e) {
      debugPrint('FCM: Failed to unsubscribe from topics: $e');
    }
  }

  void dispose() {
    unawaited(_tokenRefreshSub?.cancel());
    unawaited(_foregroundMessageSub?.cancel());
    unawaited(_openedAppSub?.cancel());
    unawaited(_connectivitySub?.cancel());
    unawaited(_openedAppController.close());
  }
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // If you're going to use other Firebase services in the background, such as Firestore,
  // make sure you call `initializeApp` before using other Firebase services.
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('Background Firebase initialization warning: $e');
  }
  debugPrint('Handling a background message: ${message.messageId}');
}

void registerPushNotificationBackgroundHandler() {
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
}

Future<void> _createAndroidNotificationChannel(
  FlutterLocalNotificationsPlugin plugin,
) async {
  if (kIsWeb || !Platform.isAndroid) return;
  final androidPlugin = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  if (androidPlugin == null) return;

  await androidPlugin
      .createNotificationChannel(PushNotificationService.defaultAndroidChannel)
      .timeout(const Duration(seconds: 2));

  try {
    await androidPlugin
        .deleteNotificationChannel(
          channelId: PushNotificationService._legacyAndroidChannelId,
        )
        .timeout(const Duration(seconds: 2));
  } catch (_) {}
}

/// Ensures the default high-importance Android notification channel (with
/// device default sound & vibration enabled) is created before any background
/// FCM notification arrives.
Future<void> ensurePushNotificationChannel() async {
  try {
    await _createAndroidNotificationChannel(FlutterLocalNotificationsPlugin());
  } catch (e) {
    debugPrint('FCM: Notification channel setup warning: $e');
  }
}


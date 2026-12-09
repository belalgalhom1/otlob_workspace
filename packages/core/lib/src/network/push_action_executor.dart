import 'dart:convert';
import 'dart:io';
import 'package:api/api.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../localization/api_error_mapper.dart';
import '../localization/bilingual_helper.dart';
import '../providers/core_providers.dart';
import 'dio_client.dart';
import 'notification_payload.dart';

class PushActionIds {
  const PushActionIds._();

  static const String chatReply = 'chat_reply';
  static const String chatMarkRead = 'chat_mark_read';
  static const String dispatchAccept = 'dispatch_accept';
  static const String dispatchDecline = 'dispatch_decline';
  static const String assistAccept = 'assist_accept';
  static const String assistDecline = 'assist_decline';
  static const String orderView = 'order_view';

  static bool isNavigationAction(String? actionId) => actionId == orderView;

  static bool isKnown(String? actionId) {
    switch (actionId) {
      case chatReply:
      case chatMarkRead:
      case dispatchAccept:
      case dispatchDecline:
      case assistAccept:
      case assistDecline:
        return true;
      default:
        return false;
    }
  }
}

enum PushActionKind {
  chatReply,
  chatMarkRead,
  dispatchAccept,
  dispatchDecline,
  assistAccept,
  assistDecline,
}

class PushActionOutcome {
  final PushActionKind kind;
  final bool success;
  final ParsedNotificationPayload payload;
  final String? replyText;
  final String? successTitle;
  final String? successTitleAr;
  final String? errorKey;

  const PushActionOutcome({
    required this.kind,
    required this.success,
    required this.payload,
    this.replyText,
    this.successTitle,
    this.successTitleAr,
    this.errorKey,
  });
}

/// Executes inline OS notification button actions (chat reply, mark read,
/// dispatch accept/decline, assist offer accept/decline) in both foreground and
/// detached background isolates.
class PushActionExecutor {
  static const String persistedApiBaseUrlKey = 'push_api_base_url';
  static const String persistedLocaleKey = 'app_locale';

  final Api? _apiOverride;
  final FlutterLocalNotificationsPlugin? _localNotificationsOverride;
  final Future<bool> Function()? _hasSessionOverride;
  final Future<String> Function()? _baseUrlResolverOverride;

  const PushActionExecutor({
    Api? api,
    FlutterLocalNotificationsPlugin? localNotifications,
    Future<bool> Function()? hasSession,
    Future<String> Function()? baseUrlResolver,
  })  : _apiOverride = api,
        _localNotificationsOverride = localNotifications,
        _hasSessionOverride = hasSession,
        _baseUrlResolverOverride = baseUrlResolver;

  static Future<void> persistApiBaseUrl(String baseUrl) async {
    final clean = baseUrl.trim();
    if (clean.isEmpty) return;
    try {
      await appSecureStorage.write(key: persistedApiBaseUrlKey, value: clean);
    } catch (e) {
      debugPrint('FCM: Could not persist API base URL: $e');
    }
  }

  static Future<void> persistLocaleCode(String localeCode) async {
    final clean = localeCode.trim().toLowerCase();
    if (clean != 'ar' && clean != 'en') return;
    try {
      await appSecureStorage.write(key: persistedLocaleKey, value: clean);
    } catch (e) {
      debugPrint('FCM: Could not persist locale code: $e');
    }
  }

  static Future<String> resolveLocaleCode({String? fallbackLang}) async {
    try {
      final stored = await appSecureStorage.read(key: persistedLocaleKey);
      if (stored == 'ar' || stored == 'en') return stored!;
    } catch (_) {}
    final normFallback = fallbackLang?.trim().toLowerCase();
    if (normFallback == 'en' || normFallback == 'ar') return normFallback!;
    return 'ar';
  }

  Future<PushActionOutcome?> execute({
    required String actionId,
    required Map<String, dynamic> rawPayload,
    String? inputText,
    int? notificationId,
  }) async {
    if (!PushActionIds.isKnown(actionId)) return null;
    final parsed = ParsedNotificationPayload.fromMap(rawPayload);

    final hasSession = await _checkSession();
    if (!hasSession) {
      return PushActionOutcome(
        kind: _kindForAction(actionId),
        success: false,
        payload: parsed,
        errorKey: 'auth_error_unauthorized',
      );
    }

    final api = await _resolveApiClient();
    final localNotifications =
        _localNotificationsOverride ?? FlutterLocalNotificationsPlugin();

    try {
      switch (actionId) {
        case PushActionIds.chatReply:
          final conversationId = parsed.conversationId;
          final text = inputText?.trim() ?? '';
          if (conversationId == null || conversationId.isEmpty || text.isEmpty) {
            return null;
          }
          await api
              .getChatMessagesApi()
              .messagesControllerSend(
                conversationId: conversationId,
                sendMessageDto: SendMessageDto(
                  (b) => b
                    ..type = SendMessageDtoTypeEnum.TEXT
                    ..text = text,
                ),
              )
              .timeout(const Duration(seconds: 12));
          await _markChatAndNotificationRead(api, parsed);
          await _cancelNotification(
            localNotifications,
            id: notificationId ?? parsed.localNotificationId(),
            tag: parsed.notificationTag(),
          );
          return PushActionOutcome(
            kind: PushActionKind.chatReply,
            success: true,
            payload: parsed,
            replyText: text,
            successTitle: 'Reply sent',
            successTitleAr: 'تم إرسال الرد',
          );

        case PushActionIds.chatMarkRead:
          await _markChatAndNotificationRead(api, parsed);
          await _cancelNotification(
            localNotifications,
            id: notificationId ?? parsed.localNotificationId(),
            tag: parsed.notificationTag(),
          );
          return PushActionOutcome(
            kind: PushActionKind.chatMarkRead,
            success: true,
            payload: parsed,
            successTitle: 'Marked as read',
            successTitleAr: 'تم التحديد كمقروء',
          );

        case PushActionIds.dispatchAccept:
        case PushActionIds.dispatchDecline:
          final dispatchId = parsed.dispatchId;
          if (dispatchId == null || dispatchId.isEmpty) return null;
          final accept = actionId == PushActionIds.dispatchAccept;
          await api
              .getOrdersApi()
              .ordersControllerRespondToDispatch(
                dispatchId: dispatchId,
                respondToDispatchDto: RespondToDispatchDto(
                  (b) => b
                    ..response = accept
                        ? RespondToDispatchDtoResponseEnum.ACCEPTED
                        : RespondToDispatchDtoResponseEnum.REJECTED,
                ),
              )
              .timeout(const Duration(seconds: 12));
          await _cancelNotification(
            localNotifications,
            id: notificationId ?? parsed.localNotificationId(),
            tag: parsed.notificationTag(),
          );
          return PushActionOutcome(
            kind: accept
                ? PushActionKind.dispatchAccept
                : PushActionKind.dispatchDecline,
            success: true,
            payload: parsed,
            successTitle: accept ? 'Delivery accepted!' : 'Delivery declined',
            successTitleAr:
                accept ? 'تم قبول التوصيلة!' : 'تم رفض عرض التوصيل',
          );

        case PushActionIds.assistAccept:
        case PushActionIds.assistDecline:
          final requestId = parsed.requestId;
          if (requestId == null || requestId.isEmpty) return null;
          final accept = actionId == PushActionIds.assistAccept;
          await api
              .getDriversApi()
              .driversControllerRespondToAssistOffer(
                requestId: requestId,
                respondAssistOfferDto:
                    RespondAssistOfferDto((b) => b..accept = accept),
              )
              .timeout(const Duration(seconds: 12));
          await _cancelNotification(
            localNotifications,
            id: notificationId ?? parsed.localNotificationId(),
            tag: parsed.notificationTag(),
          );
          return PushActionOutcome(
            kind: accept
                ? PushActionKind.assistAccept
                : PushActionKind.assistDecline,
            success: true,
            payload: parsed,
            successTitle:
                accept ? 'Assist offer accepted!' : 'Assist offer declined',
            successTitleAr:
                accept ? 'تم قبول طلب المساعدة!' : 'تم رفض طلب المساعدة',
          );

        default:
          return null;
      }
    } catch (e) {
      debugPrint('FCM action [$actionId] failed: $e');
      await _cancelNotification(
        localNotifications,
        id: notificationId ?? parsed.localNotificationId(),
        tag: parsed.notificationTag(),
      );
      return PushActionOutcome(
        kind: _kindForAction(actionId),
        success: false,
        payload: parsed,
        errorKey: ApiErrorMapper.fromError(e),
      );
    }
  }

  Future<void> _markChatAndNotificationRead(
    Api api,
    ParsedNotificationPayload parsed,
  ) async {
    final futures = <Future<void>>[];
    if (parsed.conversationId != null && parsed.conversationId!.isNotEmpty) {
      futures.add(
        api
            .getChatMessagesApi()
            .messagesControllerMarkRead(
              conversationId: parsed.conversationId!,
              markReadDto: MarkReadDto(),
            )
            .timeout(const Duration(seconds: 8))
            .then((_) {}),
      );
    }
    if (parsed.notificationId != null && parsed.notificationId!.isNotEmpty) {
      futures.add(
        api
            .getNotificationsApi()
            .notificationsControllerMarkOneRead(id: parsed.notificationId!)
            .timeout(const Duration(seconds: 8))
            .then((_) {})
            .catchError((_) {}),
      );
    }
    await Future.wait(futures);
  }

  Future<void> _cancelNotification(
    FlutterLocalNotificationsPlugin plugin, {
    required int id,
    String? tag,
  }) async {
    try {
      await plugin.cancel(id: id, tag: tag).timeout(const Duration(seconds: 2));
    } catch (_) {}
  }

  Future<bool> _checkSession() async {
    final override = _hasSessionOverride;
    if (override != null) return override();
    try {
      final token = await appSecureStorage.read(key: 'access_token');
      final refresh = await appSecureStorage.read(key: 'refresh_token');
      return (token != null && token.isNotEmpty) ||
          (refresh != null && refresh.isNotEmpty);
    } catch (_) {
      return false;
    }
  }

  Future<Api> _resolveApiClient() async {
    if (_apiOverride != null) return _apiOverride;
    final resolver = _baseUrlResolverOverride ?? _defaultResolveBaseUrl;
    final baseUrl = await resolver();
    final dioClient = DioClient(baseUrl, appSecureStorage);
    return Api(dio: dioClient.dio, serializers: standardSerializers);
  }

  static Future<String> resolveBaseUrl() => _defaultResolveBaseUrl();

  static Future<String> _defaultResolveBaseUrl() async {
    try {
      final saved = await appSecureStorage.read(key: persistedApiBaseUrlKey);
      if (saved != null && saved.trim().isNotEmpty) return saved.trim();
    } catch (_) {}

    try {
      if (!dotenv.isInitialized) {
        await dotenv.load(fileName: '.env');
      }
      final envUrl = dotenv.env['API_URL']?.trim();
      if (envUrl != null && envUrl.isNotEmpty) return envUrl;
    } catch (_) {}

    return (!kIsWeb && Platform.isAndroid)
        ? 'http://10.0.2.2:3000'
        : 'https://api.otlob-egy.online';
  }

  static PushActionKind _kindForAction(String actionId) {
    switch (actionId) {
      case PushActionIds.chatReply:
        return PushActionKind.chatReply;
      case PushActionIds.chatMarkRead:
        return PushActionKind.chatMarkRead;
      case PushActionIds.dispatchAccept:
        return PushActionKind.dispatchAccept;
      case PushActionIds.dispatchDecline:
        return PushActionKind.dispatchDecline;
      case PushActionIds.assistAccept:
        return PushActionKind.assistAccept;
      case PushActionIds.assistDecline:
        return PushActionKind.assistDecline;
      default:
        return PushActionKind.chatMarkRead;
    }
  }

  static Map<String, dynamic>? decodePayloadJson(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) {
        return decoded.map((k, v) => MapEntry(k.toString(), v));
      }
    } catch (_) {}
    return null;
  }

  /// Localized short failure label safe for headless background notifications
  /// (where [BuildContext] / EasyLocalization asset loaders are not mounted).
  static String backgroundErrorTitle(String localeCode) =>
      BilingualHelper.getLocalizedTextStatic(
        isArabic: localeCode == 'ar',
        enText: 'Action could not be completed',
        arText: 'تعذر تنفيذ الإجراء',
      );

  static String backgroundErrorBody(
    String localeCode,
    PushActionKind kind,
    String? errorKey,
  ) {
    final isAr = localeCode == 'ar';
    switch (errorKey) {
      case 'chat_conversation_closed':
      case 'chat_error_conversation_closed':
        return isAr
            ? 'تم إغلاق هذه المحادثة بالفعل.'
            : 'This conversation is already closed.';
      case 'order_error_dispatch_not_found':
      case 'order_error_dispatch_not_pending':
      case 'order_error_dispatch_expired':
      case 'dispatch_error_expired':
      case 'order_error_already_assigned_or_cancelled':
        return isAr
            ? 'لم يعد عرض التوصيل متاحاً أو انتهت مهلتُه.'
            : 'This delivery request has expired or was taken.';
      case 'driver_error_cannot_accept_on_break':
        return isAr
            ? 'لا يمكنك قبول طلب أثناء الاستراحة.'
            : 'You cannot accept orders while on break.';
      case 'driver_error_assist_request_not_found':
      case 'driver_error_assist_request_not_pending':
        return isAr
            ? 'انتهت صلاحية عرض المساعدة أو تم قبوله بالفعل.'
            : 'This assist offer is no longer available.';
      case 'auth_error_unauthorized':
        return isAr
            ? 'يرجى تسجيل الدخول لإتمام هذا الإجراء.'
            : 'Please sign in to complete this action.';
      default:
        if (kind == PushActionKind.chatReply) {
          return isAr
              ? 'تعذر إرسال الرد الآن. افتح التطبيق للمحاولة مرة أخرى.'
              : 'Could not send your reply. Open the app to retry.';
        }
        return isAr
            ? 'حدث خطأ أثناء تنفيذ الإجراء. افتح التطبيق للمتابعة.'
            : 'Could not complete the action. Open the app to continue.';
    }
  }
}

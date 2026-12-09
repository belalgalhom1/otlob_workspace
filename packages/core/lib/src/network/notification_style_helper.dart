import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'notification_payload.dart';

typedef NotificationImageFetcher = Future<Uint8List?> Function(String url);
typedef ActiveMessagingStyleLookup = Future<MessagingStyleInformation?> Function(
  int notificationId,
  String? tag,
);

/// Builds rich OS notification styling (`MessagingStyleInformation`,
/// `BigPictureStyleInformation`, `BigTextStyleInformation`, group keys, order
/// `subText`, and bounded avatar/media thumbnail loading) shared across both
/// foreground and background push isolates.
class NotificationStyleHelper {
  const NotificationStyleHelper._();

  static const String chatGroupKey = 'otlob_group_chat';
  static const String dispatchGroupKey = 'otlob_group_dispatch';
  static const String updatesGroupKey = 'otlob_group_updates';

  static const int _maxMessagingHistory = 8;
  static const int _maxImageBytes = 1024 * 1024; // 1 MB safety cap
  static const int _maxCachedImages = 12;
  static const Duration _cacheTtl = Duration(minutes: 5);
  static const Duration _fetchTimeout = Duration(milliseconds: 1800);
  static const Duration _activeLookupTimeout = Duration(milliseconds: 180);

  static final LinkedHashMap<String, ({Uint8List bytes, DateTime fetchedAt})>
      _imageCache = LinkedHashMap();

  @visibleForTesting
  static void clearImageCache() => _imageCache.clear();

  static String androidGroupKeyFor(ParsedNotificationPayload parsed) {
    if (parsed.isChat) return chatGroupKey;
    if (parsed.isDispatch || parsed.isAssistOffer) return dispatchGroupKey;
    return updatesGroupKey;
  }

  static ({int progress, int maxProgress})? androidProgressFor(
    ParsedNotificationPayload parsed,
  ) =>
      parsed.orderProgress;

  static String? subTextFor(ParsedNotificationPayload parsed) {
    final orderNumber = parsed.orderNumber?.trim();
    if (orderNumber != null && orderNumber.isNotEmpty) {
      return '#$orderNumber';
    }
    final ticketNumber = parsed.ticketNumber?.trim();
    if (ticketNumber != null && ticketNumber.isNotEmpty) {
      return '#$ticketNumber';
    }
    return null;
  }

  static String? resolveImageUrl(String? rawUrl, {String? apiBaseUrl}) {
    final clean = rawUrl?.trim();
    if (clean == null || clean.isEmpty) return null;
    if (clean.startsWith('https://') || clean.startsWith('http://')) {
      return clean;
    }
    if (clean.startsWith('/') &&
        apiBaseUrl != null &&
        apiBaseUrl.trim().isNotEmpty) {
      try {
        return Uri.parse(apiBaseUrl.trim()).resolve(clean).toString();
      } catch (_) {}
    }
    return null;
  }

  static StyleInformation? buildStyleInformation({
    required ParsedNotificationPayload parsed,
    required String localeCode,
    String? title,
    String? body,
    Uint8List? avatarBytes,
    Uint8List? mediaBytes,
    MessagingStyleInformation? existingMessagingStyle,
  }) {
    final isAr = localeCode == 'ar';
    final cleanBody = body?.trim() ?? '';
    final cleanTitle = title?.trim() ?? '';

    if (parsed.isChat && parsed.isImageMessage && mediaBytes != null) {
      final senderName =
          parsed.localizedSenderName(isArabic: isAr) ?? cleanTitle;
      return BigPictureStyleInformation(
        ByteArrayAndroidBitmap(mediaBytes),
        largeIcon:
            avatarBytes != null ? ByteArrayAndroidBitmap(avatarBytes) : null,
        contentTitle: senderName.isNotEmpty ? senderName : null,
        summaryText: cleanBody.isNotEmpty ? cleanBody : null,
        showBigPictureWhenCollapsed: true,
      );
    }

    if (parsed.isChat) {
      final messageText = cleanBody.isNotEmpty
          ? cleanBody
          : (cleanTitle.isNotEmpty
              ? cleanTitle
              : (isAr ? 'رسالة جديدة' : 'New message'));
      return buildMessagingStyle(
        parsed: parsed,
        title: cleanTitle,
        body: messageText,
        isAr: isAr,
        avatarBytes: avatarBytes,
        existingStyle: existingMessagingStyle,
      );
    }

    if (cleanBody.isNotEmpty) {
      final isAr = localeCode == 'ar';
      final vendorSummary = isAr
          ? (parsed.vendorNameAr?.trim().isNotEmpty == true
              ? parsed.vendorNameAr!.trim()
              : parsed.vendorName?.trim())
          : (parsed.vendorName?.trim().isNotEmpty == true
              ? parsed.vendorName!.trim()
              : parsed.vendorNameAr?.trim());
      final sub = subTextFor(parsed);
      return BigTextStyleInformation(
        cleanBody,
        contentTitle: cleanTitle.isNotEmpty ? cleanTitle : null,
        summaryText:
            (vendorSummary != null && vendorSummary.isNotEmpty)
                ? vendorSummary
                : sub,
      );
    }

    return null;
  }

  static MessagingStyleInformation buildMessagingStyle({
    required ParsedNotificationPayload parsed,
    required String title,
    required String body,
    required bool isAr,
    Uint8List? avatarBytes,
    MessagingStyleInformation? existingStyle,
  }) {
    final senderName =
        parsed.localizedSenderName(isArabic: isAr) ??
            (title.isNotEmpty ? title : (isAr ? 'مستخدم' : 'User'));
    final senderKey = parsed.senderId ?? parsed.conversationId ?? senderName;
    final senderIcon =
        avatarBytes != null ? ByteArrayAndroidIcon(avatarBytes) : null;

    final senderPerson = Person(
      key: senderKey,
      name: senderName,
      icon: senderIcon,
      important: true,
    );
    final recipientSelf = Person(
      key: 'me',
      name: isAr ? 'أنت' : 'You',
    );

    final timestamp = parsed.resolvedTimestamp;
    final merged = List<Message>.from(existingStyle?.messages ?? const []);

    final isDuplicateOfLast = merged.isNotEmpty &&
        merged.last.text == body &&
        (merged.last.person?.key ?? merged.last.person?.name) == senderKey &&
        merged.last.timestamp.difference(timestamp).inSeconds.abs() <= 3;

    if (!isDuplicateOfLast) {
      merged.add(Message(body, timestamp, senderPerson));
    }

    while (merged.length > _maxMessagingHistory) {
      merged.removeAt(0);
    }

    final distinctSenderKeys = merged
        .where((m) => m.person != null)
        .map((m) => m.person!.key ?? m.person!.name)
        .whereType<String>()
        .toSet();
    final isGroup = distinctSenderKeys.length > 1 ||
        (parsed.chatType?.toUpperCase() == 'SUPPORT_TICKET' &&
            parsed.orderNumber != null);

    final orderNumber = parsed.orderNumber?.trim();
    final conversationTitle = isGroup
        ? (orderNumber != null && orderNumber.isNotEmpty
            ? '${isAr ? 'طلب' : 'Order'} #$orderNumber'
            : senderName)
        : null;

    return MessagingStyleInformation(
      recipientSelf,
      conversationTitle: conversationTitle,
      groupConversation: isGroup,
      messages: merged,
    );
  }

  static Future<
      ({
        Uint8List? avatarBytes,
        Uint8List? mediaBytes,
        MessagingStyleInformation? existingMessagingStyle,
      })> loadRichAssets({
    required FlutterLocalNotificationsPlugin plugin,
    required ParsedNotificationPayload parsed,
    required int notificationId,
    String? apiBaseUrl,
    NotificationImageFetcher? imageFetcher,
    ActiveMessagingStyleLookup? activeMessagingStyleLookup,
  }) async {
    final tag = parsed.notificationTag();
    final existingFuture = parsed.isChat
        ? _lookupActiveMessagingStyle(
            plugin: plugin,
            notificationId: notificationId,
            tag: tag,
            override: activeMessagingStyleLookup,
          )
        : Future<MessagingStyleInformation?>.value(null);

    final avatarUrl = resolveImageUrl(
      parsed.senderAvatar,
      apiBaseUrl: apiBaseUrl,
    );
    final mediaUrl = parsed.isImageMessage
        ? resolveImageUrl(parsed.mediaUrl, apiBaseUrl: apiBaseUrl)
        : null;

    final fetcher = imageFetcher ?? defaultImageFetcher;
    final avatarFuture =
        avatarUrl != null ? _safeFetchImage(fetcher, avatarUrl) : Future<Uint8List?>.value(null);
    final mediaFuture =
        mediaUrl != null ? _safeFetchImage(fetcher, mediaUrl) : Future<Uint8List?>.value(null);

    final results = await Future.wait<Object?>([
      existingFuture,
      avatarFuture,
      mediaFuture,
    ]);

    return (
      existingMessagingStyle: results[0] as MessagingStyleInformation?,
      avatarBytes: results[1] as Uint8List?,
      mediaBytes: results[2] as Uint8List?,
    );
  }

  static Future<MessagingStyleInformation?> _lookupActiveMessagingStyle({
    required FlutterLocalNotificationsPlugin plugin,
    required int notificationId,
    required String? tag,
    ActiveMessagingStyleLookup? override,
  }) async {
    if (override != null) {
      try {
        return await override(notificationId, tag).timeout(_activeLookupTimeout);
      } catch (_) {
        return null;
      }
    }
    if (kIsWeb || !Platform.isAndroid) return null;
    try {
      final androidPlugin = plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidPlugin == null) return null;
      return await androidPlugin
          .getActiveNotificationMessagingStyle(id: notificationId, tag: tag)
          .timeout(_activeLookupTimeout);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> _safeFetchImage(
    NotificationImageFetcher fetcher,
    String url,
  ) async {
    try {
      return await fetcher(url).timeout(_fetchTimeout);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List?> defaultImageFetcher(String url) async {
    if (kIsWeb) return null;
    final now = DateTime.now();
    final cached = _imageCache[url];
    if (cached != null) {
      if (now.difference(cached.fetchedAt) <= _cacheTtl) {
        return cached.bytes;
      }
      _imageCache.remove(url);
    }

    final uri = Uri.tryParse(url);
    if (uri == null || (uri.scheme != 'https' && uri.scheme != 'http')) {
      return null;
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 900);
    try {
      final request = await client.getUrl(uri).timeout(_fetchTimeout);
      final response = await request.close().timeout(_fetchTimeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }

      final contentType = response.headers.contentType?.mimeType.toLowerCase();
      if (contentType != null &&
          !contentType.startsWith('image/') &&
          contentType != 'application/octet-stream') {
        await response.drain<void>();
        return null;
      }

      if (response.contentLength > _maxImageBytes) {
        await response.drain<void>();
        return null;
      }

      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(_fetchTimeout)) {
        if (builder.length + chunk.length > _maxImageBytes) {
          return null;
        }
        builder.add(chunk);
      }

      final bytes = builder.takeBytes();
      if (bytes.isEmpty) return null;

      if (_imageCache.length >= _maxCachedImages) {
        _imageCache.remove(_imageCache.keys.first);
      }
      _imageCache[url] = (bytes: bytes, fetchedAt: now);
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

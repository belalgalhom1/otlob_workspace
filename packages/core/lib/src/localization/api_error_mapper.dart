import 'dart:async' show TimeoutException;
import 'package:dio/dio.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';

/// Parsed view of a backend error payload.
class _BackendError {
  const _BackendError({this.message, this.errors});

  /// Raw `message` the backend sent (usually a dot-separated translation key).
  final String? message;

  /// Validation details (`field -> [messages]`) when the failure is a 400 from
  /// the `ValidationPipe`.
  final Map<String, List<String>>? errors;
}

/// Enterprise API error mapper and translator.
///
/// Follows single-source-of-truth architecture by resolving localized messages
/// directly from the core translation catalogs (`packages/core/assets/translations/`).
/// Normalizes dot-separated backend error keys (`auth.error.banned`) to
/// snake_case (`auth_error_banned`) and delegates translation to [EasyLocalization].
///
/// Technical exceptions (`DioException`, `SocketException`, `StateError`, etc.)
/// are never leaked verbatim to users; they are normalized to canonical keys
/// and translated into English or Modern Standard Arabic (الفصحى).
class ApiErrorMapper {
  const ApiErrorMapper._();

  static final RegExp _keyPattern =
      RegExp(r'^[a-zA-Z0-9_]+([.\-][a-zA-Z0-9_]+)*$');

  static final RegExp _technicalExceptionPattern = RegExp(
    r'^(DioException|SocketException|HandshakeException|HttpException|'
    r'FormatException|StateError|TypeError|RangeError|ArgumentError|'
    r'NoSuchMethodError|UnsupportedError|UnimplementedError|ClientException|'
    r'PlatformException|TimeoutException|FileSystemException|AssertionError|'
    r'Bad state:|Instance of |Null check operator|type .* is not a subtype of)',
    caseSensitive: false,
  );

  /// Extracts and normalizes the error message key from a [DioException],
  /// [Exception], or dynamic error.
  ///
  /// Converts dot-separated backend keys (e.g. `'auth.error.banned'`)
  /// to snake_case keys (e.g. `'auth_error_banned'`) used in translation catalogs.
  static String fromError(dynamic error) {
    if (error == null) {
      return 'common_error_unknown';
    }

    if (error is DioException) {
      final statusCode = error.response?.statusCode;
      if (statusCode == 429) {
        return 'common_error_too_many_requests';
      }

      final data = error.response?.data;
      if (data is Map && data.containsKey('message')) {
        final message = data['message'];
        if (message is String && message.trim().isNotEmpty) {
          final known = _mapKnownRawMessage(message);
          if (known != null) return known;
          if (_looksLikeKey(message)) return _normalizeKey(message);
          return _normalizeKey(message);
        }
        if (message is List && message.isNotEmpty) {
          final first = message.first.toString();
          return _mapKnownRawMessage(first) ?? _normalizeKey(first);
        }
        if (message is Map && message.isNotEmpty) {
          return 'common_error_validation';
        }
      }

      // A handful of endpoints return a bare string body on failure.
      if (data is String && data.trim().isNotEmpty) {
        final known = _mapKnownRawMessage(data);
        if (known != null) return known;
        if (_looksLikeKey(data)) return _normalizeKey(data);
      }

      return _mapDioFailure(error);
    }

    if (error is TimeoutException) {
      return 'common_error_server_error';
    }

    if (error is PlatformException) {
      final mapped = _mapPlatformException(error);
      if (mapped != null) return mapped;
    }

    final errorString = error.toString().replaceFirst('Exception: ', '').trim();
    if (errorString.isEmpty) {
      return 'common_error_unknown';
    }

    final knownRaw = _mapKnownRawMessage(errorString);
    if (knownRaw != null) {
      return knownRaw;
    }

    if (_looksLikeKey(errorString)) {
      return _normalizeKey(errorString);
    }

    if (_isNetworkExceptionString(errorString)) {
      return 'common_error_network';
    }

    debugPrint('ApiErrorMapper unmapped error (${error.runtimeType}): $error');
    return 'common_error_unknown';
  }

  static String _mapDioFailure(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'common_error_timeout';
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return 'common_error_network';
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode ?? 0;
        if (status == 400) return 'common_error_validation';
        if (status == 401) return 'common_error_unauthorized';
        if (status == 403) return 'common_error_forbidden';
        if (status == 404) return 'common_error_resource_not_found';
        if (status == 409) return 'common_error_resource_already_exists';
        if (status == 429) return 'common_error_too_many_requests';
        return 'common_error_server_error';
      case DioExceptionType.cancel:
        return 'common_error_unknown';
      case DioExceptionType.unknown:
        final msg = '${error.error ?? ''} ${error.message ?? ''}';
        if (_isNetworkExceptionString(msg)) {
          return 'common_error_network';
        }
        return 'common_error_server_error';
      default:
        return 'common_error_timeout';
    }
  }

  static bool _isNetworkExceptionString(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection refused') ||
        lower.contains('connection reset') ||
        lower.contains('connection closed') ||
        lower.contains('network is unreachable') ||
        lower.contains('handshakeexception') ||
        lower.contains('connection error') ||
        lower.contains('no internet');
  }

  static String? _mapKnownRawMessage(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower == 'unauthorized' ||
        lower == 'no_refresh_token' ||
        lower == 'refresh_failed') {
      return 'common_error_unauthorized';
    }
    if (lower == 'forbidden' ||
        lower == 'forbidden resource' ||
        lower == 'access denied') {
      return 'common_error_forbidden';
    }
    if (lower == 'too many requests' ||
        lower.startsWith('too many requests') ||
        lower.startsWith('throttlerexception')) {
      return 'common_error_too_many_requests';
    }
    if (lower == 'file too large' ||
        lower == 'payload too large' ||
        lower == 'request entity too large') {
      return 'chat_media_error_file_too_large';
    }
    if (lower == 'bad request' || lower.startsWith('validation failed')) {
      return 'common_error_validation';
    }
    if (lower == 'not found' ||
        lower.startsWith('cannot get ') ||
        lower.startsWith('cannot post ') ||
        lower.startsWith('cannot put ') ||
        lower.startsWith('cannot patch ') ||
        lower.startsWith('cannot delete ')) {
      return 'common_error_resource_not_found';
    }
    if (lower == 'internal server error' ||
        lower == 'bad gateway' ||
        lower == 'service unavailable') {
      return 'common_error_server_error';
    }
    if (lower == 'gateway timeout') {
      return 'common_error_timeout';
    }
    if (lower == 'chat_conversation_closed') {
      return 'chat_error_conversation_closed';
    }
    return null;
  }

  static String? _mapPlatformException(PlatformException error) {
    final code = error.code.toLowerCase();
    final combined =
        '$code ${error.message ?? ''} ${error.details ?? ''}'.toLowerCase();

    if (combined.contains('-34018') ||
        combined.contains('-25299') ||
        combined.contains('unexpected security result code') ||
        combined.contains('keychain') ||
        combined.contains('entitlement')) {
      debugPrint(
        'ApiErrorMapper Keychain PlatformException: '
        'code=${error.code}, message=${error.message}, details=${error.details}',
      );
      return 'auth_error_secure_storage_unavailable';
    }

    if (code.startsWith('google_sign_in')) {
      debugPrint(
        'ApiErrorMapper GoogleSignIn PlatformException: '
        'code=${error.code}, message=${error.message}, details=${error.details}',
      );
      if (combined.contains('gidclientid') ||
          combined.contains('client_id') ||
          combined.contains('clientid') ||
          combined.contains('active configuration') ||
          combined.contains('url scheme')) {
        return 'auth_error_google_not_configured';
      }
      return 'auth_error_google_sign_in_failed';
    }

    return null;
  }

  /// Translates a backend error key, [DioException], or [Exception] using
  /// [EasyLocalization].
  ///
  /// Resolution order:
  /// 1. Normalize known raw HTTP/technical error strings to canonical keys.
  /// 2. Translate the backend `message` key (string or first list entry).
  /// 3. Append translated `errors` validation details, when present (including
  ///    localization of default `class-validator` English messages into MSA Arabic
  ///    or clean English).
  /// 4. Fall back to a localized generic message without leaking raw Dart/Dio
  ///    exception strings.
  static String translate(
    dynamic error, {
    String? locale,
    BuildContext? context,
    List<String>? args,
    Map<String, String>? namedArgs,
  }) {
    if (error == null) return '';

    final effectiveLocale = locale ??
        (context != null
            ? Localizations.maybeLocaleOf(context)?.languageCode
            : null);
    final isArabic = effectiveLocale?.toLowerCase().startsWith('ar') ?? true;
    final expectedLang = isArabic ? 'ar' : 'en';

    // A plain string is a translation key, a known raw backend string,
    // a leaked technical exception string, or an already localized message.
    if (error is String) {
      final raw = error.replaceFirst('Exception: ', '').trim();
      if (raw.isEmpty) return '';

      final known = _mapKnownRawMessage(raw);
      if (known != null) {
        return _translateKey(
              known,
              context,
              args,
              namedArgs,
              expectedLang: expectedLang,
            ) ??
            _fallbackForKey(known, isArabic);
      }

      if (_looksLikeKey(raw)) {
        final key = _normalizeKey(raw);
        final translated = _translateKey(
          key,
          context,
          args,
          namedArgs,
          expectedLang: expectedLang,
        );
        if (translated != null) return translated;
        return _fallbackForKey(key, isArabic);
      }

      if (_isTechnicalExceptionString(raw)) {
        final fallbackKey = _isNetworkExceptionString(raw)
            ? 'common_error_network'
            : 'common_error_unknown';
        return _translateKey(
              fallbackKey,
              context,
              args,
              namedArgs,
              expectedLang: expectedLang,
            ) ??
            _fallbackForKey(fallbackKey, isArabic);
      }

      // Already human-readable (for example a previously translated message).
      return raw;
    }

    final extracted = _extract(error);

    String? message;
    final rawMessage = extracted.message?.trim();
    if (rawMessage != null && rawMessage.isNotEmpty) {
      final known = _mapKnownRawMessage(rawMessage);
      if (known != null) {
        message = _translateKey(
              known,
              context,
              args,
              namedArgs,
              expectedLang: expectedLang,
            ) ??
            _fallbackForKey(known, isArabic);
      } else if (_looksLikeKey(rawMessage)) {
        final normalized = _normalizeKey(rawMessage);
        message = _translateKey(
          normalized,
          context,
          args,
          namedArgs,
          expectedLang: expectedLang,
        );
      } else if (!_isTechnicalExceptionString(rawMessage)) {
        message = _translateKey(
              _normalizeKey(rawMessage),
              context,
              args,
              namedArgs,
              expectedLang: expectedLang,
            ) ??
            rawMessage;
      }
    }

    // No usable backend message: resolve from the exception itself
    // (e.g. network failures -> `common_error_network`, 5xx -> `common_error_server_error`).
    final fallbackKey = _normalizeKey(fromError(error));
    message ??= _translateKey(
      fallbackKey,
      context,
      args,
      namedArgs,
      expectedLang: expectedLang,
    );

    final details =
        _formatDetails(extracted.errors, context, isArabic, expectedLang);
    if (details.isNotEmpty) {
      final base = (message != null && message.isNotEmpty)
          ? message
          : _fallbackForKey('common_error_validation', isArabic);
      return '$base\n$details';
    }

    return message ?? _fallbackForKey(fallbackKey, isArabic);
  }

  /// Direct fallback lookup retained for backward compatibility.
  static String getFallbackMessage(String key, {bool isArabic = true}) {
    return translate(key, locale: isArabic ? 'ar' : 'en');
  }

  static String? _translateKey(
    String key,
    BuildContext? context,
    List<String>? args,
    Map<String, String>? namedArgs, {
    String? expectedLang,
  }) {
    if (key.trim().isEmpty) return null;
    try {
      if (context != null && expectedLang != null) {
        final easyLang = EasyLocalization.of(context)?.locale.languageCode;
        if (easyLang != null && easyLang != expectedLang) {
          // EasyLocalization is mid-transition to the active UI locale;
          // avoid returning opposite-language text from the stale catalog.
          return null;
        }
      }
      final translated = key.tr(
        context: context,
        args: args,
        namedArgs: namedArgs,
      );
      if (translated != key && translated.trim().isNotEmpty) {
        return translated;
      }
    } catch (_) {
      // EasyLocalization not yet initialized or context is unavailable.
    }
    return null;
  }

  static _BackendError _extract(dynamic error) {
    if (error is! DioException) {
      if (error is TimeoutException) {
        return const _BackendError(message: 'common.error.server_error');
      }
      if (error is PlatformException) {
        final mapped = _mapPlatformException(error);
        if (mapped != null) {
          return _BackendError(message: mapped);
        }
      }
      final raw = error?.toString().replaceFirst('Exception: ', '').trim();
      if (raw == null || raw.isEmpty || _isTechnicalExceptionString(raw)) {
        return const _BackendError();
      }
      return _BackendError(message: raw);
    }

    final data = error.response?.data;
    String? message;
    Map<String, List<String>>? errors;

    if (data is Map) {
      final raw = data['message'];
      if (raw is String && raw.trim().isNotEmpty) {
        message = raw;
      } else if (raw is List && raw.isNotEmpty) {
        message = raw.first.toString();
        errors = {'': raw.map((e) => e.toString()).toList()};
      } else if (raw is Map && raw.isNotEmpty) {
        message = 'common.error.validation';
        errors = _parseErrors(raw);
      }

      errors ??= _parseErrors(data['errors']);
      if (message == null && errors != null && errors.isNotEmpty) {
        message = 'common.error.validation';
      }
    } else if (data is String && data.trim().isNotEmpty) {
      message = data.trim();
    }

    return _BackendError(message: message, errors: errors);
  }

  static Map<String, List<String>>? _parseErrors(dynamic raw) {
    if (raw is! Map) return null;
    final out = <String, List<String>>{};
    raw.forEach((key, value) {
      if (value is List) {
        final list = value
            .where((e) => e != null && e is! Map)
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (list.isNotEmpty) {
          out[key.toString()] = list;
        }
      } else if (value != null && value is! Map) {
        final str = value.toString().trim();
        if (str.isNotEmpty) {
          out[key.toString()] = [str];
        }
      }
    });
    return out.isEmpty ? null : out;
  }

  static String _formatDetails(
    Map<String, List<String>>? errors,
    BuildContext? context,
    bool isArabic,
    String expectedLang,
  ) {
    if (errors == null || errors.isEmpty) return '';
    final lines = <String>[];
    final seen = <String>{};
    errors.forEach((field, messages) {
      final fieldLabel = _localizeFieldName(field, isArabic);
      final standaloneParts = <String>[];
      final constraintParts = <String>[];

      for (final m in messages) {
        final trimmed = m.trim();
        if (trimmed.isEmpty) continue;
        if (_looksLikeKey(trimmed)) {
          final translated = _translateKey(
            _normalizeKey(trimmed),
            context,
            null,
            null,
            expectedLang: expectedLang,
          );
          if (translated != null && translated.isNotEmpty) {
            standaloneParts.add(translated);
            continue;
          }
        }
        final constraint =
            _translateValidationConstraint(trimmed, field, isArabic);
        if (constraint.isNotEmpty) {
          constraintParts.add(constraint);
        }
      }

      for (final part in standaloneParts) {
        if (seen.add(part)) lines.add(part);
      }

      if (constraintParts.isNotEmpty) {
        final joined = constraintParts.toSet().join(isArabic ? '، ' : ', ');
        final line = (fieldLabel != null && fieldLabel.isNotEmpty)
            ? '$fieldLabel: $joined'
            : joined;
        if (seen.add(line)) lines.add(line);
      }
    });
    return lines.join('\n');
  }

  /// Translates common NestJS `class-validator` default English constraint
  /// messages into clean Modern Standard Arabic or English.
  static String _translateValidationConstraint(
    String raw,
    String field,
    bool isArabic,
  ) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    // Strip leading property name from default class-validator phrasing
    // e.g. "email must be an email" -> "must be an email"
    var body = trimmed;
    final lastFieldSegment = field.split('.').last;
    if (lastFieldSegment.isNotEmpty &&
        body.toLowerCase().startsWith('${lastFieldSegment.toLowerCase()} ')) {
      body = body.substring(lastFieldSegment.length + 1).trim();
    }
    final lower = body.toLowerCase();

    if (lower.contains('should not be empty') ||
        lower.contains('should not be null or undefined')) {
      return isArabic ? 'هذا الحقل مطلوب.' : 'This field is required.';
    }
    if (lower.contains('must be an email')) {
      return isArabic
          ? 'يجب إدخال عنوان بريد إلكتروني صحيح.'
          : 'Must be a valid email address.';
    }
    if (lower.contains('must be a valid phone number')) {
      return isArabic
          ? 'يجب إدخال رقم هاتف صحيح.'
          : 'Must be a valid phone number.';
    }
    if (lower.contains('must be a uuid')) {
      return isArabic ? 'المعرف المدخل غير صالح.' : 'Must be a valid identifier.';
    }
    if (lower.contains('must be a url address')) {
      return isArabic ? 'يجب إدخال رابط صحيح.' : 'Must be a valid URL.';
    }
    if (lower.contains('must be a valid iso 8601 date string') ||
        lower.contains('must be a date')) {
      return isArabic ? 'يجب إدخال تاريخ صحيح.' : 'Must be a valid date.';
    }
    if (lower.contains('must be a boolean value')) {
      return isArabic
          ? 'يجب أن تكون القيمة صحيحة (نعم أو لا).'
          : 'Must be a valid boolean value.';
    }
    if (lower.contains('must be an integer number')) {
      return isArabic
          ? 'يجب إدخال عدد صحيح.'
          : 'Must be a whole number.';
    }
    if (lower.contains('must be a number')) {
      return isArabic ? 'يجب إدخال قيمة رقمية صحيحة.' : 'Must be a valid number.';
    }
    if (lower.contains('must be a positive number')) {
      return isArabic
          ? 'يجب أن تكون القيمة أكبر من الصفر.'
          : 'Must be greater than zero.';
    }
    if (lower.contains('must be a string')) {
      return isArabic ? 'يجب إدخال نص صحيح.' : 'Must be valid text.';
    }
    if (lower.contains('must be an array')) {
      return isArabic ? 'يجب أن تكون القيمة قائمة صحيحة.' : 'Must be a valid list.';
    }
    if (lower.contains('must be one of the following values') ||
        lower.contains('must be a valid enum value')) {
      return isArabic
          ? 'القيمة المختارة غير صالحة.'
          : 'Selected value is not valid.';
    }

    final minLen = RegExp(r'longer than or equal to (\d+) characters')
        .firstMatch(lower);
    if (minLen != null) {
      final n = minLen.group(1)!;
      return isArabic
          ? 'يجب ألا يقل عن $n أحرف.'
          : 'Must be at least $n characters.';
    }

    final maxLen = RegExp(r'shorter than or equal to (\d+) characters')
        .firstMatch(lower);
    if (maxLen != null) {
      final n = maxLen.group(1)!;
      return isArabic
          ? 'يجب ألا يتجاوز $n حرفاً.'
          : 'Must be at most $n characters.';
    }

    final minVal = RegExp(r'must not be less than (-?\d+(?:\.\d+)?)')
        .firstMatch(lower);
    if (minVal != null) {
      final n = minVal.group(1)!;
      return isArabic
          ? 'يجب ألا تقل القيمة عن $n.'
          : 'Must not be less than $n.';
    }

    final maxVal = RegExp(r'must not be greater than (-?\d+(?:\.\d+)?)')
        .firstMatch(lower);
    if (maxVal != null) {
      final n = maxVal.group(1)!;
      return isArabic
          ? 'يجب ألا تزيد القيمة عن $n.'
          : 'Must not be greater than $n.';
    }

    final minSize =
        RegExp(r'must contain at least (\d+) elements').firstMatch(lower);
    if (minSize != null) {
      final n = minSize.group(1)!;
      return isArabic
          ? 'يجب تحديد $n عنصر على الأقل.'
          : 'Must contain at least $n item(s).';
    }

    final maxSize =
        RegExp(r'must contain no more than (\d+) elements').firstMatch(lower);
    if (maxSize != null) {
      final n = maxSize.group(1)!;
      return isArabic
          ? 'يجب ألا يتجاوز العدد $n عنصر.'
          : 'Must contain no more than $n item(s).';
    }

    if (lower.contains('must match ') || lower == 'is invalid') {
      return isArabic ? 'الصيغة المدخلة غير صحيحة.' : 'Invalid format.';
    }

    // Fallback when an unrecognized English validator constraint appears in Arabic mode
    return isArabic ? 'القيمة المدخلة غير صالحة.' : trimmed;
  }

  static String? _localizeFieldName(String rawField, bool isArabic) {
    final key = rawField.split('.').last.trim();
    if (key.isEmpty) return null;
    const arFields = <String, String>{
      'email': 'البريد الإلكتروني',
      'password': 'كلمة المرور',
      'currentPassword': 'كلمة المرور الحالية',
      'newPassword': 'كلمة المرور الجديدة',
      'phone': 'رقم الهاتف',
      'name': 'الاسم',
      'nameAr': 'الاسم بالعربية',
      'title': 'العنوان',
      'titleAr': 'العنوان بالعربية',
      'description': 'الوصف',
      'descriptionAr': 'الوصف بالعربية',
      'content': 'المحتوى',
      'contentAr': 'المحتوى بالعربية',
      'price': 'السعر',
      'basePrice': 'السعر الأساسي',
      'comparePrice': 'سعر المقارنة',
      'quantity': 'الكمية',
      'stock': 'المخزون',
      'amount': 'المبلغ',
      'address': 'العنوان',
      'slug': 'الرابط المختصر',
      'version': 'الإصدار',
      'status': 'الحالة',
      'rating': 'التقييم',
      'vendorRating': 'تقييم المتجر',
      'driverRating': 'تقييم السائق',
      'comment': 'التعليق',
      'notes': 'الملاحظات',
      'reason': 'السبب',
      'code': 'الرمز',
      'otp': 'رمز التحقق',
      'startDate': 'تاريخ البداية',
      'endDate': 'تاريخ النهاية',
      'startTime': 'وقت البداية',
      'endTime': 'وقت النهاية',
      'latitude': 'دائرة العرض',
      'longitude': 'خط الطول',
      'lat': 'دائرة العرض',
      'lng': 'خط الطول',
      'zoneId': 'المنطقة',
      'branchId': 'الفرع',
      'vendorId': 'المتجر',
      'driverId': 'السائق',
      'productId': 'المنتج',
      'orderId': 'الطلب',
      'categoryId': 'التصنيف',
      'vehicleType': 'نوع المركبة',
      'paymentMethod': 'طريقة الدفع',
      'walletNumber': 'رقم المحفظة',
      'provider': 'مزود الخدمة',
      'nationalId': 'الرقم القومي',
      'licenseNumber': 'رقم الرخصة',
      'vehiclePlate': 'رقم اللوحة',
      'sku': 'رمز المنتج',
    };
    const enFields = <String, String>{
      'email': 'Email',
      'password': 'Password',
      'currentPassword': 'Current password',
      'newPassword': 'New password',
      'phone': 'Phone number',
      'name': 'Name',
      'nameAr': 'Arabic name',
      'title': 'Title',
      'titleAr': 'Arabic title',
      'description': 'Description',
      'descriptionAr': 'Arabic description',
      'content': 'Content',
      'contentAr': 'Arabic content',
      'price': 'Price',
      'basePrice': 'Base price',
      'comparePrice': 'Compare price',
      'quantity': 'Quantity',
      'stock': 'Stock',
      'amount': 'Amount',
      'address': 'Address',
      'slug': 'Slug',
      'version': 'Version',
      'status': 'Status',
      'rating': 'Rating',
      'vendorRating': 'Store rating',
      'driverRating': 'Driver rating',
      'comment': 'Comment',
      'notes': 'Notes',
      'reason': 'Reason',
      'code': 'Code',
      'otp': 'Verification code',
      'startDate': 'Start date',
      'endDate': 'End date',
      'startTime': 'Start time',
      'endTime': 'End time',
      'latitude': 'Latitude',
      'longitude': 'Longitude',
      'lat': 'Latitude',
      'lng': 'Longitude',
      'zoneId': 'Zone',
      'branchId': 'Branch',
      'vendorId': 'Store',
      'driverId': 'Driver',
      'productId': 'Product',
      'orderId': 'Order',
      'categoryId': 'Category',
      'vehicleType': 'Vehicle type',
      'paymentMethod': 'Payment method',
      'walletNumber': 'Wallet number',
      'provider': 'Provider',
      'nationalId': 'National ID',
      'licenseNumber': 'License number',
      'vehiclePlate': 'Vehicle plate',
      'sku': 'SKU',
    };

    return isArabic ? arFields[key] : enFields[key];
  }

  static bool _isTechnicalExceptionString(String value) =>
      _technicalExceptionPattern.hasMatch(value.trim()) ||
      _isNetworkExceptionString(value);

  static bool _looksLikeKey(String value) =>
      _keyPattern.hasMatch(value.trim());

  static String _normalizeKey(String raw) {
    return raw.trim().replaceAll('.', '_').replaceAll('-', '_');
  }

  static String _fallbackForKey(String key, bool isArabic) {
    switch (key) {
      case 'common_error_network':
        return isArabic
            ? 'تعذر الاتصال بالشبكة. يرجى التحقق من اتصالك بالإنترنت والمحاولة مرة أخرى.'
            : 'Network connection failed. Please check your internet connection and try again.';
      case 'common_error_timeout':
        return isArabic
            ? 'انتهت مهلة الطلب. يرجى التحقق من الاتصال والمحاولة مرة أخرى.'
            : 'The request timed out. Please check your connection and try again.';
      case 'common_error_server_error':
        return isArabic
            ? 'حدث خطأ في الخادم. يرجى المحاولة مرة أخرى لاحقاً.'
            : 'Server Error: Please try again later.';
      case 'common_error_validation':
        return isArabic
            ? 'خطأ في التحقق من البيانات: يرجى مراجعة المدخلات والمحاولة مرة أخرى.'
            : 'Validation Error: Please check your input.';
      case 'common_error_unauthorized':
        return isArabic
            ? 'غير مصرح به: يرجى تسجيل الدخول مرة أخرى.'
            : 'Unauthorized: Please log in again.';
      case 'common_error_forbidden':
        return isArabic
            ? 'تم رفض الوصول: ليس لديك صلاحية لتنفيذ هذا الإجراء.'
            : 'Access Denied: You do not have permission.';
      case 'common_error_too_many_requests':
        return isArabic
            ? 'تم تجاوز الحد المسموح به من الطلبات. يرجى الانتظار قليلاً ثم المحاولة مرة أخرى.'
            : 'Too many requests. Please slow down.';
      case 'common_error_resource_not_found':
        return isArabic
            ? 'العنصر المطلوب غير موجود.'
            : 'Requested resource was not found.';
      case 'common_error_resource_already_exists':
        return isArabic
            ? 'العنصر موجود بالفعل.'
            : 'Resource already exists.';
      default:
        return _generic(isArabic);
    }
  }

  static String _generic(bool isArabic) {
    return isArabic
        ? 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.'
        : 'An unexpected error occurred. Please try again.';
  }
}

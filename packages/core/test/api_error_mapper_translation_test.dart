import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiErrorMapper normalization & EN/MSA Arabic translation', () {
    test('normalizes raw NestJS/HTTP strings to canonical keys', () {
      expect(ApiErrorMapper.fromError('Unauthorized'), 'common_error_unauthorized');
      expect(
        ApiErrorMapper.fromError('Forbidden resource'),
        'common_error_forbidden',
      );
      expect(
        ApiErrorMapper.fromError('Too many requests. Please slow down.'),
        'common_error_too_many_requests',
      );
      expect(
        ApiErrorMapper.fromError('File too large'),
        'chat_media_error_file_too_large',
      );
      expect(
        ApiErrorMapper.fromError('Validation failed (uuid is expected)'),
        'common_error_validation',
      );
      expect(
        ApiErrorMapper.fromError('CHAT_CONVERSATION_CLOSED'),
        'chat_error_conversation_closed',
      );
    });

    test('maps DioException network, timeout, and status errors cleanly', () {
      final req = RequestOptions(path: '/orders');
      expect(
        ApiErrorMapper.fromError(
          DioException(requestOptions: req, type: DioExceptionType.connectionError),
        ),
        'common_error_network',
      );
      expect(
        ApiErrorMapper.fromError(
          DioException(requestOptions: req, type: DioExceptionType.connectionTimeout),
        ),
        'common_error_timeout',
      );
      expect(
        ApiErrorMapper.fromError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: req, statusCode: 403),
          ),
        ),
        'common_error_forbidden',
      );
      expect(
        ApiErrorMapper.fromError(
          DioException(
            requestOptions: req,
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: req, statusCode: 429),
          ),
        ),
        'common_error_too_many_requests',
      );
    });

    test('never leaks raw Dart/Dio exception strings to English or Arabic UI', () {
      const rawDio = 'DioException [bad response]: This exception was thrown...';
      const rawSocket = 'SocketException: Failed host lookup: api.otlob.online';
      const rawState = 'Bad state: Failed to deserialize response';

      for (final raw in [rawDio, rawSocket, rawState]) {
        final ar = ApiErrorMapper.translate(raw, locale: 'ar');
        final en = ApiErrorMapper.translate(raw, locale: 'en');
        expect(ar, isNot(contains('DioException')));
        expect(ar, isNot(contains('SocketException')));
        expect(ar, isNot(contains('Bad state')));
        expect(en, isNot(contains('DioException')));
        expect(en, isNot(contains('SocketException')));
        expect(en, isNot(contains('Bad state')));
      }
    });

    test('translates class-validator English details into MSA Arabic and English', () {
      final req = RequestOptions(path: '/auth/register');
      final dioErr = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 400,
          data: {
            'message': 'common.error.validation',
            'errors': {
              'email': ['email must be an email'],
              'quantity': ['quantity must not be less than 1'],
              'name': ['name should not be empty'],
            },
          },
        ),
      );

      final ar = ApiErrorMapper.translate(dioErr, locale: 'ar');
      expect(ar, contains('البريد الإلكتروني: يجب إدخال عنوان بريد إلكتروني صحيح.'));
      expect(ar, contains('الكمية: يجب ألا تقل القيمة عن 1.'));
      expect(ar, contains('الاسم: هذا الحقل مطلوب.'));
      expect(ar, isNot(contains('must be an email')));

      final en = ApiErrorMapper.translate(dioErr, locale: 'en');
      expect(en, contains('Email: Must be a valid email address.'));
      expect(en, contains('Quantity: Must not be less than 1.'));
      expect(en, contains('Name: This field is required.'));
    });

    test('never leaks internal camelCase DTO fields or generic field prefix', () {
      final req = RequestOptions(path: '/reviews');
      final dioErr = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 400,
          data: {
            'message': 'common.error.validation',
            'errors': {
              'driverRatingRequiredCheck': ['driverRatingRequiredCheck must be an integer number'],
            },
          },
        ),
      );

      final ar = ApiErrorMapper.translate(dioErr, locale: 'ar');
      final en = ApiErrorMapper.translate(dioErr, locale: 'en');
      expect(ar, isNot(contains('driverRatingRequiredCheck')));
      expect(ar, isNot(contains('حقل:')));
      expect(ar, contains('يجب إدخال عدد صحيح.'));
      expect(en, isNot(contains('driverRatingRequiredCheck')));
      expect(en, contains('Must be a whole number.'));
    });

    test('maps reverse-proxy and gateway error messages cleanly', () {
      expect(ApiErrorMapper.fromError('Bad Gateway'), 'common_error_server_error');
      expect(ApiErrorMapper.fromError('Service Unavailable'), 'common_error_server_error');
      expect(ApiErrorMapper.fromError('Gateway Timeout'), 'common_error_timeout');
      expect(ApiErrorMapper.fromError('Payload Too Large'), 'chat_media_error_file_too_large');
      expect(ApiErrorMapper.fromError('Cannot POST /v1/unknown'), 'common_error_resource_not_found');
    });

    test('all backend response.constants.ts keys exist in en.json and ar.json with MSA Arabic', () {
      final constantsFile = File(
        '../../backend/src/common/constants/response.constants.ts',
      );
      final enFile = File('assets/translations/en.json');
      final arFile = File('assets/translations/ar.json');

      final ts = constantsFile.readAsStringSync();
      final en = jsonDecode(enFile.readAsStringSync()) as Map<String, dynamic>;
      final ar = jsonDecode(arFile.readAsStringSync()) as Map<String, dynamic>;

      final matches = RegExp(r":\s*\n?\s*'([^']+)'").allMatches(ts);
      final backendKeys = matches.map((m) => m.group(1)!).toList();
      expect(backendKeys, isNotEmpty);

      final colloquialPattern = RegExp(
        r'(?:^|\s)(مش|مفيش|مينفعش|معرفناش|عشان|دلوقتي|تاني|شوية|لسه|أوي|اوي|كده|ده|دي|دول|اللي|بس|مظبوط|حصل|جرب|استنى|غلط|بتاع|السيرفر|الإيميل|الموبايل|كفاية|بره|السواقين|عايز|شيل|بيها|معندكش|واحد جديد)(?:\s|[.,،:!؟]|$)',
      );

      for (final rawKey in backendKeys) {
        final key = rawKey.replaceAll('.', '_').replaceAll('-', '_');
        expect(en[key], isA<String>(), reason: 'Missing EN translation for $key');
        expect(ar[key], isA<String>(), reason: 'Missing AR translation for $key');
        expect((en[key] as String).trim(), isNotEmpty, reason: 'Empty EN for $key');
        expect((ar[key] as String).trim(), isNotEmpty, reason: 'Empty AR for $key');
        expect(
          colloquialPattern.hasMatch(ar[key] as String),
          isFalse,
          reason: 'Colloquial Arabic found in core ar.json for $key: ${ar[key]}',
        );
      }

      // Also verify Driver and Vendor ARB error translations contain zero colloquialisms.
      for (final arbPath in [
        '../../apps/driver/lib/l10n/app_ar.arb',
        '../../apps/vendor/lib/l10n/app_ar.arb',
      ]) {
        final arb =
            jsonDecode(File(arbPath).readAsStringSync()) as Map<String, dynamic>;
        arb.forEach((key, value) {
          if (value is! String) return;
          final isErrorKey = key.contains('_error_') ||
              key.toLowerCase().contains('error') ||
              key.toLowerCase().contains('fail');
          if (!isErrorKey) return;
          expect(
            colloquialPattern.hasMatch(value),
            isFalse,
            reason: 'Colloquial Arabic found in $arbPath for $key: $value',
          );
        });
      }
    });
  });
}

import 'package:dio/dio.dart';
import 'package:driver/features/shifts/presentation/shift_start_error_formatter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ShiftStartErrorFormatter', () {
    test('formats Arabic tomorrow morning shift tapped the night before (7:27 PM -> 5:00 AM)', () {
      final now = DateTime(2026, 12, 6, 19, 27);
      final shiftStart = DateTime(2026, 12, 7, 5, 0);
      final earliestStart = shiftStart.subtract(const Duration(minutes: 30));

      final msg = ShiftStartErrorFormatter.formatTooEarlyMessage(
        shiftStart: shiftStart,
        earliestStart: earliestStart,
        earlyStartMinutes: 30,
        isArabic: true,
        now: now,
      );

      expect(msg, contains('غداً الساعة 5:00 ص'));
      expect(msg, contains('30 دقيقة'));
      expect(msg, contains('4:30 ص'));
      expect(msg, contains('9 س و 3 د'));
    });

    test('formats English same-day shift message with remaining minutes', () {
      final now = DateTime(2026, 12, 7, 4, 10);
      final shiftStart = DateTime(2026, 12, 7, 5, 0);
      final earliestStart = shiftStart.subtract(const Duration(minutes: 30));

      final msg = ShiftStartErrorFormatter.formatTooEarlyMessage(
        shiftStart: shiftStart,
        earliestStart: earliestStart,
        earlyStartMinutes: 30,
        isArabic: false,
        now: now,
      );

      expect(msg, contains('today at 5:00 AM'));
      expect(msg, contains('30 min early'));
      expect(msg, contains('4:30 AM'));
      expect(msg, contains('in 20 min'));
    });

    test('formats message cleanly when earlyStartMinutes is 0', () {
      final now = DateTime(2026, 12, 7, 4, 40);
      final shiftStart = DateTime(2026, 12, 7, 5, 0);

      final msgAr = ShiftStartErrorFormatter.formatTooEarlyMessage(
        shiftStart: shiftStart,
        earliestStart: shiftStart,
        earlyStartMinutes: 0,
        isArabic: true,
        now: now,
      );
      expect(msgAr, contains('في الموعد المحدد'));
      expect(msgAr, contains('20 دقيقة'));

      final msgEn = ShiftStartErrorFormatter.formatTooEarlyMessage(
        shiftStart: shiftStart,
        earliestStart: shiftStart,
        earlyStartMinutes: 0,
        isArabic: false,
        now: now,
      );
      expect(msgEn, contains('at the scheduled time'));
      expect(msgEn, contains('in 20 min'));
    });

    test('parses structured backend errors payload from DioException', () {
      final now = DateTime(2026, 12, 6, 19, 27);
      final shiftStart = DateTime(2026, 12, 7, 5, 0);
      final earliestStart = shiftStart.subtract(const Duration(minutes: 45));

      final dioError = DioException(
        requestOptions: RequestOptions(path: '/drivers/shifts/s1/start'),
        response: Response(
          requestOptions: RequestOptions(path: '/drivers/shifts/s1/start'),
          statusCode: 400,
          data: {
            'success': false,
            'statusCode': 400,
            'message': 'driver.error.shift_too_early',
            'errors': {
              'earliestStartAt': [earliestStart.toIso8601String()],
              'earlyStartMinutes': ['45'],
              'shiftStartTime': [shiftStart.toIso8601String()],
            },
          },
        ),
      );

      final msg = ShiftStartErrorFormatter.formatTooEarlyFromError(
        error: dioError,
        shift: const {},
        isArabic: true,
        now: now,
      );

      expect(msg, isNotNull);
      expect(msg, contains('45 دقيقة'));
      expect(msg, contains('4:15 ص'));
      expect(msg, contains('8 س و 48 د'));
    });
  });
}

import 'package:dio/dio.dart';
import 'package:intl/intl.dart';
import 'package:ui_kit/ui_kit.dart';

/// Builds clear, actionable shift-start timing messages in Arabic and English
/// using the backend's configured `driverShiftEarlyStartMinutes` / structured
/// `SHIFT_TOO_EARLY` error details.
class ShiftStartErrorFormatter {
  ShiftStartErrorFormatter._();

  static DateTime? parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw.toLocal();
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    return DateTime.tryParse(str)?.toLocal();
  }

  static int? parseInt(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) return raw;
    if (raw is num) return raw.floor();
    return int.tryParse(raw.toString().trim());
  }

  static String? _firstErrorField(dynamic error, String key) {
    if (error is! DioException) return null;
    final data = error.response?.data;
    if (data is! Map) return null;
    final errors = data['errors'];
    if (errors is! Map) return null;
    final field = errors[key];
    if (field is List && field.isNotEmpty) {
      return field.first?.toString();
    }
    if (field is String && field.trim().isNotEmpty) {
      return field.trim();
    }
    return null;
  }

  /// Extracts backend-provided timing details from a `SHIFT_TOO_EARLY` error
  /// (falling back to the shift payload & public config when unavailable) and
  /// formats a human-friendly message telling the driver when the shift starts,
  /// when early start opens, and how much time remains.
  static String? formatTooEarlyFromError({
    required dynamic error,
    required Map<String, dynamic> shift,
    required bool isArabic,
    int? fallbackEarlyStartMinutes,
    DateTime? now,
  }) {
    final shiftStart =
        parseDate(_firstErrorField(error, 'shiftStartTime')) ??
        parseDate(shift['startTime'] ?? shift['shiftPool']?['startTime']);
    final earliestStart = parseDate(_firstErrorField(error, 'earliestStartAt'));
    final earlyMinutes =
        parseInt(_firstErrorField(error, 'earlyStartMinutes')) ??
        fallbackEarlyStartMinutes;

    if (shiftStart == null && earliestStart == null) return null;

    final resolvedEarlyMinutes =
        earlyMinutes ??
        (shiftStart != null && earliestStart != null
            ? shiftStart.difference(earliestStart).inMinutes.clamp(0, 1440)
            : 0);
    final resolvedShiftStart =
        shiftStart ??
        earliestStart!.add(Duration(minutes: resolvedEarlyMinutes));
    final resolvedEarliestStart =
        earliestStart ??
        resolvedShiftStart.subtract(Duration(minutes: resolvedEarlyMinutes));

    return formatTooEarlyMessage(
      shiftStart: resolvedShiftStart,
      earliestStart: resolvedEarliestStart,
      earlyStartMinutes: resolvedEarlyMinutes,
      isArabic: isArabic,
      now: now,
    );
  }

  static String formatTooEarlyMessage({
    required DateTime shiftStart,
    required DateTime earliestStart,
    required int earlyStartMinutes,
    required bool isArabic,
    DateTime? now,
  }) {
    final current = (now ?? DateTime.now()).toLocal();
    final localShiftStart = shiftStart.toLocal();
    final localEarliestStart = earliestStart.toLocal();
    final locale = isArabic ? 'ar' : 'en';

    final shiftWhen = _formatDateAndTime(
      localShiftStart,
      reference: current,
      locale: locale,
      isArabic: isArabic,
    );
    final earliestTime = TimeFormatter.formatTime12h(
      localEarliestStart,
      locale: locale,
    );
    final earliestSameDayAsShift = _isSameDay(
      localEarliestStart,
      localShiftStart,
    );
    final earliestLabel = earliestSameDayAsShift
        ? (isArabic ? 'الساعة $earliestTime' : earliestTime)
        : _formatDateAndTime(
            localEarliestStart,
            reference: current,
            locale: locale,
            isArabic: isArabic,
          );

    final remaining = localEarliestStart.difference(current);
    final remainingText = _formatRemaining(remaining, isArabic: isArabic);

    if (earlyStartMinutes > 0) {
      if (isArabic) {
        final remPart = remainingText.isNotEmpty ? '، متبقي $remainingText' : '';
        return 'موعد الوردية $shiftWhen — يمكنك البدء مبكراً بـ $earlyStartMinutes دقيقة (من $earliestLabel$remPart).';
      }
      final remPart = remainingText.isNotEmpty ? ', in $remainingText' : '';
      return 'Shift starts $shiftWhen — you can start $earlyStartMinutes min early (from $earliestLabel$remPart).';
    }

    if (isArabic) {
      final remPart = remainingText.isNotEmpty ? ' (متبقي $remainingText)' : '';
      return 'موعد الوردية $shiftWhen — يمكنك البدء في الموعد المحدد$remPart.';
    }
    final remPart = remainingText.isNotEmpty ? ' (in $remainingText)' : '';
    return 'Shift starts $shiftWhen — you can start at the scheduled time$remPart.';
  }

  static bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String _formatDateAndTime(
    DateTime target, {
    required DateTime reference,
    required String locale,
    required bool isArabic,
  }) {
    final timeStr = TimeFormatter.formatTime12h(target, locale: locale);
    final today = DateTime(reference.year, reference.month, reference.day);
    final targetDay = DateTime(target.year, target.month, target.day);
    final dayDiff = targetDay.difference(today).inDays;

    if (dayDiff == 0) {
      return isArabic ? 'اليوم الساعة $timeStr' : 'today at $timeStr';
    }
    if (dayDiff == 1) {
      return isArabic ? 'غداً الساعة $timeStr' : 'tomorrow at $timeStr';
    }
    String dayStr;
    try {
      dayStr = DateFormat('EEE, MMM d', locale).format(target);
    } catch (_) {
      dayStr = DateFormat('EEE, MMM d').format(target);
    }
    return isArabic ? '$dayStr الساعة $timeStr' : '$dayStr at $timeStr';
  }

  static String _formatRemaining(Duration remaining, {required bool isArabic}) {
    if (remaining <= Duration.zero) return '';
    // Round up partial minutes so "14m 20s" reads cleanly as "15 min" rather than "14 min".
    final totalMinutes = (remaining.inSeconds / 60).ceil().clamp(1, 999999);
    final days = totalMinutes ~/ (24 * 60);
    final hours = (totalMinutes % (24 * 60)) ~/ 60;
    final mins = totalMinutes % 60;

    if (days > 0) {
      if (isArabic) {
        final dayLabel = days == 1 ? 'يوم' : '$days أيام';
        return hours > 0 ? '$dayLabel و $hours س' : dayLabel;
      }
      return hours > 0 ? '${days}d ${hours}h' : '${days}d';
    }
    if (hours > 0) {
      if (isArabic) {
        return mins > 0 ? '$hours س و $mins د' : '$hours س';
      }
      return mins > 0 ? '${hours}h ${mins}m' : '${hours}h';
    }
    if (isArabic) {
      return '$mins دقيقة';
    }
    return '$mins min';
  }
}

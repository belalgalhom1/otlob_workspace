import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../theme/app_colors.dart';
import 'app_dialog.dart';

/// Enterprise-grade, RTL-safe date range picker dialog.
///
/// Replaces Flutter's Material `showDateRangePicker` input mode, which suffers
/// from a well-known Arabic RTL bidi bug (displaying `d/M/y` visually reversed
/// as `y/M/d` while rejecting `y/M/d` input with `"التنسيق غير ..."`).
///
/// Features:
/// - Strict LTR date fields (`YYYY-MM-DD`) so digits never reverse in RTL.
/// - Lenient parser supporting `YYYY-MM-DD`, `YYYY/M/D`, `DD/MM/YYYY`,
///   `D/M/YYYY`, `DD-MM-YYYY`, and Arabic-Indic digits (`٠١٢٣٤٥٦٧٨٩`).
/// - One-tap visual calendar button per field (`DatePickerEntryMode.calendarOnly`).
/// - One-tap quick range presets (Today, Last 7 days, Last 30 days, This month).
class AppDateRangePicker {
  AppDateRangePicker._();

  static final RegExp _bidiMarks = RegExp(r'[\u200E\u200F\u202A-\u202E\u2066-\u2069]');

  /// Formats [date] in canonical ISO calendar form `YYYY-MM-DD`.
  static String formatIso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// Normalizes Arabic-Indic / Eastern Arabic digits to ASCII `0-9` and strips
  /// invisible Unicode bidi control characters.
  static String normalizeDigits(String input) {
    final cleaned = input.replaceAll(_bidiMarks, '').trim();
    final sb = StringBuffer();
    for (final code in cleaned.runes) {
      if (code >= 0x0660 && code <= 0x0669) {
        sb.writeCharCode(0x30 + (code - 0x0660));
      } else if (code >= 0x06F0 && code <= 0x06F9) {
        sb.writeCharCode(0x30 + (code - 0x06F0));
      } else {
        sb.writeCharCode(code);
      }
    }
    return sb.toString();
  }

  /// Parses user-typed dates flexibly:
  /// - `YYYY-MM-DD` / `YYYY/M/D` / `YYYY.M.D` (4-digit year first)
  /// - `DD/MM/YYYY` / `D/M/YYYY` / `DD-MM-YYYY` (4-digit year last)
  ///
  /// Returns `null` when the string is malformed or represents an impossible
  /// calendar date (e.g., Feb 30 or month 13).
  static DateTime? parseDateInput(String raw) {
    final normalized = normalizeDigits(raw);
    if (normalized.isEmpty) return null;

    final parts = normalized
        .split(RegExp(r'[/\-\.\s]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length != 3) return null;

    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2]);
    if (a == null || b == null || c == null) return null;

    int year;
    int month;
    int day;

    if (parts[0].length == 4) {
      // YYYY-M-D or YYYY/M/D
      year = a;
      month = b;
      day = c;
    } else if (parts[2].length == 4) {
      // D/M/YYYY or DD-MM-YYYY
      day = a;
      month = b;
      year = c;
    } else {
      return null;
    }

    if (year < 1900 || year > 2200 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }

    final candidate = DateTime(year, month, day);
    if (candidate.year != year ||
        candidate.month != month ||
        candidate.day != day) {
      return null;
    }
    return candidate;
  }

  /// Opens the branded date range picker dialog and returns the selected
  /// inclusive [DateTimeRange], or `null` if cancelled.
  static Future<DateTimeRange?> show({
    required BuildContext context,
    required DateTime firstDate,
    required DateTime lastDate,
    DateTimeRange? initialDateRange,
    String? helpText,
    String? saveText,
  }) {
    final minDay = DateTime(firstDate.year, firstDate.month, firstDate.day);
    final maxDay = DateTime(lastDate.year, lastDate.month, lastDate.day);
    return showDialog<DateTimeRange>(
      context: context,
      builder: (_) => _AppDateRangePickerDialog(
        firstDate: minDay,
        lastDate: maxDay,
        initialDateRange: initialDateRange,
        helpText: helpText,
        saveText: saveText,
      ),
    );
  }
}

class _AppDateRangePickerDialog extends StatefulWidget {
  final DateTime firstDate;
  final DateTime lastDate;
  final DateTimeRange? initialDateRange;
  final String? helpText;
  final String? saveText;

  const _AppDateRangePickerDialog({
    required this.firstDate,
    required this.lastDate,
    this.initialDateRange,
    this.helpText,
    this.saveText,
  });

  @override
  State<_AppDateRangePickerDialog> createState() =>
      _AppDateRangePickerDialogState();
}

class _AppDateRangePickerDialogState extends State<_AppDateRangePickerDialog> {
  late final TextEditingController _startController;
  late final TextEditingController _endController;
  String? _startError;
  String? _endError;
  String? _rangeError;

  DateTime _clamp(DateTime dt) {
    final day = DateTime(dt.year, dt.month, dt.day);
    if (day.isBefore(widget.firstDate)) return widget.firstDate;
    if (day.isAfter(widget.lastDate)) return widget.lastDate;
    return day;
  }

  @override
  void initState() {
    super.initState();
    final today = _clamp(DateTime.now());
    final initialStart = widget.initialDateRange != null
        ? _clamp(widget.initialDateRange!.start)
        : today;
    final initialEnd = widget.initialDateRange != null
        ? _clamp(widget.initialDateRange!.end)
        : today;
    final safeStart = initialStart.isAfter(initialEnd) ? initialEnd : initialStart;

    _startController = TextEditingController(
      text: AppDateRangePicker.formatIso(safeStart),
    );
    _endController = TextEditingController(
      text: AppDateRangePicker.formatIso(initialEnd),
    );
  }

  @override
  void dispose() {
    _startController.dispose();
    _endController.dispose();
    super.dispose();
  }

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  DateTimeRange? _validate({bool updateState = true}) {
    final isAr = _isArabic;
    final startRaw = _startController.text;
    final endRaw = _endController.text;

    final start = AppDateRangePicker.parseDateInput(startRaw);
    final end = AppDateRangePicker.parseDateInput(endRaw);

    String? startErr;
    String? endErr;
    String? rangeErr;

    if (start == null) {
      startErr = isAr
          ? 'صيغة غير صحيحة (مثال: 2026-11-01 أو 01/11/2026)'
          : 'Invalid date (e.g. 2026-11-01 or 01/11/2026)';
    } else if (start.isBefore(widget.firstDate) || start.isAfter(widget.lastDate)) {
      startErr = isAr
          ? 'يجب أن يكون بين ${AppDateRangePicker.formatIso(widget.firstDate)} و ${AppDateRangePicker.formatIso(widget.lastDate)}'
          : 'Must be between ${AppDateRangePicker.formatIso(widget.firstDate)} and ${AppDateRangePicker.formatIso(widget.lastDate)}';
    }

    if (end == null) {
      endErr = isAr
          ? 'صيغة غير صحيحة (مثال: 2026-12-01 أو 01/12/2026)'
          : 'Invalid date (e.g. 2026-12-01 or 01/12/2026)';
    } else if (end.isBefore(widget.firstDate) || end.isAfter(widget.lastDate)) {
      endErr = isAr
          ? 'يجب أن يكون بين ${AppDateRangePicker.formatIso(widget.firstDate)} و ${AppDateRangePicker.formatIso(widget.lastDate)}'
          : 'Must be between ${AppDateRangePicker.formatIso(widget.firstDate)} and ${AppDateRangePicker.formatIso(widget.lastDate)}';
    }

    if (startErr == null && endErr == null && start!.isAfter(end!)) {
      rangeErr = isAr
          ? 'تاريخ البدء يجب أن يكون قبل أو يساوي تاريخ الانتهاء'
          : 'Start date must be on or before end date';
    }

    if (updateState) {
      setState(() {
        _startError = startErr;
        _endError = endErr;
        _rangeError = rangeErr;
      });
    }

    if (startErr != null || endErr != null || rangeErr != null) {
      return null;
    }
    return DateTimeRange(start: start!, end: end!);
  }

  void _applyRange(DateTime start, DateTime end) {
    final s = _clamp(start);
    final e = _clamp(end);
    final safeStart = s.isAfter(e) ? e : s;
    setState(() {
      _startController.text = AppDateRangePicker.formatIso(safeStart);
      _endController.text = AppDateRangePicker.formatIso(e);
      _startError = null;
      _endError = null;
      _rangeError = null;
    });
  }

  Future<void> _pickSingleDate({required bool isStart}) async {
    final parsed = AppDateRangePicker.parseDateInput(
      isStart ? _startController.text : _endController.text,
    );
    final initial = _clamp(parsed ?? DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: widget.firstDate,
      lastDate: widget.lastDate,
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      builder: AppDialogStyles.adaptivePickerTheme,
    );
    if (picked == null || !mounted) return;
    final currentStart =
        AppDateRangePicker.parseDateInput(_startController.text);
    final currentEnd = AppDateRangePicker.parseDateInput(_endController.text);

    setState(() {
      if (isStart) {
        _startController.text = AppDateRangePicker.formatIso(picked);
        if (currentEnd != null && picked.isAfter(currentEnd)) {
          _endController.text = AppDateRangePicker.formatIso(picked);
        }
      } else {
        _endController.text = AppDateRangePicker.formatIso(picked);
        if (currentStart != null && picked.isBefore(currentStart)) {
          _startController.text = AppDateRangePicker.formatIso(picked);
        }
      }
      _startError = null;
      _endError = null;
      _rangeError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAr = _isArabic;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppColors.primary : const Color(0xFF92400E);
    final today = _clamp(DateTime.now());

    final parsedStart = AppDateRangePicker.parseDateInput(_startController.text);
    final parsedEnd = AppDateRangePicker.parseDateInput(_endController.text);
    final int? selectedDays = (parsedStart != null &&
            parsedEnd != null &&
            !parsedStart.isAfter(parsedEnd))
        ? parsedEnd.difference(parsedStart).inDays + 1
        : null;

    final presets = <({String label, DateTime start, DateTime end})>[
      (
        label: isAr ? 'اليوم' : 'Today',
        start: today,
        end: today,
      ),
      (
        label: isAr ? 'آخر 7 أيام' : 'Last 7 days',
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      (
        label: isAr ? 'آخر 30 يوم' : 'Last 30 days',
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      (
        label: isAr ? 'هذا الشهر' : 'This month',
        start: DateTime(today.year, today.month, 1),
        end: today,
      ),
    ];

    Widget buildDateField({
      required String label,
      required TextEditingController controller,
      required String? errorText,
      required VoidCallback onPickCalendar,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppFieldLabel(label: label),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.datetime,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
              decoration: AppDialogStyles.inputDecoration(
                context,
                hintText: 'YYYY-MM-DD',
                icon: LucideIcons.calendar,
                suffixIcon: IconButton(
                  tooltip: isAr ? 'اختر من التقويم' : 'Pick from calendar',
                  icon: Icon(
                    LucideIcons.calendarDays,
                    size: 18,
                    color: accent,
                  ),
                  onPressed: onPickCalendar,
                ),
              ).copyWith(
                errorText: errorText,
                errorMaxLines: 2,
              ),
              onChanged: (_) {
                if (_startError != null ||
                    _endError != null ||
                    _rangeError != null) {
                  _validate();
                } else {
                  setState(() {});
                }
              },
            ),
          ),
        ],
      );
    }

    return AppDialog(
      maxWidth: 460,
      header: AppDialogHeader(
        icon: LucideIcons.calendarRange,
        title: widget.helpText ??
            (isAr ? 'اختر الفترة الزمنية' : 'Select date range'),
        subtitle: isAr
            ? 'اختر من التقويم أو اكتب التاريخ بصيغة YYYY-MM-DD'
            : 'Pick from calendar or type YYYY-MM-DD',
        onClose: () => Navigator.of(context).pop(),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in presets)
                Builder(
                  builder: (context) {
                    final clampedStart = _clamp(p.start);
                    final clampedEnd = _clamp(p.end);
                    final isSelected = parsedStart != null &&
                        parsedEnd != null &&
                        parsedStart == clampedStart &&
                        parsedEnd == clampedEnd;
                    return ChoiceChip(
                      label: Text(
                        p.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              isSelected ? FontWeight.w700 : FontWeight.w500,
                        ),
                      ),
                      selected: isSelected,
                      selectedColor:
                          AppColors.primary.withValues(alpha: isDark ? 0.24 : 0.22),
                      onSelected: (_) => _applyRange(p.start, p.end),
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_rangeError != null)
            AppDialogErrorBanner(
              message: _rangeError!,
              margin: const EdgeInsets.only(bottom: 14),
            ),
          buildDateField(
            label: isAr ? 'تاريخ البدء' : 'Start date',
            controller: _startController,
            errorText: _startError,
            onPickCalendar: () => _pickSingleDate(isStart: true),
          ),
          const SizedBox(height: 14),
          buildDateField(
            label: isAr ? 'تاريخ الانتهاء' : 'End date',
            controller: _endController,
            errorText: _endError,
            onPickCalendar: () => _pickSingleDate(isStart: false),
          ),
          if (selectedDays != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.clock, size: 15, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isAr
                          ? 'المدة المحددة: $selectedDays ${selectedDays == 1 ? 'يوم' : 'أيام'}'
                          : 'Selected span: $selectedDays ${selectedDays == 1 ? 'day' : 'days'}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: accent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      footer: AppDialogFooter(
        cancelLabel: isAr ? 'إلغاء' : 'Cancel',
        onCancel: () => Navigator.of(context).pop(),
        confirmLabel: widget.saveText ?? (isAr ? 'حفظ' : 'Save'),
        confirmIcon: LucideIcons.check,
        onConfirm: () {
          final valid = _validate();
          if (valid != null) {
            Navigator.of(context).pop(valid);
          }
        },
      ),
    );
  }
}

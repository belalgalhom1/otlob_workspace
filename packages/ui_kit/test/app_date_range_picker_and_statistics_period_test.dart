import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';

class _ArMaterialLocalizationsDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _ArMaterialLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<MaterialLocalizations> load(Locale locale) async =>
      const DefaultMaterialLocalizations();

  @override
  bool shouldReload(_ArMaterialLocalizationsDelegate old) => false;
}

class _ArCupertinoLocalizationsDelegate
    extends LocalizationsDelegate<CupertinoLocalizations> {
  const _ArCupertinoLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => locale.languageCode == 'ar';

  @override
  Future<CupertinoLocalizations> load(Locale locale) async =>
      const DefaultCupertinoLocalizations();

  @override
  bool shouldReload(_ArCupertinoLocalizationsDelegate old) => false;
}

void main() {
  group('AppDateRangePicker.parseDateInput', () {
    test('accepts YYYY-MM-DD, YYYY/M/D, DD/MM/YYYY, and Arabic-Indic digits', () {
      expect(
        AppDateRangePicker.parseDateInput('2026-11-01'),
        DateTime(2026, 11, 1),
      );
      expect(
        AppDateRangePicker.parseDateInput('2026/11/1'),
        DateTime(2026, 11, 1),
      );
      expect(
        AppDateRangePicker.parseDateInput('1/11/2026'),
        DateTime(2026, 11, 1),
      );
      expect(
        AppDateRangePicker.parseDateInput('01-11-2026'),
        DateTime(2026, 11, 1),
      );
      // Arabic-Indic digits + hidden RTL mark (U+200F)
      expect(
        AppDateRangePicker.parseDateInput('٢٠٢٦\u200F/١١\u200F/١'),
        DateTime(2026, 11, 1),
      );
    });

    test('rejects invalid calendar dates and malformed strings', () {
      expect(AppDateRangePicker.parseDateInput(''), isNull);
      expect(AppDateRangePicker.parseDateInput('2026-02-30'), isNull);
      expect(AppDateRangePicker.parseDateInput('2026-13-01'), isNull);
      expect(AppDateRangePicker.parseDateInput('not-a-date'), isNull);
    });
  });

  group('StatisticsDateUtils.rangeForPresetPeriod', () {
    final anchor = DateTime(2026, 12, 1, 16, 11);

    test('DAILY returns Today only', () {
      final range = StatisticsDateUtils.rangeForPresetPeriod('DAILY', now: anchor);
      expect(range.start, DateTime(2026, 12, 1));
      expect(range.end, DateTime(2026, 12, 1));
    });

    test('WEEKLY returns last 7 days inclusive', () {
      final range = StatisticsDateUtils.rangeForPresetPeriod('WEEKLY', now: anchor);
      expect(range.start, DateTime(2026, 11, 25));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.end.difference(range.start).inDays + 1, 7);
    });

    test('MONTHLY returns last 30 days inclusive', () {
      final range = StatisticsDateUtils.rangeForPresetPeriod('MONTHLY', now: anchor);
      expect(range.start, DateTime(2026, 11, 2));
      expect(range.end, DateTime(2026, 12, 1));
      expect(range.end.difference(range.start).inDays + 1, 30);
    });
  });

  testWidgets(
    'AppDateRangePicker in Arabic RTL accepts 2026/11/1 in Start Date without format error',
    (tester) async {
      DateTimeRange? pickedResult;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('en'), Locale('ar')],
          localizationsDelegates: const [
            _ArMaterialLocalizationsDelegate(),
            _ArCupertinoLocalizationsDelegate(),
            DefaultWidgetsLocalizations.delegate,
          ],
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (context) => Scaffold(
                    body: Center(
                      child: ElevatedButton(
                        onPressed: () async {
                          pickedResult = await AppDateRangePicker.show(
                            context: context,
                            firstDate: DateTime(2024, 1, 1),
                            lastDate: DateTime(2026, 12, 1),
                            initialDateRange: DateTimeRange(
                              start: DateTime(2026, 12, 1),
                              end: DateTime(2026, 12, 1),
                            ),
                          );
                        },
                        child: const Text('Open Picker'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      // Type "2026/11/1" directly into Start Date (the exact input from the bug screenshot).
      final fields = find.byType(TextField);
      expect(fields, findsNWidgets(2));
      await tester.enterText(fields.first, '2026/11/1');
      await tester.pumpAndSettle();

      // Tap Save ("حفظ").
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(pickedResult, isNotNull);
      expect(pickedResult!.start, DateTime(2026, 11, 1));
      expect(pickedResult!.end, DateTime(2026, 12, 1));
    },
  );

  testWidgets(
    'StatisticsScreen passes exact Today / Weekly / Monthly from & to bounds to fetch',
    (tester) async {
      final calls = <({String period, DateTime? from, DateTime? to})>[];

      await tester.pumpWidget(
        MaterialApp(
          home: StatisticsScreen(
            config: StatisticsConfig(
              titleAr: 'إحصائيات المنصة',
              titleEn: 'Platform Statistics',
              chartTitleAr: 'اتجاه الأرباح',
              chartTitleEn: 'Revenue Trend',
              tooltipSuffix: 'EGP',
              filenamePrefix: 'platform_stats',
              fetch: (period, {from, to}) async {
                calls.add((period: period, from: from, to: to));
                return const [];
              },
              amount: (_) => 0,
              summary: [
                StatisticSummaryItem(
                  labelAr: 'الطلبات',
                  labelEn: 'Orders',
                  icon: LucideIcons.shoppingBag,
                  value: (_) => '0',
                ),
              ],
              exportColumns: const [],
              rowDetails: (_) => const [],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      // Default tab: Today -> [today, today]
      expect(calls.length, 1);
      expect(calls.last.period, 'DAILY');
      expect(calls.last.from, today);
      expect(calls.last.to, today);

      // Tap Weekly -> [today - 6d, today]
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      expect(calls.length, 2);
      expect(calls.last.period, 'DAILY');
      expect(calls.last.from, today.subtract(const Duration(days: 6)));
      expect(calls.last.to, today);

      // Tap Monthly -> [today - 29d, today]
      await tester.tap(find.text('Monthly'));
      await tester.pumpAndSettle();
      expect(calls.length, 3);
      expect(calls.last.period, 'DAILY');
      expect(calls.last.from, today.subtract(const Duration(days: 29)));
      expect(calls.last.to, today);
    },
  );
}

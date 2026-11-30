import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/core/l10n/app_strings.dart';
import 'package:otlob_customer/features/home/presentation/widgets/home_design_tokens.dart';
import 'package:otlob_customer/features/home/presentation/widgets/offers_auto_scroller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAssetLoader extends AssetLoader {
  const _TestAssetLoader();

  @override
  Future<Map<String, dynamic>?> load(String path, Locale locale) async {
    final code = locale.languageCode;
    final p1 = '../../packages/core/assets/translations/$code.json';
    final p2 = 'packages/core/assets/translations/$code.json';
    final file = File(File(p1).existsSync() ? p1 : p2);
    if (!file.existsSync()) return {};
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  test('formatOfferCountdown formats HH:MM:SS and multi-day durations cleanly', () {
    expect(
      formatOfferCountdown(
        const Duration(hours: 2, minutes: 14, seconds: 35),
        isAr: true,
      ),
      '02:14:35',
    );
    expect(
      formatOfferCountdown(
        const Duration(minutes: 45, seconds: 5),
        isAr: false,
      ),
      '00:45:05',
    );
    expect(
      formatOfferCountdown(
        const Duration(days: 2, hours: 4, minutes: 15, seconds: 30),
        isAr: true,
      ),
      '2ي 04:15:30',
    );
    expect(
      formatOfferCountdown(
        const Duration(days: 2, hours: 4, minutes: 15, seconds: 30),
        isAr: false,
      ),
      '2d 04:15:30',
    );
    expect(formatOfferCountdown(Duration.zero, isAr: true), '00:00:00');
    expect(
      formatOfferCountdown(const Duration(seconds: -10), isAr: false),
      '00:00:00',
    );
  });

  testWidgets(
    'OfferCountdownBadge ticks live every second and transitions cleanly to ended state',
    (tester) async {
      var fakeNow = DateTime.utc(2026, 11, 30, 12, 0, 0);
      final endDate = DateTime.utc(2026, 11, 30, 12, 0, 2);

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ar'), Locale('en')],
          path: 'unused',
          assetLoader: const _TestAssetLoader(),
          startLocale: const Locale('ar'),
          fallbackLocale: const Locale('ar'),
          useOnlyLangCode: true,
          child: Builder(
            builder: (context) => MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              theme: ThemeData.dark(),
              home: Scaffold(
                body: Builder(
                  builder: (innerCtx) => OfferCountdownBadge(
                    endDate: endDate,
                    palette: HomePalette.dark,
                    s: AppStrings.of(innerCtx),
                    nowBuilder: () => fakeNow,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(find.text('ينتهي خلال'), findsOneWidget);
      expect(find.text('00:00:02'), findsOneWidget);

      // Advance 1 second -> ticks live to 00:00:01
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:00:01'), findsOneWidget);

      // Advance another second -> transitions to ended state
      fakeNow = fakeNow.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('انتهى العرض'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OffersAutoScroller places live countdown strictly below product name and completely away from product image with zero overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final end1 = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 3, minutes: 20, seconds: 15))
          .toIso8601String();

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ar'), Locale('en')],
          path: 'unused',
          assetLoader: const _TestAssetLoader(),
          startLocale: const Locale('ar'),
          fallbackLocale: const Locale('ar'),
          useOnlyLangCode: true,
          child: Builder(
            builder: (context) => MaterialApp(
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
              theme: ThemeData.dark(),
              home: MediaQuery(
                data: const MediaQueryData(
                  size: Size(360, 800),
                  textScaler: TextScaler.linear(1.3),
                ),
                child: Scaffold(
                  body: Padding(
                    padding: const EdgeInsets.all(14),
                    child: SizedBox(
                      height: 112,
                      child: Builder(
                        builder: (innerCtx) => OffersAutoScroller(
                          isDark: true,
                          s: AppStrings.of(innerCtx),
                          allVendors: const [
                            {'id': 'v1', 'rating': 4.8},
                          ],
                          offers: [
                            {
                              'id': 'o-timed',
                              'vendorId': 'v1',
                              'productId': 'p1',
                              'originalPrice': 150,
                              'offerPrice': 105,
                              'productName': 'Double Cheese Burger',
                              'productNameAr': 'دبل تشيز برجر',
                              'vendorStoreName': 'Burger King',
                              'vendorStoreNameAr': 'برجر كينج',
                              'productImageUrl': '',
                              'endDate': end1,
                            },
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('offer_countdown_o-timed')), findsOneWidget);
      expect(find.text('ينتهي خلال'), findsOneWidget);

      final imageRect = tester.getRect(
        find.byKey(const ValueKey('offer_product_image_o-timed')),
      );
      final titleRect = tester.getRect(
        find.byKey(const ValueKey('offer_product_title_o-timed')),
      );
      final countdownRect = tester.getRect(
        find.byKey(const ValueKey('offer_countdown_o-timed')),
      );

      // Strictly below the product name
      expect(countdownRect.top, greaterThanOrEqualTo(titleRect.bottom - 1.0));
      // Completely outside / non-overlapping with the product image
      expect(countdownRect.overlaps(imageRect), isFalse);
    },
  );
}

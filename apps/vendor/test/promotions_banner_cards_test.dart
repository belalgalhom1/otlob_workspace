import 'dart:typed_data';

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/promotions/presentation/promotion_provider.dart';
import 'package:vendor/features/promotions/presentation/promotions_screen.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeSharedAuthRepo extends Fake implements SharedAuthRepository {
  @override
  Future<String?> getUserRole() async => 'SUPER_ADMIN';

  @override
  Future<List<Map<String, dynamic>>> getVendorMemberships() async => [];
}

class _StubPromotionNotifier extends PromotionNotifier {
  final List<dynamic> items;

  _StubPromotionNotifier(this.items);

  @override
  AsyncValue<List<dynamic>> build() => AsyncValue.data(items);

  @override
  Future<void> fetchPromotions() async {
    state = AsyncValue.data(items);
  }
}

final List<Map<String, dynamic>> _sampleBannerItems = [
  {
    '_isOffer': false,
    'id': 'promo-1',
    'type': 'BANNER',
    'title': 'Collect Points & Redeem',
    'titleAr': 'اجمع نقاطك واستردها',
    'description': 'Fast delivery right to your doorstep',
    'descriptionAr': 'توصيل سريع لحد باب بيتك',
    'imageUrl': '',
    'isActive': true,
    'vertical': null,
  },
  {
    '_isOffer': false,
    'id': 'promo-2',
    'type': 'VENDOR',
    'title': 'Top Burger Spot',
    'titleAr': 'أفضل مطعم برجر',
    'imageUrl': '',
    'isActive': true,
    'vendor': {'id': 'v-1', 'storeName': 'Grill House', 'storeNameAr': 'جريل هاوس'},
    'vertical': {'id': 'vert-1', 'name': 'Restaurants', 'nameAr': 'المطاعم'},
  },
  {
    '_isOffer': true,
    'id': 'offer-1',
    'isActive': true,
    'originalPrice': 100,
    'offerPrice': 75,
    'product': {
      'id': 'prod-1',
      'name': 'Soft Drinks Pack',
      'nameAr': 'باكدج مشروبات غازية',
      'imageUrl': '',
    },
    'variant': {'id': 'var-1', 'name': '6 Pack', 'nameAr': '6 عبوات'},
    'vendor': {'id': 'v-2', 'storeName': 'Super Market', 'storeNameAr': 'سوبر ماركت'},
    'showOnHome': true,
    'vertical': {'id': 'vert-2', 'name': 'Supermarkets', 'nameAr': 'السوبر ماركت'},
    'verticals': [
      {'id': 'vert-2', 'name': 'Supermarkets', 'nameAr': 'السوبر ماركت'},
      {'id': 'vert-3', 'name': 'Pharmacies', 'nameAr': 'الصيدليات'},
    ],
  },
];

Widget _buildPromotionsTestApp({
  required List<dynamic> items,
  Locale locale = const Locale('ar'),
  ThemeMode themeMode = ThemeMode.dark,
  double textScaleFactor = 1.0,
}) {
  return ProviderScope(
    overrides: [
      sharedAuthRepositoryProvider.overrideWithValue(_FakeSharedAuthRepo()),
      promotionProvider.overrideWith(() => _StubPromotionNotifier(items)),
    ],
    child: MaterialApp(
      locale: locale,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScaleFactor),
        ),
        child: child!,
      ),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(16),
          child: PromotionsScreen(),
        ),
      ),
    ),
  );
}

void main() {
  group('detectBannerLetterboxCrop', () {
    test('trims pure black and near-black JPEG letterbox bars cleanly', () {
      const w = 120;
      const h = 80;
      final bytes = Uint8List(w * h * 4);
      for (var y = 0; y < h; y++) {
        final isTopBar = y < 12;
        final isBottomBar = y >= h - 14;
        for (var x = 0; x < w; x++) {
          final off = (y * w + x) * 4;
          if (isTopBar) {
            // Pure black bar
            bytes[off] = 0;
            bytes[off + 1] = 0;
            bytes[off + 2] = 0;
            bytes[off + 3] = 255;
          } else if (isBottomBar) {
            // JPEG-compressed near-black bar
            bytes[off] = 16;
            bytes[off + 1] = 18;
            bytes[off + 2] = 20;
            bytes[off + 3] = 255;
          } else {
            // Colorful banner artwork
            bytes[off] = 30;
            bytes[off + 1] = 160;
            bytes[off + 2] = 225;
            bytes[off + 3] = 255;
          }
        }
      }

      final crop = detectBannerLetterboxCrop(
        rgbaBytes: bytes,
        width: w,
        height: h,
      );
      expect(crop, isNotNull);
      expect(crop!.left, 0.0);
      expect(crop.right, 1.0);
      expect(crop.top, closeTo(13 / h, 0.01));
      expect(crop.bottom, closeTo((h - 15) / h, 0.01));
    });

    test('preserves dark brown non-black banner background without trimming', () {
      const w = 100;
      const h = 60;
      final bytes = Uint8List(w * h * 4);
      for (var i = 0; i < w * h; i++) {
        bytes[i * 4] = 38;
        bytes[i * 4 + 1] = 31;
        bytes[i * 4 + 2] = 25;
        bytes[i * 4 + 3] = 255;
      }

      final crop = detectBannerLetterboxCrop(
        rgbaBytes: bytes,
        width: w,
        height: h,
      );
      expect(crop, isNull);
    });
  });

  group('resolveBannerTypeMeta', () {
    test('maps every backend promotion type and offer in AR and EN', () {
      final cases = <Map<String, dynamic>, (String, String)>{
        {'_isOffer': true}: ('بانر عرض خصم', 'Offer Banner'),
        {'_isOffer': false, 'type': 'BANNER'}: (
          'بانر ترويجي',
          'Promotion Banner',
        ),
        {'_isOffer': false, 'type': 'VENDOR'}: ('بانر متجر', 'Store Banner'),
        {'_isOffer': false, 'type': 'PRODUCT'}: ('بانر منتج', 'Product Banner'),
        {'_isOffer': false, 'type': 'EXTERNAL_LINK'}: (
          'بانر رابط خارجي',
          'Link Banner',
        ),
        {'_isOffer': false, 'type': 'POPUP'}: ('بانر منبثق', 'Popup Banner'),
        {'_isOffer': false, 'type': 'NOTIFICATION'}: (
          'إشعار ترويجي',
          'Notification Promo',
        ),
      };

      for (final entry in cases.entries) {
        final meta = resolveBannerTypeMeta(entry.key);
        expect(meta.label(isArabic: true), entry.value.$1);
        expect(meta.label(isArabic: false), entry.value.$2);
      }
    });
  });

  group('PromotionsScreen banner cards', () {
    testWidgets(
      'displays explicit banner type badges on every banner in Arabic dark mode (mobile 360px) with no overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _buildPromotionsTestApp(
            items: _sampleBannerItems,
            locale: const Locale('ar'),
            themeMode: ThemeMode.dark,
          ),
        );
        await tester.pumpAndSettle();

        final promo1TypeBadge = find.byKey(const ValueKey('banner_type_badge_promo-1'));
        final promo1StatusBadge = find.byKey(const ValueKey('banner_status_badge_promo-1'));
        final promo1ImageFrame = find.byKey(const ValueKey('banner_image_frame_promo-1'));

        expect(promo1TypeBadge, findsOneWidget);
        expect(promo1StatusBadge, findsOneWidget);
        expect(promo1ImageFrame, findsOneWidget);
        expect(find.byKey(const ValueKey('banner_type_badge_promo-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('banner_type_badge_offer-1')), findsOneWidget);

        // Badges must sit strictly above the banner artwork (zero overlap with image text)
        expect(
          tester.getBottomLeft(promo1TypeBadge).dy,
          lessThanOrEqualTo(tester.getTopLeft(promo1ImageFrame).dy),
        );
        expect(
          tester.getBottomLeft(promo1StatusBadge).dy,
          lessThanOrEqualTo(tester.getTopLeft(promo1ImageFrame).dy),
        );

        expect(find.text('بانر ترويجي'), findsOneWidget);
        expect(find.text('بانر متجر'), findsOneWidget);
        expect(find.text('بانر عرض خصم'), findsOneWidget);

        // Placement & discount details (offer-1 shows Home + Supermarkets + Pharmacies)
        expect(find.text('الصفحة الرئيسية'), findsNWidgets(2));
        expect(find.text('المطاعم'), findsOneWidget);
        expect(find.text('السوبر ماركت'), findsOneWidget);
        expect(find.text('الصيدليات'), findsOneWidget);
        expect(find.text('خصم 25%'), findsOneWidget);
        expect(find.text('75 ج.م'), findsOneWidget);

        // Filter to Offer Banners only
        await tester.tap(find.text('بانرات العروض'));
        await tester.pumpAndSettle();
        expect(find.text('بانر عرض خصم'), findsOneWidget);
        expect(find.text('بانر ترويجي'), findsNothing);
        expect(find.text('بانر متجر'), findsNothing);

        // Filter to Promotion Banners only
        await tester.tap(find.text('بانرات ترويجية'));
        await tester.pumpAndSettle();
        expect(find.text('بانر ترويجي'), findsOneWidget);
        expect(find.text('بانر متجر'), findsOneWidget);
        expect(find.text('بانر عرض خصم'), findsNothing);
      },
    );

    testWidgets(
      'displays explicit banner type badges in English light mode on desktop (1280px, 1.3x text scale) with no overflow',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          _buildPromotionsTestApp(
            items: _sampleBannerItems,
            locale: const Locale('en'),
            themeMode: ThemeMode.light,
            textScaleFactor: 1.3,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Promotion Banner'), findsOneWidget);
        expect(find.text('Store Banner'), findsOneWidget);
        expect(find.text('Offer Banner'), findsOneWidget);
        expect(find.text('Home Screen'), findsNWidgets(2));
        expect(find.text('Supermarkets'), findsOneWidget);
        expect(find.text('Pharmacies'), findsOneWidget);
        expect(find.text('25% OFF'), findsOneWidget);
        expect(find.text('75 EGP'), findsOneWidget);
        expect(find.text('100 EGP'), findsOneWidget);
      },
    );
  });
}

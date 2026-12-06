import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/core/providers/platform_settings_provider.dart';
import 'package:otlob_customer/features/auth/presentation/providers/auth_controller.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/home/presentation/pages/all_vendors_screen.dart';
import 'package:otlob_customer/features/home/presentation/providers/favorites_provider.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_controller.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_state.dart';
import 'package:otlob_customer/features/home/presentation/widgets/offers_auto_scroller.dart';
import 'package:otlob_customer/features/home/presentation/widgets/vendor_card.dart';
import 'package:otlob_customer/features/home/presentation/widgets/vendor_card_helpers.dart';
import 'package:otlob_customer/features/home/presentation/widgets/vertical_offer_banners.dart';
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

class _TestHomeController extends HomeController {
  final HomeData data;
  _TestHomeController(this.data);

  @override
  Future<HomeData> build() async => data;
}

class _TestAuthController extends AuthController {
  @override
  AuthStatus build() => AuthStatus.authenticated;
}

class _TestCart extends Cart {
  @override
  CartState build() => const CartState(vendorBaskets: {});
}

class _TestFavorites extends Favorites {
  @override
  Set<String> build() => const {'v1'};
}

HomeData _sampleData({
  List<Map<String, dynamic>> promotions = const [],
  List<Map<String, dynamic>> offers = const [],
}) {
  return HomeData(
    categories: const [
      {'id': 'all', 'name': 'All', 'nameAr': 'الكل', 'type': 'all'},
      {
        'id': 'vert-restaurants',
        'name': 'Restaurants',
        'nameAr': 'مطاعم',
        'type': 'restaurants',
      },
      {
        'id': 'vert-grocery',
        'name': 'Supermarkets',
        'nameAr': 'سوبرماركت',
        'type': 'grocery',
      },
    ],
    products: const [
      {
        'id': 'v1',
        'name': 'Burger King',
        'nameAr': 'برجر كينج',
        'type': 'restaurants',
        'status': 'OPEN',
        'rating': 4.5,
        'ratingCount': 12,
        'distanceKm': 0.8,
        'deliveryTime': '16-26 دقيقة',
        'deliveryTimeEn': '16-26 mins',
        'vendor': 'Burgers & Fries',
        'vendorAr': 'برجر وبطاطس مقرمشة',
        'tag': 'Top Rated',
        'image': '',
        'logo': '',
      },
      {
        'id': 'v2',
        'name': 'B Laban',
        'nameAr': 'بلبن',
        'type': 'restaurants',
        'status': 'OPEN',
        'rating': 4.8,
        'ratingCount': 25,
        'distanceKm': 2.4,
        'deliveryTime': '20-30 دقيقة',
        'deliveryTimeEn': '20-30 mins',
        'vendor': 'Desserts',
        'vendorAr': 'حلويات شرقية',
        'tag': 'Open',
        'image': '',
        'logo': '',
      },
      {
        'id': 'v3',
        'name': 'Koshary El Tahrir',
        'nameAr': 'كشري التحرير',
        'type': 'restaurants',
        'status': 'CLOSED',
        'rating': 4.2,
        'ratingCount': 9,
        'distanceKm': 1.5,
        'deliveryTime': '15-25 دقيقة',
        'deliveryTimeEn': '15-25 mins',
        'image': '',
        'logo': '',
      },
    ],
    promotions: promotions,
    offers: offers,
    activeOrder: null,
  );
}

Widget _buildTestApp(HomeData data, {Locale locale = const Locale('ar')}) {
  return ProviderScope(
    overrides: [
      homeControllerProvider.overrideWith(() => _TestHomeController(data)),
      platformSettingsProvider.overrideWith(
        (ref) async => PlatformSettingsData(
          baseDeliveryFee: 15,
          pricePerKm: 3,
          minDeliveryFee: 15,
        ),
      ),
      authControllerProvider.overrideWith(_TestAuthController.new),
      cartProvider.overrideWith(_TestCart.new),
      favoritesProvider.overrideWith(_TestFavorites.new),
    ],
    child: EasyLocalization(
      supportedLocales: const [Locale('ar'), Locale('en')],
      path: 'unused',
      assetLoader: const _TestAssetLoader(),
      startLocale: locale,
      fallbackLocale: const Locale('ar'),
      useOnlyLangCode: true,
      child: Builder(
        builder: (context) => MaterialApp(
          locale: context.locale,
          supportedLocales: context.supportedLocales,
          localizationsDelegates: context.localizationDelegates,
          theme: ThemeData.dark(),
          home: const AllVendorsScreen(type: 'restaurants'),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets(
    'renders business-type-specific offer banners (OfferDealCard + countdown) and compact store rows in Arabic RTL at 360px without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final endsSoon = DateTime.now()
          .toUtc()
          .add(const Duration(hours: 2, minutes: 15))
          .toIso8601String();

      final data = _sampleData(
        offers: [
          {
            'id': 'o-home',
            'vendorId': 'v1',
            'productId': 'prod-home',
            'productName': 'Home Only Meal',
            'productNameAr': 'وجبة الرئيسية فقط',
            'vendorStoreName': 'Burger King',
            'vendorStoreNameAr': 'برجر كينج',
            'originalPrice': 200,
            'offerPrice': 150,
            'verticalId': null,
            'verticalSlug': null,
          },
          {
            'id': 'o-rest',
            'vendorId': 'v1',
            'productId': 'prod-rest',
            'productName': 'Double Whopper Meal',
            'productNameAr': 'وجبة دبل وبر',
            'vendorStoreName': 'Burger King',
            'vendorStoreNameAr': 'برجر كينج',
            'originalPrice': 200,
            'offerPrice': 130,
            'endDate': endsSoon,
            'verticalId': 'vert-restaurants',
            'verticalSlug': 'restaurants',
          },
          {
            'id': 'o-grocery',
            'vendorId': 'v2',
            'productId': 'prod-groc',
            'productName': 'Grocery Pack',
            'productNameAr': 'باقة السوبرماركت',
            'vendorStoreName': 'B Laban',
            'vendorStoreNameAr': 'بلبن',
            'originalPrice': 100,
            'offerPrice': 80,
            'verticalId': 'vert-grocery',
            'verticalSlug': 'grocery',
          },
        ],
      );

      await tester.pumpWidget(_buildTestApp(data, locale: const Locale('ar')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      // Business-type offer banner renders with the exact Home Hot Deals details,
      // while Home-only & Grocery offers are excluded.
      expect(find.byType(VerticalOfferBanners), findsOneWidget);
      expect(find.byType(OfferDealCard), findsOneWidget);
      expect(find.byType(OfferCountdownBadge), findsOneWidget);
      expect(find.text('وجبة دبل وبر'), findsOneWidget);
      expect(find.text('-35%'), findsOneWidget);
      expect(find.text('اطلب'), findsOneWidget);
      expect(find.text('وجبة الرئيسية فقط'), findsNothing);
      expect(find.text('باقة السوبرماركت'), findsNothing);

      // Offer banner card matches the ~2.74:1 promotion banner proportion
      // (~120dp height on a 360dp screen, up to ~139-146dp on wider phones).
      final bannerCardSize = tester.getSize(find.byType(OfferDealCard));
      expect(bannerCardSize.height, closeTo(328 / 2.74, 1.5));
      expect(bannerCardSize.height, greaterThanOrEqualTo(118));
      expect(bannerCardSize.height, lessThanOrEqualTo(146));

      // Compact horizontal VendorCard rows render cleanly with Arabic names
      // and omit vendor descriptions.
      final cardFinder = find.byType(VendorCard);
      expect(cardFinder, findsAtLeastNWidgets(2));
      expect(find.text('برجر كينج'), findsAtLeastNWidgets(1));
      expect(find.text('بلبن'), findsAtLeastNWidgets(1));
      expect(find.text('برجر وبطاطس مقرمشة'), findsNothing);
      expect(find.text('حلويات شرقية'), findsNothing);

      // Each store card takes a compact horizontal slice (< 140px tall).
      final firstCardSize = tester.getSize(cardFinder.first);
      expect(firstCardSize.height, lessThan(140));

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hides VerticalOfferBanners when no offers target the business type and renders cleanly in English LTR',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final data = _sampleData(
        offers: const [
          {
            'id': 'o-home',
            'vendorId': 'v1',
            'productId': 'prod-home',
            'productName': 'Home Only Offer',
            'vendorStoreName': 'Burger King',
            'originalPrice': 120,
            'offerPrice': 90,
            'verticalId': null,
            'verticalSlug': null,
          },
        ],
      );

      await tester.pumpWidget(_buildTestApp(data, locale: const Locale('en')));
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.byType(VerticalOfferBanners), findsNothing);
      expect(find.byType(OfferDealCard), findsNothing);
      expect(find.byType(VendorCard), findsAtLeastNWidgets(2));
      expect(find.text('Burger King'), findsAtLeastNWidgets(1));
      expect(find.text('Open'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'offerMatchesHome and offerMatchesVertical support multi-place offers (Home + multiple verticals) and legacy payloads',
    () {
      const multiPlaceOffer = <String, dynamic>{
        'id': 'o-multi',
        'showOnHome': true,
        'verticalIds': ['vert-restaurants', 'vert-pharmacy'],
        'verticalSlugs': ['restaurants', 'pharmacy'],
        'verticalId': 'vert-restaurants',
        'verticalSlug': 'restaurants',
      };
      const verticalOnlyOffer = <String, dynamic>{
        'id': 'o-vert-only',
        'showOnHome': false,
        'verticalIds': ['vert-restaurants', 'vert-grocery'],
        'verticalSlugs': ['restaurants', 'grocery'],
      };
      const legacyHomeOffer = <String, dynamic>{
        'id': 'o-legacy-home',
        'verticalId': null,
      };

      expect(offerMatchesHome(multiPlaceOffer), isTrue);
      expect(offerMatchesHome(verticalOnlyOffer), isFalse);
      expect(offerMatchesHome(legacyHomeOffer), isTrue);

      expect(
        offerMatchesVertical(
          multiPlaceOffer,
          type: 'restaurants',
          currentVerticalId: 'vert-restaurants',
        ),
        isTrue,
      );
      expect(
        offerMatchesVertical(
          multiPlaceOffer,
          type: 'pharmacy',
          currentVerticalId: 'vert-pharmacy',
        ),
        isTrue,
      );
      expect(
        offerMatchesVertical(
          multiPlaceOffer,
          type: 'grocery',
          currentVerticalId: 'vert-grocery',
        ),
        isFalse,
      );
      expect(
        offerMatchesVertical(
          verticalOnlyOffer,
          type: 'all',
          currentVerticalId: null,
        ),
        isFalse,
      );
      expect(
        offerMatchesVertical(
          verticalOnlyOffer,
          type: 'grocery',
          currentVerticalId: 'vert-grocery',
        ),
        isTrue,
      );
    },
  );

  test(
    'vendor card helpers prioritize logo over coverImage, compute delivery price, and filter duplicate descriptions',
    () {
      expect(
        resolveVendorLogoUrl({
          'logo': '/media/vendors/logos/brand.png',
          'coverImage': '/media/vendors/covers/wide.jpg',
          'image': '/media/vendors/covers/wide.jpg',
        }),
        '/media/vendors/logos/brand.png',
      );
      expect(
        resolveVendorLogoUrl({
          'logo': '',
          'coverImage': '/media/vendors/covers/wide.jpg',
          'image': '/media/vendors/covers/wide.jpg',
        }),
        '',
      );

      // Backend numeric deliveryFeeAmount takes top precedence
      expect(
        resolveVendorDeliveryFeeAmount(
          {'deliveryFeeAmount': 22, 'distanceKm': 1.0},
          settings: PlatformSettingsData(baseDeliveryFee: 15, pricePerKm: 3),
        ),
        22.0,
      );

      // Falls back to platform settings + distanceKm when backend amount is absent
      expect(
        resolveVendorDeliveryFeeAmount(
          {'distanceKm': 2.0},
          settings: PlatformSettingsData(baseDeliveryFee: 15, pricePerKm: 3),
        ),
        21.0,
      );

      expect(formatVendorDeliveryPrice(20, isAr: true), 'التوصيل 20 ج.م');
      expect(formatVendorDeliveryPrice(20, isAr: false), 'Delivery 20 EGP');
      expect(formatVendorDeliveryPrice(20, isAr: true, compact: true), '20 ج.م');
      expect(formatVendorDeliveryPrice(0, isAr: true), 'توصيل مجاني');
      expect(formatVendorDeliveryPrice(0, isAr: false), 'Free delivery');

      expect(isRedundantVendorDescription('صيدلية الألفي', '💊 صيدلية الألفي'), isTrue);
      expect(isRedundantVendorDescription('برجر كينج', 'برجر وبطاطس مقرمشة'), isFalse);
    },
  );

  testWidgets(
    'VendorCard renders square logo, delivery price badge, and suppresses duplicate descriptions without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const vendor = {
        'id': 'v-alfy',
        'name': 'Al Alfy Pharmacy',
        'nameAr': 'صيدلية الألفي',
        'status': 'OPEN',
        'rating': 4.5,
        'ratingCount': 2,
        'distanceKm': 0.2,
        'deliveryTime': '16-26 دقيقة',
        'deliveryTimeEn': '16-26 mins',
        'deliveryFeeAmount': 20,
        'vendor': 'Al Alfy Pharmacy',
        'vendorAr': '💊 صيدلية الألفي',
        'logo': '',
        'coverImage': '',
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            platformSettingsProvider.overrideWith(
              (ref) async => PlatformSettingsData(),
            ),
            authControllerProvider.overrideWith(_TestAuthController.new),
            favoritesProvider.overrideWith(_TestFavorites.new),
          ],
          child: EasyLocalization(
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
                home: const Scaffold(
                  body: Padding(
                    padding: EdgeInsets.all(14),
                    child: VendorCard(vendor: vendor),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 250));

      // Square 72x72 logo on VendorCard
      final rowLogoSize = tester.getSize(
        find.byKey(const ValueKey('vendor_card_logo_v-alfy')),
      );
      expect(rowLogoSize.width, 72.0);
      expect(rowLogoSize.height, 72.0);

      // Delivery price displayed on VendorCard, duplicate description suppressed
      expect(find.byKey(const ValueKey('vendor_card_delivery_v-alfy')), findsOneWidget);
      expect(find.text('التوصيل 20 ج.م'), findsOneWidget);
      expect(find.text('💊 صيدلية الألفي'), findsNothing);

      expect(tester.takeException(), isNull);
    },
  );
}

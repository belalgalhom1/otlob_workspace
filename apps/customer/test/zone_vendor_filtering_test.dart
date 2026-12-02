import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart' hide InboxCountsState, inboxCountsProvider;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/core/providers/app_settings_provider.dart';
import 'package:otlob_customer/core/providers/platform_settings_provider.dart';
import 'package:otlob_customer/features/auth/presentation/providers/auth_controller.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/chat/presentation/providers/inbox_counts_provider.dart';
import 'package:otlob_customer/features/home/presentation/pages/home_screen.dart';
import 'package:otlob_customer/features/home/presentation/providers/customer_location_provider.dart';
import 'package:otlob_customer/features/home/presentation/providers/favorites_provider.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_controller.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_state.dart';
import 'package:otlob_customer/features/home/presentation/providers/quick_reorder_provider.dart';
import 'package:otlob_customer/features/profile/presentation/providers/coin_history_provider.dart';
import 'package:otlob_customer/features/profile/presentation/providers/delivery_address_provider.dart';
import 'package:otlob_customer/features/profile/presentation/providers/profile_controller.dart';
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

class _FakeVerticalsRepo extends Fake implements SharedVerticalsRepository {
  @override
  Future<List<dynamic>> getActiveVerticals() async => [
        {'id': 'vert-1', 'name': 'Restaurants', 'nameAr': 'مطاعم', 'slug': 'restaurant'},
      ];
}

class _FakeVendorsRepo extends Fake implements CustomerVendorsRepository {
  num? lastLimit;
  num? lastLat;
  num? lastLng;
  final List<Map<String, dynamic>> responseVendors;

  _FakeVendorsRepo(this.responseVendors);

  @override
  Future<dynamic> getVendors({
    String? status,
    String? verticalId,
    String? search,
    num limit = 20,
    num page = 1,
    num? lat,
    num? lng,
    String? zoneId,
    String? sortBy,
    String? sortOrder,
  }) async {
    lastLimit = limit;
    lastLat = lat;
    lastLng = lng;
    return {'vendors': responseVendors};
  }
}

class _FakePromotionsRepo extends Fake implements CustomerPromotionsRepository {
  final List<Map<String, dynamic>> promos;
  _FakePromotionsRepo(this.promos);

  @override
  Future<dynamic> getPromotions({String? verticalId, String? verticalSlug}) async =>
      promos;
}

class _FakeOffersRepo extends Fake implements CustomerOffersRepository {
  final List<Map<String, dynamic>> offers;
  _FakeOffersRepo(this.offers);

  @override
  Future<dynamic> getOffers({String? verticalId, String? verticalSlug}) async =>
      offers;
}

class _FakeAuthController extends AuthController {
  @override
  AuthStatus build() => AuthStatus.authenticated;
}

class _FakeAppSettings extends AppSettings {
  final String languageCode;
  _FakeAppSettings(this.languageCode);

  @override
  AppSettingsState build() => AppSettingsState(
        themeMode: ThemeMode.dark,
        languageCode: languageCode,
        hasSeenOnboarding: true,
      );
}

class _FakeProfile extends Profile {
  final bool isArabic;
  _FakeProfile(this.isArabic);

  @override
  ProfileState build() => ProfileState(
        name: 'Test Customer',
        email: 'customer@otlob.app',
        phone: '+201000000000',
        avatar: '',
        isArabic: isArabic,
        addresses: const [],
      );
}

class _FakeCoinHistory extends CoinHistory {
  @override
  CoinHistoryState build() => CoinHistoryState(currentBalance: 10);
}

class _FakeInboxCounts extends InboxCounts {
  @override
  InboxCountsState build() => InboxCountsState();

  @override
  Future<void> refresh() async {}
}

class _FakeCart extends Cart {
  @override
  CartState build() => const CartState(vendorBaskets: {});
}

class _FakeFavorites extends Favorites {
  @override
  Set<String> build() => {};
}

class _FakeHomeController extends HomeController {
  final HomeData data;
  _FakeHomeController(this.data);

  @override
  Future<HomeData> build() async => data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('filterVendorsForCustomerZone', () {
    test('excludes vendors with inCustomerZone=false when customer has location', () {
      final vendors = [
        {'id': 'v1', 'name': 'In Zone Store', 'inCustomerZone': true},
        {'id': 'v2', 'name': 'Other Zone Store', 'inCustomerZone': false},
        {
          'id': 'v3',
          'name': 'Nested Other Zone',
          '_proximity': {'inCustomerZone': false},
        },
      ];

      final filtered = filterVendorsForCustomerZone(
        vendors,
        hasCustomerLocation: true,
      );
      expect(filtered.map((v) => v['id']), ['v1']);
    });

    test('preserves list when customer location is unavailable', () {
      final vendors = [
        {'id': 'v1', 'inCustomerZone': false},
      ];
      final filtered = filterVendorsForCustomerZone(
        vendors,
        hasCustomerLocation: false,
      );
      expect(filtered, hasLength(1));
    });
  });

  group('HomeController strict zone filtering', () {
    test('filters out-of-zone vendors, out-of-zone offers, and out-of-zone vendor promotions while keeping general promotions', () async {
      final vendorsRepo = _FakeVendorsRepo([
        {
          'id': 'v-in',
          'storeName': 'My Zone Cafe',
          'storeNameAr': 'كافيه منطقتي',
          'inCustomerZone': true,
          'vertical': {'slug': 'restaurant'},
        },
        {
          'id': 'v-out',
          'storeName': 'Far Zone Grill',
          'storeNameAr': 'مشويات منطقة أخرى',
          'inCustomerZone': false,
          'vertical': {'slug': 'restaurant'},
        },
      ]);

      final promosRepo = _FakePromotionsRepo([
        {'id': 'p-general', 'title': 'Platform Banner', 'vendorId': null, 'imageUrl': ''},
        {'id': 'p-in', 'title': 'In Zone Promo', 'vendorId': 'v-in', 'imageUrl': ''},
        {'id': 'p-out', 'title': 'Out Zone Promo', 'vendorId': 'v-out', 'imageUrl': ''},
      ]);

      final offersRepo = _FakeOffersRepo([
        {'id': 'o-in', 'vendorId': 'v-in', 'productId': 'prod-1', 'offerPrice': 50, 'originalPrice': 70},
        {'id': 'o-out', 'vendorId': 'v-out', 'productId': 'prod-2', 'offerPrice': 40, 'originalPrice': 60},
      ]);

      final container = ProviderContainer(
        overrides: [
          effectiveCustomerLocationProvider.overrideWith(
            (ref) async => const EffectiveLocation(
              lat: 30.0444,
              lng: 31.2357,
              isGps: false,
            ),
          ),
          sharedVerticalsRepositoryProvider.overrideWithValue(_FakeVerticalsRepo()),
          customerVendorsRepositoryProvider.overrideWithValue(vendorsRepo),
          customerPromotionsRepositoryProvider.overrideWithValue(promosRepo),
          customerOffersRepositoryProvider.overrideWithValue(offersRepo),
        ],
      );
      addTearDown(container.dispose);

      final homeData = await container.read(homeControllerProvider.future);

      expect(vendorsRepo.lastLimit, 50);
      expect(vendorsRepo.lastLat, 30.0444);
      expect(vendorsRepo.lastLng, 31.2357);

      expect(homeData.products.map((v) => v['id']), ['v-in']);
      expect(homeData.offers.map((o) => o['id']), ['o-in']);
      expect(homeData.promotions.map((p) => p['id']), ['p-general', 'p-in']);
    });
  });

  group('HomeScreen empty zone state', () {
    for (final tc in const [
      (locale: Locale('ar'), expected: 'لا توجد متاجر متاحة في منطقتك حالياً'),
      (locale: Locale('en'), expected: 'No stores available in your zone yet'),
    ]) {
      testWidgets('displays clear zone empty message without overflow (${tc.locale.languageCode})',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        dotenv.loadFromString(envString: 'API_URL=https://example.invalid');
        await EasyLocalization.ensureInitialized();

        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final emptyHomeData = HomeData(
          categories: const [
            {'id': 'all', 'name': 'All', 'nameAr': 'الكل', 'type': 'all'},
          ],
          products: const [],
          promotions: const [],
          offers: const [],
        );

        await tester.pumpWidget(
          EasyLocalization(
            key: ValueKey('zone_empty_${tc.locale.languageCode}'),
            supportedLocales: const [Locale('en'), Locale('ar')],
            path: 'translations',
            fallbackLocale: tc.locale,
            startLocale: tc.locale,
            assetLoader: const _TestAssetLoader(),
            child: ProviderScope(
              overrides: [
                homeControllerProvider
                    .overrideWith(() => _FakeHomeController(emptyHomeData)),
                authControllerProvider.overrideWith(_FakeAuthController.new),
                appSettingsProvider
                    .overrideWith(() => _FakeAppSettings(tc.locale.languageCode)),
                profileProvider
                    .overrideWith(() => _FakeProfile(tc.locale.languageCode == 'ar')),
                coinHistoryProvider.overrideWith(_FakeCoinHistory.new),
                inboxCountsProvider.overrideWith(_FakeInboxCounts.new),
                cartProvider.overrideWith(_FakeCart.new),
                favoritesProvider.overrideWith(_FakeFavorites.new),
                quickReorderProvider.overrideWith((ref) async => const []),
                platformSettingsProvider
                    .overrideWith((ref) async => PlatformSettingsData()),
                activeDeliveryAddressProvider.overrideWith(
                  (ref) => {'id': 'a1', 'label': 'Home', 'address': 'Cairo'},
                ),
                effectiveCustomerLocationProvider.overrideWith(
                  (ref) async => const EffectiveLocation(
                    lat: 30.0444,
                    lng: 31.2357,
                    isGps: false,
                  ),
                ),
              ],
              child: Builder(
                builder: (context) => MaterialApp(
                  themeMode: ThemeMode.dark,
                  darkTheme: ThemeData.dark(useMaterial3: true),
                  localizationsDelegates: context.localizationDelegates,
                  supportedLocales: context.supportedLocales,
                  locale: context.locale,
                  home: const HomeScreen(),
                ),
              ),
            ),
          ),
        );

        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.text(tc.expected), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}

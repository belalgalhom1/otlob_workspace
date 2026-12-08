import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart';
import 'package:data/providers.dart' as data_providers;
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:otlob_customer/core/providers/app_settings_provider.dart';
import 'package:otlob_customer/core/providers/platform_settings_provider.dart';
import 'package:otlob_customer/core/router/route_paths.dart';
import 'package:otlob_customer/features/auth/presentation/providers/auth_controller.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/home/presentation/pages/home_screen.dart';
import 'package:otlob_customer/features/home/presentation/providers/customer_location_provider.dart';
import 'package:otlob_customer/features/home/presentation/providers/favorites_provider.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_controller.dart';
import 'package:otlob_customer/features/home/presentation/providers/home_state.dart';
import 'package:otlob_customer/features/home/presentation/providers/quick_reorder_provider.dart';
import 'package:otlob_customer/features/profile/presentation/pages/favorites_screen.dart';
import 'package:otlob_customer/features/profile/presentation/pages/profile_screen.dart';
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

class _FakeAuthController extends AuthController {
  @override
  AuthStatus build() => AuthStatus.authenticated;
}

class _FakeAppSettings extends AppSettings {
  final String languageCode;
  final ThemeMode themeMode;
  _FakeAppSettings(this.languageCode, {this.themeMode = ThemeMode.dark});

  @override
  AppSettingsState build() => AppSettingsState(
        themeMode: themeMode,
        languageCode: languageCode,
        hasSeenOnboarding: true,
      );
}

class _FakeProfile extends Profile {
  final bool isArabic;
  _FakeProfile({required this.isArabic});

  @override
  ProfileState build() => ProfileState(
        name: 'Belal Customer',
        email: 'belal@otlob.app',
        phone: '+201000000000',
        avatar: '',
        isArabic: isArabic,
        addresses: const [],
      );

  @override
  Future<void> refreshProfile() async {}
}

class _FakeSharedNotificationSettings
    extends data_providers.SharedNotificationSettings {
  @override
  AsyncValue<dynamic> build() => const AsyncValue.data({'pushEnabled': true});

  @override
  Future<void> fetchSettings() async {}
}

class _FakeCoinHistory extends CoinHistory {
  @override
  CoinHistoryState build() => CoinHistoryState(currentBalance: 45);
}

class _FakeCart extends Cart {
  @override
  CartState build() => const CartState(vendorBaskets: {});
}

class _FakeInboxCounts extends SharedInboxCountsNotifier {
  @override
  InboxCountsState build() => const InboxCountsState();

  @override
  Future<void> fetchCounts() async {}

  @override
  Future<void> refresh() async {}
}

class _FakeFavorites extends Favorites {
  final Set<String> initial;
  _FakeFavorites(this.initial);

  @override
  Set<String> build() => Set<String>.from(initial);

  @override
  Future<void> refresh() async {}

  @override
  Future<bool?> toggleFavorite(String vendorId) async {
    final wasFav = state.contains(vendorId);
    if (wasFav) {
      state = {...state}..remove(vendorId);
    } else {
      state = {...state, vendorId};
    }
    return !wasFav;
  }
}

class _FakeHomeController extends HomeController {
  final HomeData data;
  _FakeHomeController(this.data);

  @override
  Future<HomeData> build() async => data;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Favorites normalization helpers', () {
    test('extracts and normalizes both minimal and enriched backend payloads', () {
      final minimalPayload = {
        'vendors': [
          {'id': 'v1', 'storeName': 'Koshary El Tahrir', 'logo': ''},
        ],
        'products': [],
      };
      final raw = extractFavoriteVendorsPayload(minimalPayload);
      expect(raw, hasLength(1));

      final normalized = normalizeFavoriteVendorMap(
        raw.first,
        cachedHomeVendor: {
          'id': 'v1',
          'name': 'Koshary El Tahrir',
          'nameAr': 'كشري التحرير',
          'rating': 4.8,
          'ratingCount': 120,
          'status': 'OPEN',
          'distanceKm': 1.8,
          'deliveryFeeAmount': 15.0,
        },
      );
      expect(normalized['id'], 'v1');
      expect(normalized['name'], 'Koshary El Tahrir');
      expect(normalized['nameAr'], 'كشري التحرير');
      expect(normalized['rating'], 4.8);
      expect(normalized['status'], 'OPEN');
      expect(normalized['deliveryFeeAmount'], 15.0);
    });

    test('preserves enriched backend fields when home cache is absent', () {
      final normalized = normalizeFavoriteVendorMap({
        'id': 'v2',
        'storeName': 'Alfy Pharmacy',
        'storeNameAr': 'صيدلية الألفي',
        'logo': 'https://cdn.otlob.app/logo.png',
        'rating': 4.9,
        'ratingCount': 42,
        'status': 'OPEN',
        'vertical': {
          'id': 'vert-1',
          'name': 'Pharmacy',
          'nameAr': 'صيدلية',
          'slug': 'pharmacy',
        },
      });

      expect(normalized['name'], 'Alfy Pharmacy');
      expect(normalized['nameAr'], 'صيدلية الألفي');
      expect(normalized['type'], 'pharmacy');
      expect(normalized['image'], 'https://cdn.otlob.app/logo.png');
    });
  });

  group('Profile -> Favorites navigation & FavoritesScreen', () {
    testWidgets(
      'ProfileScreen shows Favorites tile with count badge and navigates to FavoritesScreen',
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

        final vendors = [
          {
            'id': 'v1',
            'name': 'Koshary El Tahrir',
            'nameAr': 'كشري التحرير',
            'storeName': 'Koshary El Tahrir',
            'storeNameAr': 'كشري التحرير',
            'logo': '',
            'rating': 4.8,
            'ratingCount': 80,
            'status': 'OPEN',
          },
          {
            'id': 'v2',
            'name': 'Alfy Pharmacy',
            'nameAr': 'صيدلية الألفي',
            'storeName': 'Alfy Pharmacy',
            'storeNameAr': 'صيدلية الألفي',
            'logo': '',
            'rating': 4.6,
            'ratingCount': 25,
            'status': 'OPEN',
          },
        ];

        String? openedVendorId;
        final router = GoRouter(
          initialLocation: '/profile',
          routes: [
            GoRoute(
              path: '/profile',
              builder: (context, state) => const ProfileScreen(),
            ),
            GoRoute(
              path: RoutePaths.favorites,
              builder: (context, state) => const FavoritesScreen(),
            ),
            GoRoute(
              path: '/vendor',
              builder: (context, state) {
                final v = state.extra as Map<String, dynamic>?;
                openedVendorId = v?['id']?.toString();
                return const Scaffold(body: Center(child: Text('VENDOR_PAGE')));
              },
            ),
            GoRoute(
              path: RoutePaths.home,
              builder: (context, state) => const Scaffold(body: Text('HOME_PAGE')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              appSettingsProvider.overrideWith(() => _FakeAppSettings('ar')),
              profileProvider.overrideWith(() => _FakeProfile(isArabic: true)),
              data_providers.sharedNotificationSettingsProvider
                  .overrideWith(_FakeSharedNotificationSettings.new),
              coinHistoryProvider.overrideWith(_FakeCoinHistory.new),
              cartProvider.overrideWith(_FakeCart.new),
              favoritesProvider.overrideWith(() => _FakeFavorites({'v1', 'v2'})),
              favoriteVendorsProvider.overrideWith((ref) async => vendors),
              platformSettingsProvider.overrideWith(
                (ref) async => PlatformSettingsData(),
              ),
            ],
            child: EasyLocalization(
              supportedLocales: const [Locale('en'), Locale('ar')],
              path: 'assets/translations',
              fallbackLocale: const Locale('ar'),
              startLocale: const Locale('ar'),
              assetLoader: const _TestAssetLoader(),
              child: Builder(
                builder: (context) => MaterialApp.router(
                  routerConfig: router,
                  themeMode: ThemeMode.dark,
                  darkTheme: ThemeData.dark(useMaterial3: true),
                  localizationsDelegates: context.localizationDelegates,
                  supportedLocales: context.supportedLocales,
                  locale: context.locale,
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        // Scroll to Favorites tile in ProfileScreen and verify badge count
        final favTile = find.byKey(const ValueKey('profile_favorites_tile'));
        await tester.scrollUntilVisible(
          favTile,
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        expect(favTile, findsOneWidget);
        expect(
          find.byKey(const ValueKey('profile_favorites_count_badge')),
          findsOneWidget,
        );
        expect(find.text('المفضلة'), findsOneWidget);
        expect(find.text('2'), findsOneWidget);

        // Tap Favorites tile -> opens FavoritesScreen
        await tester.tap(favTile);
        await tester.pumpAndSettle();

        expect(find.byType(FavoritesScreen), findsOneWidget);
        expect(find.text('كشري التحرير'), findsOneWidget);
        expect(find.text('صيدلية الألفي'), findsOneWidget);

        // Search filters favorites
        await tester.enterText(
          find.byKey(const ValueKey('favorites_search_field')),
          'الألفي',
        );
        await tester.pumpAndSettle();
        expect(find.text('صيدلية الألفي'), findsOneWidget);
        expect(find.text('كشري التحرير'), findsNothing);

        // Clear search
        await tester.enterText(
          find.byKey(const ValueKey('favorites_search_field')),
          '',
        );
        await tester.pumpAndSettle();
        expect(find.text('كشري التحرير'), findsOneWidget);

        // Unfavorite first vendor -> immediately removed from FavoritesScreen
        final firstCard = find.byKey(const ValueKey('favorite_vendor_v1'));
        final heartInFirstCard = find.descendant(
          of: firstCard,
          matching: find.byIcon(Icons.favorite_rounded),
        );
        await tester.tap(heartInFirstCard);
        await tester.pumpAndSettle();

        expect(find.text('كشري التحرير'), findsNothing);
        expect(find.text('صيدلية الألفي'), findsOneWidget);
        expect(find.text('تمت الإزالة من المفضلة'), findsOneWidget);

        // Tap remaining favorite vendor -> navigates to /vendor
        await tester.tap(find.text('صيدلية الألفي'));
        await tester.pumpAndSettle();
        expect(openedVendorId, 'v2');
        expect(find.text('VENDOR_PAGE'), findsOneWidget);

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'FavoritesScreen renders empty state cleanly in EN Light Mode',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        dotenv.loadFromString(envString: 'API_URL=https://example.invalid');
        await EasyLocalization.ensureInitialized();

        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final router = GoRouter(
          initialLocation: RoutePaths.favorites,
          routes: [
            GoRoute(
              path: RoutePaths.favorites,
              builder: (context, state) => const FavoritesScreen(),
            ),
            GoRoute(
              path: RoutePaths.home,
              builder: (context, state) => const Scaffold(body: Text('HOME_PAGE')),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authControllerProvider.overrideWith(_FakeAuthController.new),
              appSettingsProvider.overrideWith(
                () => _FakeAppSettings('en', themeMode: ThemeMode.light),
              ),
              cartProvider.overrideWith(_FakeCart.new),
              favoritesProvider.overrideWith(() => _FakeFavorites({})),
              favoriteVendorsProvider.overrideWith((ref) async => const []),
              platformSettingsProvider.overrideWith(
                (ref) async => PlatformSettingsData(),
              ),
            ],
            child: EasyLocalization(
              supportedLocales: const [Locale('en'), Locale('ar')],
              path: 'assets/translations',
              fallbackLocale: const Locale('en'),
              startLocale: const Locale('en'),
              assetLoader: const _TestAssetLoader(),
              child: Builder(
                builder: (context) => MaterialApp.router(
                  routerConfig: router,
                  themeMode: ThemeMode.light,
                  theme: ThemeData.light(useMaterial3: true),
                  localizationsDelegates: context.localizationDelegates,
                  supportedLocales: context.supportedLocales,
                  locale: context.locale,
                ),
              ),
            ),
          ),
        );

        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('favorites_empty_state')), findsOneWidget);
        expect(find.text('No favorite stores yet'), findsOneWidget);
        expect(find.text('Explore Stores'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('favorites_explore_stores_btn')));
        await tester.pumpAndSettle();
        expect(find.text('HOME_PAGE'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('Custom courier banner enlarged image without changing banner size', () {
    for (final testCase in const [
      (name: '320x640 AR', size: Size(320, 640), locale: Locale('ar')),
      (name: '360x780 AR', size: Size(360, 780), locale: Locale('ar')),
      (name: '412x892 EN', size: Size(412, 892), locale: Locale('en')),
    ]) {
      testWidgets(
        'Renders enlarged courier image with zero overflow (${testCase.name})',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          dotenv.loadFromString(envString: 'API_URL=https://example.invalid');
          await EasyLocalization.ensureInitialized();

          tester.view.physicalSize = testCase.size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(() {
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
          });

          final homeData = HomeData(
            categories: const [
              {
                'id': 'c1',
                'name': 'Restaurants',
                'nameAr': 'مطاعم',
                'type': 'restaurant',
              },
            ],
            products: const [
              {
                'id': 'v1',
                'name': 'Test Store',
                'nameAr': 'متجر تجريبي',
                'type': 'restaurant',
                'logo': '',
                'rating': 4.7,
                'ratingCount': 15,
                'status': 'OPEN',
              },
            ],
            promotions: const [],
            offers: const [],
          );

          await tester.pumpWidget(
            EasyLocalization(
              key: ValueKey('easy_${testCase.name}'),
              supportedLocales: const [Locale('en'), Locale('ar')],
              path: 'translations',
              fallbackLocale: testCase.locale,
              startLocale: testCase.locale,
              assetLoader: const _TestAssetLoader(),
              child: ProviderScope(
                overrides: [
                  homeControllerProvider.overrideWith(
                    () => _FakeHomeController(homeData),
                  ),
                  authControllerProvider.overrideWith(_FakeAuthController.new),
                  appSettingsProvider.overrideWith(
                    () => _FakeAppSettings(testCase.locale.languageCode),
                  ),
                  profileProvider.overrideWith(
                    () => _FakeProfile(
                      isArabic: testCase.locale.languageCode == 'ar',
                    ),
                  ),
                  coinHistoryProvider.overrideWith(_FakeCoinHistory.new),
                  inboxCountsProvider.overrideWith(_FakeInboxCounts.new),
                  cartProvider.overrideWith(_FakeCart.new),
                  favoritesProvider.overrideWith(() => _FakeFavorites({})),
                  quickReorderProvider.overrideWith((ref) async => const []),
                  platformSettingsProvider.overrideWith(
                    (ref) async => PlatformSettingsData(),
                  ),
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

          final imageFinder = find.byKey(
            const ValueKey('custom_courier_banner_image'),
          );
          expect(imageFinder, findsOneWidget);

          final imageRect = tester.getRect(imageFinder);
          if (testCase.size.width >= 360) {
            expect(imageRect.width, greaterThan(150));
            expect(imageRect.height, greaterThanOrEqualTo(96));
          } else {
            expect(imageRect.width, greaterThanOrEqualTo(136));
            expect(imageRect.height, greaterThanOrEqualTo(88));
          }
          expect(tester.takeException(), isNull);
        },
      );
    }
  });
}

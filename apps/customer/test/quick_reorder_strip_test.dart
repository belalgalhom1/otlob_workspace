import 'dart:convert';
import 'dart:io';

import 'package:data/data.dart' show QuickReorderItem, QuickReorderOption;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/features/auth/presentation/providers/auth_controller.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/home/presentation/providers/quick_reorder_provider.dart';
import 'package:otlob_customer/features/home/presentation/widgets/home_design_tokens.dart';
import 'package:otlob_customer/features/home/presentation/widgets/quick_reorder_strip.dart';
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

class _TestAuthController extends AuthController {
  @override
  AuthStatus build() => AuthStatus.authenticated;
}

class _RecordingCart extends Cart {
  final List<Map<String, dynamic>> addedCalls = [];

  @override
  CartState build() => const CartState(vendorBaskets: {});

  @override
  Future<void> addItem(
    Map<String, dynamic> product, {
    String unit = 'package',
    Map<String, dynamic>? variant,
    List<Map<String, dynamic>> options = const [],
  }) async {
    addedCalls.add({
      'product': product,
      'unit': unit,
      'variant': variant,
      'options': options,
    });
    final vendorId = product['vendorId'].toString();
    final current = Map<String, List<CartItem>>.from(state.vendorBaskets);
    final list = List<CartItem>.from(current[vendorId] ?? const []);
    list.add(
      CartItem(
        backendId: 'ci_${list.length + 1}',
        product: CartProductRef(
          id: product['id'].toString(),
          vendorId: vendorId,
          name: product['name']?.toString() ?? '',
          nameAr: product['nameAr']?.toString(),
          price: (product['price'] as num?)?.toDouble() ?? 0,
          isActive: true,
          tracksStock: false,
        ),
        quantity: 1,
        selectedUnit: unit,
        selectedVariant: variant != null
            ? CartVariantRef(
                id: variant['id'].toString(),
                name: variant['name']?.toString() ?? '',
                nameAr: variant['nameAr']?.toString(),
                basePrice: (product['price'] as num?)?.toDouble() ?? 0,
                isActive: true,
                tracksStock: false,
              )
            : null,
        selectedOptions: options
            .map(
              (o) => CartOptionRef(
                id: o['id'].toString(),
                name: o['name']?.toString() ?? '',
                nameAr: o['nameAr']?.toString(),
                priceAdded: (o['priceAdded'] as num?)?.toDouble() ?? 0,
              ),
            )
            .toList(),
      ),
    );
    current[vendorId] = list;
    state = state.copyWith(vendorBaskets: current);
  }

  @override
  Future<void> updateQuantity(CartItem cartItem, int newQuantity) async {
    final vendorId = cartItem.product.vendorId ?? '';
    final current = Map<String, List<CartItem>>.from(state.vendorBaskets);
    final list = List<CartItem>.from(current[vendorId] ?? const []);
    final idx = list.indexWhere((i) => i.backendId == cartItem.backendId);
    if (idx == -1) return;
    if (newQuantity <= 0) {
      list.removeAt(idx);
    } else {
      list[idx] = list[idx].copyWith(quantity: newQuantity);
    }
    if (list.isEmpty) {
      current.remove(vendorId);
    } else {
      current[vendorId] = list;
    }
    state = state.copyWith(vendorBaskets: current);
  }
}

List<QuickReorderItem> _sampleItems() => [
  QuickReorderItem(
    key: 'v1|p1|var1|package|opt1',
    productId: 'p1',
    productName: 'Double Cheese Burger',
    productNameAr: 'دبل تشيز برجر',
    variantId: 'var1',
    variantName: 'Large',
    variantNameAr: 'كبير',
    selectedUnit: 'package',
    optionIds: const ['opt1'],
    options: const [
      QuickReorderOption(
        id: 'opt1',
        name: 'Extra Cheese',
        nameAr: 'جبنة إضافية',
        priceAdded: 15,
      ),
    ],
    imageUrl: '',
    unitPrice: 120,
    originalPrice: 150,
    vendorId: 'v1',
    vendorName: 'Burger King',
    vendorNameAr: 'برجر كينج',
    vendorLogo: '',
    vendorStatus: 'OPEN',
    isVendorOpen: true,
    orderCount: 4,
    lastOrderedAt: DateTime(2026, 11, 28),
  ),
  QuickReorderItem(
    key: 'v2|p2||package|',
    productId: 'p2',
    productName: 'Closed Store Meal',
    productNameAr: 'وجبة متجر مغلق',
    selectedUnit: 'package',
    optionIds: const [],
    options: const [],
    imageUrl: '',
    unitPrice: 85,
    vendorId: 'v2',
    vendorName: 'Closed Grill',
    vendorNameAr: 'مشويات مغلقة',
    vendorStatus: 'CLOSED',
    isVendorOpen: false,
    orderCount: 1,
    lastOrderedAt: DateTime(2026, 11, 20),
  ),
];

Future<_RecordingCart> _pumpStrip(
  WidgetTester tester, {
  required List<QuickReorderItem> items,
  Locale locale = const Locale('ar'),
  ThemeMode themeMode = ThemeMode.dark,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final cart = _RecordingCart();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(_TestAuthController.new),
        cartProvider.overrideWith(() => cart),
        quickReorderProvider.overrideWith((ref) async => items),
      ],
      child: EasyLocalization(
        key: ValueKey('qr_${locale.languageCode}_${themeMode.name}'),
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
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: themeMode,
            home: MediaQuery(
              data: MediaQueryData(
                size: const Size(360, 800),
                textScaler: textScaler,
              ),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.all(14),
                  child: QuickReorderStrip(
                    palette: HomePalette.fromBrightness(
                      themeMode == ThemeMode.dark,
                    ),
                    sectionGap: 10,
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
  await tester.pump(const Duration(milliseconds: 250));
  return cart;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets('hides QuickReorderStrip cleanly when customer has no past items', (
    tester,
  ) async {
    await _pumpStrip(tester, items: const []);
    expect(find.byKey(const ValueKey('home_quick_reorder_section')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'renders Quick Reorder horizontal strip in AR RTL & EN LTR at 360px 1.3x scale and adds directly to cart on one-tap +',
    (tester) async {
      final items = _sampleItems();
      final cart = await _pumpStrip(
        tester,
        items: items,
        locale: const Locale('ar'),
        themeMode: ThemeMode.dark,
        textScaler: const TextScaler.linear(1.3),
      );

      expect(find.byKey(const ValueKey('home_quick_reorder_section')), findsOneWidget);
      expect(find.text('اطلب مجدداً'), findsOneWidget);
      expect(find.text('دبل تشيز برجر'), findsOneWidget);
      expect(find.text('×4'), findsOneWidget);
      expect(find.text('120 ج.م'), findsOneWidget);
      expect(find.text('150'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // 1-tap (+) adds the exact product + variant + options directly to cart
      const openKey = 'v1|p1|var1|package|opt1';
      await tester.tap(find.byKey(const ValueKey('quick_reorder_add_$openKey')));
      await tester.pumpAndSettle();

      expect(cart.addedCalls, hasLength(1));
      expect(cart.addedCalls.first['product']['id'], 'p1');
      expect(cart.addedCalls.first['product']['vendorId'], 'v1');
      expect(cart.addedCalls.first['variant']['id'], 'var1');
      expect((cart.addedCalls.first['options'] as List).first['id'], 'opt1');

      // Card transitions to inline stepper (- 1 +) and tapping + increments to 2
      expect(
        find.byKey(const ValueKey('quick_reorder_stepper_$openKey')),
        findsOneWidget,
      );
      expect(find.text('1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('quick_reorder_add_$openKey')));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      // Tapping decrement reduces back to 1
      await tester.tap(find.byKey(const ValueKey('quick_reorder_dec_$openKey')));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);

      // Light mode + English LTR parity
      await _pumpStrip(
        tester,
        items: items,
        locale: const Locale('en'),
        themeMode: ThemeMode.light,
        textScaler: const TextScaler.linear(1.3),
      );
      expect(find.text('Order Again'), findsOneWidget);
      expect(find.text('Double Cheese Burger'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'QuickReorderActionPill stays hidden when empty and opens QuickReorderBottomSheet with 1-tap + when items exist',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // Hidden when empty
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            quickReorderProvider.overrideWith((ref) async => const []),
            authControllerProvider.overrideWith(_TestAuthController.new),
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
                  body: Center(
                    child: QuickReorderActionPill(palette: HomePalette.nightSky),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home_quick_reorder_pill')), findsNothing);

      // Visible when items exist -> opens bottom sheet with full cards & 1-tap +
      final cart = _RecordingCart();
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            quickReorderProvider.overrideWith((ref) async => _sampleItems()),
            authControllerProvider.overrideWith(_TestAuthController.new),
            cartProvider.overrideWith(() => cart),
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
                  body: Center(
                    child: QuickReorderActionPill(palette: HomePalette.nightSky),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final pillFinder = find.byKey(const ValueKey('home_quick_reorder_pill'));
      expect(pillFinder, findsOneWidget);
      await tester.tap(pillFinder);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('quick_reorder_bottom_sheet')),
        findsOneWidget,
      );
      expect(find.text('دبل تشيز برجر'), findsOneWidget);

      const openKey = 'v1|p1|var1|package|opt1';
      await tester.tap(find.byKey(const ValueKey('quick_reorder_add_$openKey')));
      await tester.pumpAndSettle();
      expect(cart.addedCalls, hasLength(1));
      expect(tester.takeException(), isNull);
    },
  );
}

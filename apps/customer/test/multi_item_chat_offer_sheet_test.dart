import 'dart:convert';
import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:otlob_customer/features/cart/presentation/providers/cart_controller.dart';
import 'package:otlob_customer/features/chat/presentation/widgets/order_offer_bottom_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RealCatalogLoader extends AssetLoader {
  const _RealCatalogLoader();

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

class _CapturingCart extends Cart {
  String? addedOfferVendorId;
  String? addedOfferMessageId;

  @override
  CartState build() => const CartState(vendorBaskets: {}, isLoading: false);

  @override
  Future<void> addOffer(
    String vendorId, {
    required String offerMessageId,
  }) async {
    addedOfferVendorId = vendorId;
    addedOfferMessageId = offerMessageId;
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  testWidgets(
    'OrderOfferBottomSheet renders multi-product & multi-variant items cleanly in RTL Arabic and submits addOffer atomically',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeCart = _CapturingCart();

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ar'), Locale('en')],
          path: 'assets/translations',
          startLocale: const Locale('ar'),
          fallbackLocale: const Locale('ar'),
          assetLoader: const _RealCatalogLoader(),
          child: ProviderScope(
            overrides: [
              cartProvider.overrideWith(() => fakeCart),
            ],
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                home: Scaffold(
                  body: OrderOfferBottomSheet(
                    vendorId: 'v-1',
                    vendorName: 'مطعم أطلب',
                    notes: 'توصيل سريع وساخن',
                    product: const {
                      'name': '2 items offer',
                      'nameAr': 'عرض 2 أصناف',
                      'price': 270,
                      'offerMessageId': 'msg-bundle-99',
                    },
                    items: const [
                      {
                        'productId': 'p-1',
                        'name': 'Burger',
                        'nameAr': 'برجر لحم',
                        'variantName': 'Single',
                        'variantNameAr': 'سنجل',
                        'price': 100,
                        'quantity': 1,
                        'options': [
                          {
                            'id': 'o-1',
                            'name': 'Extra Cheese',
                            'nameAr': 'جبنة إضافية',
                            'priceAdded': 20,
                          },
                        ],
                      },
                      {
                        'productId': 'p-1',
                        'name': 'Burger',
                        'nameAr': 'برجر لحم',
                        'variantName': 'Double',
                        'variantNameAr': 'دبل',
                        'price': 150,
                        'quantity': 1,
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('عرض طلب (صنفان)'), findsOneWidget);
      expect(find.text('سنجل'), findsOneWidget);
      expect(find.text('دبل'), findsOneWidget);
      expect(find.text('توصيل سريع وساخن'), findsOneWidget);
      expect(find.textContaining('270'), findsWidgets);

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(fakeCart.addedOfferVendorId, 'v-1');
      expect(fakeCart.addedOfferMessageId, 'msg-bundle-99');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OrderOfferBottomSheet displays single unlisted item cleanly as إجمالي الطلب without pluralization header',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeCart = _CapturingCart();

      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('ar'), Locale('en')],
          path: 'assets/translations',
          startLocale: const Locale('ar'),
          fallbackLocale: const Locale('ar'),
          assetLoader: const _RealCatalogLoader(),
          child: ProviderScope(
            overrides: [
              cartProvider.overrideWith(() => fakeCart),
            ],
            child: Builder(
              builder: (context) => MaterialApp(
                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,
                home: const Scaffold(
                  body: OrderOfferBottomSheet(
                    vendorId: 'v-1',
                    vendorName: 'صيدلية الألفي',
                    product: {
                      'name': 'إجمالي الطلب',
                      'nameAr': 'إجمالي الطلب',
                      'isCustomTotal': true,
                      'price': 185,
                      'description': 'علبتين فيتامين',
                      'offerMessageId': 'msg-single-1',
                    },
                    items: [
                      {
                        'name': 'إجمالي الطلب',
                        'nameAr': 'إجمالي الطلب',
                        'isCustomTotal': true,
                        'price': 185,
                        'quantity': 1,
                        'description': 'علبتين فيتامين',
                      },
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('إجمالي الطلب'), findsOneWidget);
      expect(find.text('علبتين فيتامين'), findsOneWidget);
      expect(find.textContaining('185'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );
}

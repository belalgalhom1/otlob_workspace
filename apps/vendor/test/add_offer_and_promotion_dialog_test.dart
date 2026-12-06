import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/promotions/presentation/widgets/add_offer_dialog.dart';
import 'package:vendor/features/promotions/presentation/widgets/add_promotion_dialog.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeVerticalsRepo extends Fake implements AdminVerticalsRepository {
  @override
  Future<dynamic> verticalsFindAll() async => const [
        {
          'id': 'vert-restaurants',
          'name': 'Restaurants',
          'nameAr': 'مطاعم',
          'slug': 'restaurants',
        },
        {
          'id': 'vert-pharmacy',
          'name': 'Pharmacies',
          'nameAr': 'صيدليات',
          'slug': 'pharmacy',
        },
      ];
}

class _FakeVendorsRepo extends Fake implements AdminVendorsRepository {
  @override
  Future<dynamic> getVendors({String? search}) async => const [
        {
          'id': 'v-burger',
          'storeName': 'Burger King',
          'storeNameAr': 'برجر كينج',
        },
        {
          'id': 'v-pharmacy',
          'storeName': 'El Ezaby',
          'storeNameAr': 'العزبي',
        },
      ];

  @override
  Future<dynamic> getProducts(
    String vendorId, {
    int page = 1,
    int limit = 200,
    String? search,
    bool includeInactive = true,
  }) async {
    if (vendorId == 'v-burger') {
      return const [
        {
          'id': 'p-whopper',
          'name': 'Double Whopper',
          'nameAr': 'دبل وبر',
          'basePrice': 180,
          'hasVariants': false,
        },
        {
          'id': 'p-fries',
          'name': 'Crispy Fries',
          'nameAr': 'بطاطس مقرمشة',
          'basePrice': 45,
          'hasVariants': false,
        },
      ];
    }
    return const [];
  }
}

Widget _wrapApp({
  required Widget child,
  Locale locale = const Locale('ar'),
}) {
  return ProviderScope(
    overrides: [
      adminVerticalsRepositoryProvider.overrideWithValue(_FakeVerticalsRepo()),
      adminVendorsRepositoryProvider.overrideWithValue(_FakeVendorsRepo()),
    ],
    child: MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets(
    'AddOfferDialog supports multi-place selection (Home + multiple business types), vendor/product search, and submits showOnHome + verticalIds',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? submittedResult;

      await tester.pumpWidget(
        _wrapApp(
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                submittedResult = await showDialog<Map<String, dynamic>>(
                  context: context,
                  builder: (_) => const AddOfferDialog(userRole: 'ADMIN'),
                );
              },
              child: const Text('Open Offer'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Offer'));
      await tester.pumpAndSettle();

      // Home Screen is selected by default as a chip
      expect(find.text('الصفحة الرئيسية (عام)'), findsOneWidget);

      // 1. Open multi-select Display Placements picker, search & add Restaurants + Pharmacies alongside Home
      await tester.tap(find.byKey(const ValueKey('offer_vertical_selector')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'مطاع');
      await tester.pumpAndSettle();

      expect(find.text('مطاعم'), findsOneWidget);
      expect(find.text('صيدليات'), findsNothing);

      await tester.tap(find.text('مطاعم'));
      await tester.pumpAndSettle();

      // Clear search and also select Pharmacies
      await tester.enterText(find.byType(TextField).last, 'صيدل');
      await tester.pumpAndSettle();
      expect(find.text('صيدليات'), findsOneWidget);
      await tester.tap(find.text('صيدليات'));
      await tester.pumpAndSettle();

      // Confirm multi-selection (3 places: Home + Restaurants + Pharmacies)
      await tester.tap(find.text('تأكيد (3)'));
      await tester.pumpAndSettle();

      // All 3 placement chips show inside the field
      expect(find.text('الصفحة الرئيسية (عام)'), findsOneWidget);
      expect(find.text('مطاعم'), findsOneWidget);
      expect(find.text('صيدليات'), findsOneWidget);

      // Ensure empty vendor selector renders a single non-overlapping hint text
      final vendorSelectorFinder = find.byKey(
        const ValueKey('offer_vendor_selector'),
      );
      expect(
        find.descendant(
          of: vendorSelectorFinder,
          matching: find.byType(Text),
        ),
        findsOneWidget,
      );

      // 2. Open Vendor searchable selector and search by English name in Arabic UI
      await tester.tap(vendorSelectorFinder);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'burger');
      await tester.pumpAndSettle();

      expect(find.text('برجر كينج'), findsOneWidget);
      expect(find.text('العزبي'), findsNothing);

      await tester.tap(find.text('برجر كينج'));
      await tester.pumpAndSettle();

      // 3. Open Product searchable selector and filter by product name
      await tester.tap(find.byKey(const ValueKey('offer_product_selector')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).last, 'وبر');
      await tester.pumpAndSettle();

      expect(find.text('دبل وبر'), findsOneWidget);
      expect(find.text('بطاطس مقرمشة'), findsNothing);

      await tester.tap(find.text('دبل وبر'));
      await tester.pumpAndSettle();

      // Original price auto-filled from selected product (180), enter offer price (120)
      await tester.enterText(find.byType(TextFormField).first, '120');
      await tester.pumpAndSettle();

      // Submit dialog
      final createButton = find.byType(ElevatedButton).last;
      await tester.ensureVisible(createButton);
      await tester.pumpAndSettle();
      await tester.tap(createButton);
      await tester.pumpAndSettle();

      expect(submittedResult, isNotNull);
      expect(submittedResult!['showOnHome'], isTrue);
      expect(
        submittedResult!['verticalIds'],
        const ['vert-restaurants', 'vert-pharmacy'],
      );
      expect(submittedResult!['verticalId'], 'vert-restaurants');
      expect(submittedResult!['vendorId'], 'v-burger');
      expect(submittedResult!['productId'], 'p-whopper');
      expect(submittedResult!['originalPrice'], 180);
      expect(submittedResult!['offerPrice'], 120);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AddOfferDialog requires at least one placement and preserves existing multi-place selections on edit',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Map<String, dynamic>? submittedResult;

      await tester.pumpWidget(
        _wrapApp(
          locale: const Locale('en'),
          child: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                submittedResult = await showDialog<Map<String, dynamic>>(
                  context: context,
                  builder: (_) => const AddOfferDialog(
                    userRole: 'ADMIN',
                    offer: {
                      'id': 'offer-edit',
                      'vendorId': 'v-burger',
                      'productId': 'p-whopper',
                      'originalPrice': 180,
                      'offerPrice': 130,
                      'showOnHome': false,
                      'verticalIds': ['vert-restaurants', 'vert-pharmacy'],
                    },
                  ),
                );
              },
              child: const Text('Edit Offer'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Edit Offer'));
      await tester.pumpAndSettle();

      // Pre-populated with Restaurants + Pharmacies only (not Home)
      expect(find.text('Restaurants'), findsOneWidget);
      expect(find.text('Pharmacies'), findsOneWidget);
      expect(find.text('Home Screen (General)'), findsNothing);

      // Clear all placements and verify validation blocks submission
      await tester.tap(find.byKey(const ValueKey('offer_vertical_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton).last);
      await tester.pumpAndSettle();

      expect(
        find.text('Please select at least one display placement'),
        findsOneWidget,
      );
      expect(submittedResult, isNull);

      // Re-select Restaurants only and submit
      await tester.tap(find.byKey(const ValueKey('offer_vertical_selector')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restaurants'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply (1)'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton).last);
      await tester.pumpAndSettle();

      expect(submittedResult, isNotNull);
      expect(submittedResult!['showOnHome'], isFalse);
      expect(submittedResult!['verticalIds'], const ['vert-restaurants']);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AddPromotionDialog no longer includes Business Type selector',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        _wrapApp(
          child: const AddPromotionDialog(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('مكان العرض (نوع العمل)'), findsNothing);
      expect(find.text('Display Placement (Business Type)'), findsNothing);
      expect(find.text('الصفحة الرئيسية (عام)'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}

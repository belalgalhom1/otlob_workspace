import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/chat/presentation/widgets/add_product_in_chat_dialog.dart';
import 'package:vendor/features/orders/presentation/widgets/order_financial_receipt_card.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _FakeAdminVendorsRepo implements AdminVendorsRepository {
  final List<Map<String, dynamic>> products;
  final Map<String, Map<String, dynamic>> details;

  _FakeAdminVendorsRepo({
    this.products = const [],
    this.details = const {},
  });

  @override
  Future<dynamic> getMenuCategories(String vendorId, {String? branchId}) async =>
      const [];

  @override
  Future<dynamic> getProducts(
    String vendorId, {
    String? search,
    int page = 1,
    int limit = 100,
    bool includeInactive = true,
  }) async =>
      {'products': products};

  @override
  Future<dynamic> getVendorProduct(
    String vendorId,
    String productId, {
    bool includeInactive = true,
  }) async =>
      details[productId];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'AddProductInChatDialog supports unlisted item mode and submits إجمالي الطلب payload',
    (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Map<String, dynamic>? dialogResult;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminVendorsRepositoryProvider.overrideWithValue(
              _FakeAdminVendorsRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    dialogResult = await showDialog<Map<String, dynamic>>(
                      context: context,
                      builder: (_) => const AddProductInChatDialog(
                        vendorId: 'v-1',
                        vendorName: 'صيدلية الألفي',
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('من القائمة'), findsOneWidget);
      expect(find.text('منتج غير بالقائمة'), findsOneWidget);

      await tester.tap(find.text('منتج غير بالقائمة'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextField);
      // 0: optional name, 1: price, 2: notes
      await tester.enterText(fields.at(1), '185');
      await tester.enterText(fields.at(2), '2 علبة فيتامين');
      await tester.tap(find.text('إرسال العرض'));
      await tester.pumpAndSettle();

      expect(dialogResult, isNotNull);
      expect(dialogResult!['isBundleOffer'], isTrue);
      expect(dialogResult!['isCustomTotal'], isTrue);
      expect(dialogResult!['productId'], isNull);
      expect(dialogResult!['name'], 'إجمالي الطلب');
      expect(dialogResult!['nameAr'], 'إجمالي الطلب');
      expect(dialogResult!['basePrice'], 185);
      expect(dialogResult!['totalPrice'], 185);
      expect(dialogResult!['description'], '2 علبة فيتامين');
      expect((dialogResult!['items'] as List).length, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'AddProductInChatDialog builds a multi-product & multi-variant chat offer bundle',
    (tester) async {
      tester.view.physicalSize = const Size(480, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      Map<String, dynamic>? dialogResult;
      final burger = {
        'id': 'prod-burger',
        'name': 'Burger',
        'nameAr': 'برجر',
        'basePrice': 100,
        'isActive': true,
        'hasVariants': true,
        'variants': [
          {'id': 'v-s', 'name': 'Single', 'nameAr': 'سنجل', 'basePrice': 100, 'isActive': true},
          {'id': 'v-d', 'name': 'Double', 'nameAr': 'دبل', 'basePrice': 150, 'isActive': true},
        ],
        'optionGroups': [
          {
            'id': 'g-1',
            'name': 'Extras',
            'nameAr': 'إضافات',
            'isRequired': false,
            'minSelect': 0,
            'maxSelect': 2,
            'options': [
              {'id': 'o-1', 'name': 'Cheese', 'nameAr': 'جبنة', 'priceAdded': 20, 'isActive': true},
            ],
          },
        ],
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            adminVendorsRepositoryProvider.overrideWithValue(
              _FakeAdminVendorsRepo(
                products: [burger],
                details: {'prod-burger': burger},
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () async {
                    dialogResult = await showDialog<Map<String, dynamic>>(
                      context: context,
                      builder: (_) => const AddProductInChatDialog(
                        vendorId: 'v-1',
                        vendorName: 'مطعم أطلب',
                      ),
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      // Select Burger (defaults to Single variant 100 EGP) + Cheese (+20 EGP) -> add to offer
      await tester.tap(find.text('برجر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('جبنة (+20 ج.م)'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('إضافة هذا الصنف إلى العرض (لإضافة أصناف/متغيرات أخرى)'),
      );
      await tester.tap(
        find.text('إضافة هذا الصنف إلى العرض (لإضافة أصناف/متغيرات أخرى)'),
      );
      await tester.pumpAndSettle();

      // Now select Double variant (150 EGP) -> add to offer
      await tester.ensureVisible(find.text('دبل • 150 ج.م'));
      await tester.tap(find.text('دبل • 150 ج.م'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('إضافة هذا الصنف إلى العرض (لإضافة أصناف/متغيرات أخرى)'),
      );
      await tester.tap(
        find.text('إضافة هذا الصنف إلى العرض (لإضافة أصناف/متغيرات أخرى)'),
      );
      await tester.pumpAndSettle();

      // Send Offer (120 + 150 = 270 EGP)
      await tester.tap(find.text('إرسال العرض (270 ج.م)'));
      await tester.pumpAndSettle();

      expect(dialogResult, isNotNull);
      expect(dialogResult!['totalPrice'], 270);
      final items = dialogResult!['items'] as List;
      expect(items, hasLength(2));
      expect(items[0]['variantId'], 'v-s');
      expect(items[0]['optionIds'], ['o-1']);
      expect(items[1]['variantId'], 'v-d');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OrderFinancialReceiptCard labels vendor receipt subtotal as إجمالي الطلب for unlisted chat orders',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          locale: const Locale('ar'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: OrderFinancialReceiptCard(
                isArabic: true,
                userRole: 'VENDOR_MEMBER',
                order: {
                  'type': 'STANDARD',
                  'subtotal': 185,
                  'items': [
                    {
                      'productId': null,
                      'productName': 'إجمالي الطلب',
                      'quantity': 1,
                      'unitPrice': 185,
                      'totalPrice': 185,
                    },
                  ],
                  'financials': {
                    'viewRole': 'VENDOR',
                    'storeSubtotal': 185,
                    'commissionRate': 10,
                    'commissionAmount': 18.5,
                    'netPayout': 166.5,
                    'isContracted': true,
                  },
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('إجمالي الطلب'), findsOneWidget);
      expect(find.text('185.00 ج.م'), findsOneWidget);
      expect(find.text('166.50 ج.م'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

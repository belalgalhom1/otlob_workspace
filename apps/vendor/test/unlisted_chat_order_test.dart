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
      const {'products': []};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'AddProductInChatDialog defaults to unlisted product total-price mode and submits إجمالي الطلب payload',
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

      expect(find.text('طلب منتج غير موجود بالقائمة'), findsOneWidget);
      expect(find.text('غير موجود بالقائمة'), findsOneWidget);
      expect(find.text('من القائمة'), findsOneWidget);

      final fields = find.byType(TextFormField);
      expect(fields, findsNWidgets(2));

      await tester.enterText(fields.at(0), '185');
      await tester.enterText(fields.at(1), '2 علبة فيتامين');
      await tester.tap(find.text('تفعيل وإرسال الطلب'));
      await tester.pumpAndSettle();

      expect(dialogResult, isNotNull);
      expect(dialogResult!['isCustomTotal'], isTrue);
      expect(dialogResult!['productId'], isNull);
      expect(dialogResult!['name'], 'إجمالي الطلب');
      expect(dialogResult!['nameAr'], 'إجمالي الطلب');
      expect(dialogResult!['basePrice'], 185);
      expect(dialogResult!['description'], '2 علبة فيتامين');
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

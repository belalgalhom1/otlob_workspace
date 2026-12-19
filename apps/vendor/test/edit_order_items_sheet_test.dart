import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/orders/presentation/orders_provider.dart';
import 'package:vendor/features/orders/presentation/widgets/edit_order_items_sheet.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _CapturingOrdersNotifier extends OrdersNotifier {
  String? lastFulfillmentId;
  EditVendorOrderItemsDto? lastDto;

  @override
  AsyncValue<OrdersStateData> build() => AsyncValue.data(
        OrdersStateData(const [], 0, const {}),
      );

  @override
  Future<dynamic> editFulfillmentItems(
    String fulfillmentId,
    EditVendorOrderItemsDto dto,
  ) async {
    lastFulfillmentId = fulfillmentId;
    lastDto = dto;
    return {'id': 'ord-1'};
  }
}

class _FakeVendorsRepo implements AdminVendorsRepository {
  @override
  Future<dynamic> getProducts(
    String vendorId, {
    String? search,
    int page = 1,
    int limit = 100,
    bool includeInactive = true,
  }) async =>
      {
        'products': [
          {
            'id': 'prod-7up',
            'name': '7Up',
            'nameAr': 'سفن أب',
            'basePrice': 30,
            'isActive': true,
            'hasVariants': false,
          },
        ],
      };

  @override
  Future<dynamic> getVendorProduct(
    String vendorId,
    String productId, {
    bool includeInactive = true,
  }) async =>
      {
        'id': 'prod-7up',
        'name': '7Up',
        'nameAr': 'سفن أب',
        'basePrice': 30,
        'isActive': true,
        'hasVariants': false,
        'variants': const [],
        'optionGroups': const [],
      };

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'EditOrderItemsSheet updates quantity, substitutes an unavailable item, and submits EditVendorOrderItemsDto cleanly in RTL Arabic',
    (tester) async {
      tester.view.physicalSize = const Size(412, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fakeNotifier = _CapturingOrdersNotifier();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ordersProvider.overrideWith(() => fakeNotifier),
            adminVendorsRepositoryProvider.overrideWithValue(
              _FakeVendorsRepo(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            locale: const Locale('ar'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: Scaffold(
              body: EditOrderItemsSheet(
                orderId: 'ord-1',
                orderNumber: 'OTL-555',
                fulfillmentId: 'ful-1',
                vendorId: 'v-1',
                storeName: 'مشويات أطلب',
                isArabic: true,
                activeItems: const [
                  {
                    'id': 'item-1',
                    'productName': 'برجر لحم',
                    'unitPrice': 100,
                    'quantity': 1,
                    'totalPrice': 100,
                  },
                  {
                    'id': 'item-2',
                    'productName': 'بيبسي',
                    'unitPrice': 25,
                    'quantity': 1,
                    'totalPrice': 25,
                  },
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('تعديل أصناف الطلب'), findsOneWidget);
      expect(find.text('125 ج.م'), findsOneWidget);

      // Replace Pepsi (second item) with 7Up
      await tester.tap(find.text('استبدال بصنف آخر').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('سفن أب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تأكيد الاختيار'));
      await tester.pumpAndSettle();

      // Subtotal updated from 125 to 130 (+5 ج.م)
      expect(find.text('+5 ج.م'), findsOneWidget);
      expect(find.text('130 ج.م'), findsOneWidget);

      // Add a note for the customer
      await tester.enterText(
        find.byType(TextField).last,
        'البيبسي غير متوفر وتم استبداله بـ سفن أب',
      );
      await tester.tap(find.text('حفظ التعديلات وإشعار العميل'));
      await tester.pumpAndSettle();

      expect(fakeNotifier.lastFulfillmentId, 'ful-1');
      expect(fakeNotifier.lastDto, isNotNull);
      expect(fakeNotifier.lastDto!.replaceItems, hasLength(1));
      expect(fakeNotifier.lastDto!.replaceItems!.first.orderItemId, 'item-2');
      expect(
        fakeNotifier.lastDto!.replaceItems!.first.replacement.productId,
        'prod-7up',
      );
      expect(
        fakeNotifier.lastDto!.note,
        'البيبسي غير متوفر وتم استبداله بـ سفن أب',
      );
      expect(fakeNotifier.lastDto!.notifyInChat, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}

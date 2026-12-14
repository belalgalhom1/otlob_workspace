import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/orders/presentation/widgets/order_financial_receipt_card.dart';

void main() {
  Future<void> pumpCard(
    WidgetTester tester, {
    required Map<String, dynamic> order,
    required String userRole,
    bool isArabic = true,
    ThemeMode themeMode = ThemeMode.dark,
    Size viewport = const Size(360, 740),
  }) async {
    tester.view.physicalSize = viewport;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.light(useMaterial3: true),
        darkTheme: ThemeData.dark(useMaterial3: true),
        themeMode: themeMode,
        home: Directionality(
          textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: OrderFinancialReceiptCard(
                order: order,
                isArabic: isArabic,
                userRole: userRole,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('OrderFinancialReceiptCard', () {
    testWidgets(
      'Admin single-vendor contracted order shows delivery fee, discount, commission %, net payout, grand total, and driver earnings in Arabic RTL',
      (tester) async {
        final order = <String, dynamic>{
          'id': 'ord-single-1',
          'type': 'STANDARD',
          'subtotal': 265,
          'deliveryFee': 25,
          'serviceFee': 5,
          'tax': 10,
          'driverBonusFee': 0,
          'discount': 20,
          'coinsUsed': 200,
          'upfrontAmount': 0,
          'grandTotal': 285,
          'driverEarnings': 20,
          'paymentMethod': 'CASH_ON_DELIVERY',
          'vendor': {
            'storeName': 'Alfi Pharmacy',
            'storeNameAr': 'صيدلية الألفي',
            'isContracted': true,
          },
          'financials': {
            'viewRole': 'ADMIN',
            'cashToCollect': 285,
            'isPrepaid': false,
            'cashToPayStore': 238,
            'isStorePrepaid': true,
            'driverEarnings': 20,
            'deliveryFee': 25,
            'storePayments': [
              {
                'fulfillmentId': 'ful-1',
                'vendorName': 'صيدلية الألفي',
                'vendorNameEn': 'Alfi Pharmacy',
                'branchName': 'ميت بدر خميس',
                'subtotal': 265,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 27,
                'cashToPay': 238,
                'status': 'DELIVERED',
              },
            ],
          },
        };

        await pumpCard(
          tester,
          order: order,
          userRole: 'SUPER_ADMIN',
          isArabic: true,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('admin_order_financial_receipt')), findsOneWidget);
        expect(find.text('ملخص الفاتورة والماليات'), findsOneWidget);
        expect(find.text('إجمالي منتجات المتجر'), findsOneWidget);
        expect(find.text('265.00 ج.م'), findsOneWidget);
        expect(find.text('رسوم التوصيل'), findsOneWidget);
        expect(find.text('25.00 ج.م'), findsOneWidget);
        expect(find.text('رسوم الخدمة'), findsOneWidget);
        expect(find.text('5.00 ج.م'), findsOneWidget);
        expect(find.text('الضريبة'), findsOneWidget);
        expect(find.text('10.00 ج.م'), findsOneWidget);
        expect(find.text('الخصم (200 نقطة)'), findsOneWidget);
        expect(find.text('-20.00 ج.م'), findsOneWidget);
        expect(find.text('إجمالي الطلب'), findsOneWidget);
        expect(find.text('285.00 ج.م'), findsOneWidget);
        expect(find.text('عمولة المنصة (10٪)'), findsOneWidget);
        expect(find.text('-27.00 ج.م'), findsOneWidget);
        expect(find.text('صافي مستحقات المتجر'), findsOneWidget);
        expect(find.text('238.00 ج.م'), findsOneWidget);
        expect(find.text('أرباح السائق'), findsOneWidget);
        expect(find.text('20.00 ج.م'), findsOneWidget);
        expect(find.text('تتم التسوية في محفظة المتجر الرقمية'), findsOneWidget);
      },
    );

    testWidgets(
      'Admin single-vendor order renders complete breakdown in English LTR Light Mode',
      (tester) async {
        final order = <String, dynamic>{
          'id': 'ord-single-en',
          'type': 'STANDARD',
          'subtotal': 200,
          'deliveryFee': 30,
          'serviceFee': 0,
          'tax': 0,
          'discount': 15,
          'coinsUsed': 0,
          'grandTotal': 215,
          'financials': {
            'viewRole': 'ADMIN',
            'cashToCollect': 215,
            'isPrepaid': false,
            'cashToPayStore': 180,
            'isStorePrepaid': true,
            'driverEarnings': 24,
            'deliveryFee': 30,
            'storePayments': [
              {
                'vendorName': 'Alfi Pharmacy',
                'vendorNameEn': 'Alfi Pharmacy',
                'subtotal': 200,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 20,
                'cashToPay': 180,
                'status': 'DELIVERED',
              },
            ],
          },
        };

        await pumpCard(
          tester,
          order: order,
          userRole: 'ADMIN',
          isArabic: false,
          themeMode: ThemeMode.light,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('Order Receipt & Financials'), findsOneWidget);
        expect(find.text('Delivery Fee'), findsOneWidget);
        expect(find.text('30.00 EGP'), findsOneWidget);
        expect(find.text('Discount'), findsOneWidget);
        expect(find.text('-15.00 EGP'), findsOneWidget);
        expect(find.text('Grand Total'), findsOneWidget);
        expect(find.text('215.00 EGP'), findsOneWidget);
        expect(find.text('Platform Commission (10%)'), findsOneWidget);
        expect(find.text('-20.00 EGP'), findsOneWidget);
        expect(find.text('Net Store Payout'), findsOneWidget);
        expect(find.text('180.00 EGP'), findsOneWidget);
        expect(find.text('Driver Earnings'), findsOneWidget);
        expect(find.text('24.00 EGP'), findsOneWidget);
      },
    );

    testWidgets(
      'Admin multi-vendor order shows per-store commission, delivery fee, multi-vendor delivery discount %, coin discount, grand total, and total commission',
      (tester) async {
        final order = <String, dynamic>{
          'id': 'ord-multi-1',
          'type': 'STANDARD',
          'isMultiVendor': true,
          'subtotal': 300,
          'deliveryFee': 40,
          'multiVendorDeliveryDiscountPercent': 20,
          'multiVendorDeliveryDiscountAmount': 10,
          'discount': 15,
          'coinsUsed': 0,
          'grandTotal': 325,
          'financials': {
            'viewRole': 'ADMIN',
            'cashToCollect': 325,
            'isPrepaid': false,
            'cashToPayStore': 270,
            'driverEarnings': 32,
            'deliveryFee': 40,
            'multiVendorDeliveryDiscountPercent': 20,
            'multiVendorDeliveryDiscountAmount': 10,
            'storePayments': [
              {
                'vendorName': 'مطعم 1',
                'vendorNameEn': 'Store 1',
                'subtotal': 200,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 20,
                'cashToPay': 180,
                'status': 'DELIVERED',
              },
              {
                'vendorName': 'صيدلية 2',
                'vendorNameEn': 'Pharmacy 2',
                'subtotal': 100,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 10,
                'cashToPay': 90,
                'status': 'DELIVERED',
              },
            ],
          },
        };

        await pumpCard(
          tester,
          order: order,
          userRole: 'ADMIN',
          isArabic: true,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('تفاصيل مستحقات المتاجر والماليات'), findsOneWidget);
        expect(find.text('رسوم التوصيل'), findsOneWidget);
        // Delivery fee before 20% multi-vendor discount: 40 + 10 = 50.00
        expect(find.text('50.00 ج.م'), findsOneWidget);
        expect(find.text('خصم توصيل المتاجر المتعددة (20٪)'), findsOneWidget);
        expect(find.text('-10.00 ج.م'), findsOneWidget);
        expect(find.text('الخصم'), findsOneWidget);
        expect(find.text('-15.00 ج.م'), findsOneWidget);
        expect(find.text('إجمالي الطلب'), findsOneWidget);
        expect(find.text('325.00 ج.م'), findsOneWidget);
        expect(find.text('إجمالي عمولة المنصة (10٪)'), findsOneWidget);
        expect(find.text('-30.00 ج.م'), findsOneWidget);
        expect(find.text('إجمالي مستحقات المتاجر'), findsOneWidget);
        expect(find.text('270.00 ج.م'), findsOneWidget);
        expect(find.text('أرباح السائق'), findsOneWidget);
        expect(find.text('32.00 ج.م'), findsOneWidget);
      },
    );

    testWidgets(
      'VENDOR_MEMBER stays scoped to store subtotal, platform commission, and net payout only',
      (tester) async {
        final order = <String, dynamic>{
          'id': 'ord-vendor-1',
          'type': 'STANDARD',
          'subtotal': 265,
          'deliveryFee': 0,
          'discount': 0,
          'grandTotal': 265,
          'financials': {
            'viewRole': 'VENDOR',
            'storeSubtotal': 265,
            'commissionRate': 10,
            'commissionAmount': 27,
            'netPayout': 238,
            'isContracted': true,
          },
        };

        await pumpCard(
          tester,
          order: order,
          userRole: 'VENDOR_MEMBER',
          isArabic: true,
        );

        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('vendor_order_financial_receipt')), findsOneWidget);
        expect(find.text('إجمالي منتجات المتجر'), findsOneWidget);
        expect(find.text('265.00 ج.م'), findsOneWidget);
        expect(find.text('عمولة المنصة (10٪)'), findsOneWidget);
        expect(find.text('-27.00 ج.م'), findsOneWidget);
        expect(find.text('صافي مستحقات المتجر'), findsOneWidget);
        expect(find.text('238.00 ج.م'), findsOneWidget);
        expect(find.text('رسوم التوصيل'), findsNothing);
        expect(find.text('أرباح السائق'), findsNothing);
        expect(find.text('إجمالي ربح المنصة من التوصيل'), findsNothing);
      },
    );

    testWidgets(
      'SUPER_ADMIN sees platform delivery profit in standard and ride receipts while regular ADMIN does not',
      (tester) async {
        final standardOrder = <String, dynamic>{
          'id': 'ord-sa-1',
          'type': 'STANDARD',
          'subtotal': 200,
          'deliveryFee': 30,
          'discount': 0,
          'grandTotal': 230,
          'financials': {
            'viewRole': 'ADMIN',
            'cashToCollect': 230,
            'isPrepaid': false,
            'cashToPayStore': 180,
            'driverEarnings': 21,
            'platformDeliveryProfit': 6,
            'deliveryFee': 30,
            'storePayments': [
              {
                'vendorName': 'مطعم التجربة',
                'subtotal': 200,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 20,
                'cashToPay': 180,
                'status': 'DELIVERED',
              },
            ],
          },
        };

        // SUPER_ADMIN sees platform delivery profit
        await pumpCard(
          tester,
          order: standardOrder,
          userRole: 'SUPER_ADMIN',
          isArabic: true,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('إجمالي ربح المنصة من التوصيل'), findsOneWidget);
        expect(find.text('6.00 ج.م'), findsOneWidget);

        // Regular ADMIN does NOT see platform delivery profit even if present in map
        await pumpCard(
          tester,
          order: standardOrder,
          userRole: 'ADMIN',
          isArabic: true,
        );
        expect(find.text('إجمالي ربح المنصة من التوصيل'), findsNothing);

        // SUPER_ADMIN also sees platform delivery profit on Ride / Custom Delivery receipts
        final rideOrder = <String, dynamic>{
          'id': 'ord-ride-sa-1',
          'type': 'RIDE',
          'deliveryFee': 50,
          'grandTotal': 50,
          'financials': {
            'viewRole': 'ADMIN',
            'driverEarnings': 35,
            'platformDeliveryProfit': 10,
          },
        };
        await pumpCard(
          tester,
          order: rideOrder,
          userRole: 'SUPER_ADMIN',
          isArabic: false,
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Platform Delivery Profit'), findsOneWidget);
        expect(find.text('10.00 EGP'), findsOneWidget);
      },
    );

    testWidgets(
      'SUPER_ADMIN multi-vendor receipt displays 50 EGP gross fee, 10% multi-vendor discount (-5), 30 driver, 5 manager, and 10 platform profit',
      (tester) async {
        final mvOrder = <String, dynamic>{
          'id': 'ord-mv-50',
          'type': 'STANDARD',
          'isMultiVendor': true,
          'subtotal': 200,
          'deliveryFee': 45,
          'deliveryFeeBeforeDiscount': 50,
          'multiVendorDeliveryDiscountPercent': 10,
          'multiVendorDeliveryDiscountAmount': 5,
          'discount': 0,
          'grandTotal': 245,
          'financials': {
            'viewRole': 'ADMIN',
            'cashToCollect': 245,
            'isPrepaid': false,
            'cashToPayStore': 180,
            'driverEarnings': 30,
            'driverManagerCommission': 5,
            'platformDeliveryProfit': 10,
            'deliveryFee': 45,
            'deliveryFeeBeforeDiscount': 50,
            'multiVendorDeliveryDiscountPercent': 10,
            'multiVendorDeliveryDiscountAmount': 5,
            'storePayments': [
              {
                'vendorName': 'متجر 1',
                'subtotal': 100,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 10,
                'cashToPay': 90,
                'status': 'DELIVERED',
              },
              {
                'vendorName': 'متجر 2',
                'subtotal': 100,
                'isContracted': true,
                'commissionRate': 10,
                'commissionAmount': 10,
                'cashToPay': 90,
                'status': 'DELIVERED',
              },
            ],
          },
        };

        await pumpCard(
          tester,
          order: mvOrder,
          userRole: 'SUPER_ADMIN',
          isArabic: true,
        );

        expect(tester.takeException(), isNull);
        expect(find.text('رسوم التوصيل'), findsOneWidget);
        expect(find.text('50.00 ج.م'), findsOneWidget);
        expect(find.text('خصم توصيل المتاجر المتعددة (10٪)'), findsOneWidget);
        expect(find.text('-5.00 ج.م'), findsOneWidget);
        expect(find.text('أرباح السائق'), findsOneWidget);
        expect(find.text('30.00 ج.م'), findsOneWidget);
        expect(find.text('عمولة مسؤول السائقين'), findsOneWidget);
        expect(find.text('5.00 ج.م'), findsOneWidget);
        expect(find.text('إجمالي ربح المنصة من التوصيل'), findsOneWidget);
        expect(find.text('10.00 ج.م'), findsOneWidget);
      },
    );
  });
}

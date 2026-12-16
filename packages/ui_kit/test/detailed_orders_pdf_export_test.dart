import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:ui_kit/ui_kit.dart';

void main() {
  final sampleOrders = <DetailedOrderExportData>[
    DetailedOrderExportData(
      orderNumber: 'ORD-000125',
      orderTypeLabel: 'Standard',
      statusCode: 'DELIVERED',
      statusLabel: 'Delivered',
      createdAt: DateTime(2026, 12, 16, 10, 30),
      deliveredAt: DateTime(2026, 12, 16, 11, 5),
      customerName: 'Ahmed Ali',
      customerPhone: '+201012345678',
      deliveryAddress: 'Mansoura, Gehan St',
      storeNames: 'Alalfy Pharmacy + Blaban',
      driverNames: 'Mahmoud Hassan',
      driverPhone: '+201122334455',
      paymentMethodLabel: 'Cash on Delivery',
      paymentStatusLabel: 'Completed',
      distanceKm: 6.4,
      subtotal: 280,
      deliveryFee: 45,
      deliveryFeeBeforeDiscount: 50,
      multiVendorDiscountPercent: 10,
      multiVendorDiscountAmount: 5,
      serviceFee: 20,
      tax: 0,
      discount: 14,
      coinsUsed: 14,
      grandTotal: 331,
      platformCommission: 28,
      netVendorPayout: 252,
      driverEarnings: 31.5,
      driverManagerCommission: 4.5,
      platformDeliveryProfit: 9.0,
      vendorPortions: const [
        DetailedOrderVendorPortionExportData(
          storeName: 'Alalfy Pharmacy',
          branchName: 'Mansoura',
          status: 'Delivered',
          subtotal: 80,
          commissionRate: 10,
          commissionAmount: 8,
          netPayout: 72,
          isContracted: true,
        ),
        DetailedOrderVendorPortionExportData(
          storeName: 'Blaban',
          branchName: 'Mansoura',
          status: 'Delivered',
          subtotal: 200,
          commissionRate: 10,
          commissionAmount: 20,
          netPayout: 180,
          isContracted: true,
        ),
      ],
      items: const [
        DetailedOrderItemExportData(
          name: 'Maxilase Syrup',
          quantity: 1,
          unitPrice: 80,
          totalPrice: 80,
          storeName: 'Alalfy Pharmacy',
        ),
        DetailedOrderItemExportData(
          name: 'Kashtoota',
          variantName: 'Large',
          options: ['Pistachio', 'Lotus'],
          quantity: 2,
          unitPrice: 100,
          totalPrice: 200,
          storeName: 'Blaban',
        ),
      ],
    ),
    DetailedOrderExportData(
      orderNumber: 'ORD-000126',
      orderTypeLabel: 'Custom Delivery',
      statusCode: 'CANCELLED',
      statusLabel: 'Cancelled',
      createdAt: DateTime(2026, 12, 16, 12, 0),
      customerName: 'Sara Mohamed',
      pickupAddress: 'Tanta St',
      deliveryAddress: 'Gomhoria St',
      itemDetails: 'Important envelope',
      vehicleTypeLabel: 'Motorcycle',
      storeNames: '',
      paymentMethodLabel: 'InstaPay',
      paymentStatusLabel: 'Pending',
      subtotal: 0,
      deliveryFee: 35,
      grandTotal: 35,
      cancelReason: 'Customer cancelled',
    ),
  ];

  test('buildDetailedOrdersPdfBytes builds valid English LTR & Arabic RTL PDFs',
      () async {
    final font = pw.Font.helvetica();
    final bold = pw.Font.helveticaBold();

    final enBytes = await DataExportService.buildDetailedOrdersPdfBytes(
      reportTitle: "Today's Orders Report",
      periodLabel: '2026-12-16',
      entityName: 'Otlob Platform',
      orders: sampleOrders,
      isVendorScoped: false,
      isRtl: false,
      baseFont: font,
      boldFontOverride: bold,
    );
    expect(enBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(enBytes.take(4)), '%PDF');

    final arVendorBytes = await DataExportService.buildDetailedOrdersPdfBytes(
      reportTitle: 'Daily Orders Report',
      periodLabel: '2026-12-16',
      entityName: 'Alalfy Pharmacy',
      orders: [sampleOrders.first],
      isVendorScoped: true,
      isRtl: true,
      baseFont: font,
      boldFontOverride: bold,
    );
    expect(arVendorBytes.length, greaterThan(1000));
    expect(String.fromCharCodes(arVendorBytes.take(4)), '%PDF');

    final emptyBytes = await DataExportService.buildDetailedOrdersPdfBytes(
      reportTitle: 'Daily Orders Report',
      periodLabel: '2026-12-16',
      orders: const [],
      isVendorScoped: false,
      isRtl: false,
      baseFont: font,
      boldFontOverride: bold,
    );
    expect(emptyBytes.length, greaterThan(500));
  });

  testWidgets('StatisticsScreen shows Today\'s Orders PDF button and fires callback',
      (tester) async {
    DateTimeRange? capturedRange;

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        home: StatisticsScreen(
          config: StatisticsConfig(
            titleAr: 'إحصائيات المنصة',
            titleEn: 'Platform Statistics',
            chartTitleAr: 'اتجاه',
            chartTitleEn: 'Trend',
            tooltipSuffix: 'EGP',
            filenamePrefix: 'platform_stats',
            fetch: (period, {from, to}) async => const [],
            amount: (_) => 0,
            summary: const [],
            exportColumns: const [],
            rowDetails: (_) => const [],
            onExportOrdersPdf: (ctx, range) async {
              capturedRange = range;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text("Today's Orders PDF"), findsOneWidget);
    await tester.tap(find.text("Today's Orders PDF"));
    await tester.pumpAndSettle();
    expect(capturedRange, isNotNull);
  });
}

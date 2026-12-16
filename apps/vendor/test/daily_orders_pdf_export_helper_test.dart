import 'package:flutter_test/flutter_test.dart';
import 'package:vendor/features/wallet/presentation/daily_orders_pdf_export_helper.dart';

void main() {
  final multiVendorOrder = <String, dynamic>{
    'id': 'ord-1',
    'orderNumber': 'ORD-000501',
    'type': 'STANDARD',
    'status': 'DELIVERED',
    'createdAt': '2026-12-16T10:15:00.000Z',
    'actualDeliveryTime': '2026-12-16T10:52:00.000Z',
    'paymentMethod': 'CASH_ON_DELIVERY',
    'paymentStatus': 'COMPLETED',
    'deliveryAddress': 'Mansoura, Gehan St',
    'distanceKm': 5.8,
    'subtotal': 280,
    'deliveryFee': 45,
    'multiVendorDeliveryDiscountPercent': 10,
    'multiVendorDeliveryDiscountAmount': 5,
    'serviceFee': 20,
    'tax': 0,
    'driverBonusFee': 0,
    'discount': 14,
    'coinsUsed': 14,
    'upfrontAmount': 0,
    'grandTotal': 331,
    'customer': {
      'user': {'name': 'Belal', 'phone': '+201001112223'},
    },
    'vendorFulfillments': [
      {
        'id': 'ff-1',
        'vendorId': 'v-1',
        'status': 'DELIVERED',
        'subtotal': 80,
        'commissionRate': 10,
        'isContracted': true,
        'vendor': {'storeName': 'Alalfy Pharmacy', 'storeNameAr': 'صيدلية الألفي'},
        'vendorBranch': {'name': 'Mansoura', 'nameAr': 'المنصورة'},
      },
      {
        'id': 'ff-2',
        'vendorId': 'v-2',
        'status': 'DELIVERED',
        'subtotal': 200,
        'commissionRate': 10,
        'isContracted': true,
        'vendor': {'storeName': 'Blaban', 'storeNameAr': 'بلبن'},
        'vendorBranch': {'name': 'Mansoura', 'nameAr': 'المنصورة'},
      },
    ],
    'deliveryGroups': [
      {
        'primaryDriver': {
          'user': {'name': 'Kareem Driver', 'phone': '+201122334455'},
        },
      },
    ],
    'items': [
      {
        'fulfillmentId': 'ff-1',
        'productName': 'Maxilase',
        'quantity': 1,
        'unitPrice': 80,
        'totalPrice': 80,
        'product': {'name': 'Maxilase', 'nameAr': 'ماكسيلاز'},
      },
      {
        'fulfillmentId': 'ff-2',
        'productName': 'Kashtoota',
        'variantName': 'Large',
        'quantity': 2,
        'unitPrice': 100,
        'totalPrice': 200,
        'product': {'name': 'Kashtoota', 'nameAr': 'قشطوطة'},
        'variant': {'name': 'Large', 'nameAr': 'كبير'},
        'selectedOptions': [
          {
            'optionName': 'Pistachio',
            'option': {'name': 'Pistachio', 'nameAr': 'فستق'},
          },
        ],
      },
    ],
    'financials': {
      'driverEarnings': 31.5,
      'driverManagerCommission': 4.5,
      'platformDeliveryProfit': 9.0,
      'cashToPayStore': 252,
      'storePayments': [
        {
          'fulfillmentId': 'ff-1',
          'vendorId': 'v-1',
          'status': 'DELIVERED',
          'subtotal': 80,
          'isContracted': true,
          'commissionRate': 10,
          'commissionAmount': 8,
          'cashToPay': 72,
        },
        {
          'fulfillmentId': 'ff-2',
          'vendorId': 'v-2',
          'status': 'DELIVERED',
          'subtotal': 200,
          'isContracted': true,
          'commissionRate': 10,
          'commissionAmount': 20,
          'cashToPay': 180,
        },
      ],
    },
  };

  test('maps multi-vendor order accurately in Arabic and English', () {
    final ar = DailyOrdersPdfExportHelper.mapOrder(
      multiVendorOrder,
      isArabic: true,
      isVendorScoped: false,
    );
    expect(ar.orderNumber, 'ORD-000501');
    expect(ar.statusLabel, 'تم التوصيل');
    expect(ar.storeNames, 'صيدلية الألفي + بلبن');
    expect(ar.driverNames, 'Kareem Driver');
    expect(ar.paymentMethodLabel, 'نقداً عند الاستلام');
    expect(ar.paymentStatusLabel, 'مدفوع');
    expect(ar.items.length, 2);
    expect(ar.items[1].name, 'قشطوطة');
    expect(ar.items[1].variantName, 'كبير');
    expect(ar.items[1].options, ['فستق']);
    expect(ar.deliveryFeeBeforeDiscount, 50);
    expect(ar.deliveryFee, 45);
    expect(ar.multiVendorDiscountAmount, 5);
    expect(ar.platformCommission, 28);
    expect(ar.netVendorPayout, 252);
    expect(ar.driverEarnings, 31.5);
    expect(ar.driverManagerCommission, 4.5);
    expect(ar.platformDeliveryProfit, 9.0);

    final en = DailyOrdersPdfExportHelper.mapOrder(
      multiVendorOrder,
      isArabic: false,
      isVendorScoped: false,
    );
    expect(en.statusLabel, 'Delivered');
    expect(en.storeNames, 'Alalfy Pharmacy + Blaban');
    expect(en.paymentMethodLabel, 'Cash on Delivery');
    expect(en.items[1].name, 'Kashtoota');
    expect(en.items[1].variantName, 'Large');
    expect(en.items[1].options, ['Pistachio']);
  });

  test('maps vendor-scoped order financials accurately', () {
    final vendorOrder = <String, dynamic>{
      'orderNumber': 'ORD-000502',
      'type': 'STANDARD',
      'status': 'DELIVERED',
      'paymentMethod': 'INSTAPAY',
      'paymentStatus': 'COMPLETED',
      'subtotal': 150,
      'grandTotal': 185,
      'financials': {
        'viewRole': 'VENDOR',
        'subtotal': 150,
        'commissionAmount': 15,
        'netPayout': 135,
      },
    };
    final mapped = DailyOrdersPdfExportHelper.mapOrder(
      vendorOrder,
      isArabic: false,
      isVendorScoped: true,
    );
    expect(mapped.subtotal, 150);
    expect(mapped.platformCommission, 15);
    expect(mapped.netVendorPayout, 135);
    expect(mapped.paymentMethodLabel, 'InstaPay');
  });
}

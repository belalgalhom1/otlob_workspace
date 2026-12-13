import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/orders/presentation/widgets/multi_vendor_fulfillments_section.dart';

void main() {
  Widget buildSection(Map<String, dynamic> order) {
    final fulfillment = {
      'id': 'f-1',
      'status': 'ACCEPTED',
      'subtotal': 120,
      'vendor': {
        'id': 'v-1',
        'storeName': 'Store A',
        'storeNameAr': 'متجر أ',
      },
      'items': [
        {
          'id': 'i-1',
          'productName': 'Meal',
          'quantity': 1,
          'unitPrice': 120,
          'totalPrice': 120,
        },
      ],
    };
    return MaterialApp(
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: SingleChildScrollView(
          child: MultiVendorFulfillmentsSection(
            order: order,
            fulfillments: [fulfillment],
            allItems: const [],
            isArabic: false,
            userRole: 'SUPER_ADMIN',
            canManageVendors: true,
            canManageOrders: true,
            statusBadgeBuilder: (status, _) => Text(status),
            onCallStore: (_) {},
            onViewPhoto: (_) {},
            onAcceptFulfillment: (_) {},
            onRejectFulfillment: (_, _) {},
            onStartPreparing: (_) {},
            onMarkReady: (_) {},
          ),
        ),
      ),
    );
  }

  testWidgets(
    'allows Start Preparing on pay-on-arrival MOBILE_WALLET order when DRIVER_ASSIGNED and upfrontAmount == 0',
    (tester) async {
      await tester.pumpWidget(
        buildSection({
          'id': 'ord-1',
          'status': 'DRIVER_ASSIGNED',
          'paymentMethod': 'MOBILE_WALLET',
          'paymentStatus': 'PENDING',
          'upfrontAmount': 0,
        }),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start Preparing This Store Items'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'holds Start Preparing when upfrontAmount > 0 or status == PENDING_PAYMENT until payment is COMPLETED',
    (tester) async {
      await tester.pumpWidget(
        buildSection({
          'id': 'ord-2',
          'status': 'DRIVER_ASSIGNED',
          'paymentMethod': 'MOBILE_WALLET',
          'paymentStatus': 'PENDING',
          'upfrontAmount': 50,
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start Preparing This Store Items'), findsNothing);

      await tester.pumpWidget(
        buildSection({
          'id': 'ord-3',
          'status': 'PENDING_PAYMENT',
          'paymentMethod': 'MOBILE_WALLET',
          'paymentStatus': 'PENDING',
          'upfrontAmount': 0,
        }),
      );
      await tester.pumpAndSettle();
      expect(find.text('Start Preparing This Store Items'), findsNothing);
    },
  );
}

import 'package:flutter_test/flutter_test.dart';
import 'package:core/core.dart';

void main() {
  group('OrderTypeHelper', () {
    test('distinguishes RIDE, CUSTOM_DELIVERY, and STANDARD explicitly', () {
      expect(OrderTypeHelper.resolve({'type': 'RIDE'}), AppOrderType.ride);
      expect(
        OrderTypeHelper.resolve({'type': 'CUSTOM_DELIVERY'}),
        AppOrderType.customDelivery,
      );
      expect(
        OrderTypeHelper.resolve({'type': 'STANDARD'}),
        AppOrderType.standard,
      );
      expect(OrderTypeHelper.isRide({'type': 'RIDE', 'pickupAddress': 'A'}), isTrue);
      expect(
        OrderTypeHelper.isCustomDelivery({'type': 'RIDE', 'pickupAddress': 'A'}),
        isFalse,
      );
    });

    test('requires proof photos for STANDARD and CUSTOM_DELIVERY, never for RIDE', () {
      expect(OrderTypeHelper.requiresOrderPhotos({'type': 'STANDARD'}), isTrue);
      expect(
        OrderTypeHelper.requiresOrderPhotos({'type': 'CUSTOM_DELIVERY'}),
        isTrue,
      );
      expect(OrderTypeHelper.requiresOrderPhotos({'type': 'RIDE'}), isFalse);
      expect(OrderTypeHelper.requiresOrderPhotos('RIDE'), isFalse);
    });

    test('hides activity log for RIDE and store fulfillment sections for non-standard', () {
      expect(OrderTypeHelper.shouldShowActivityLogOnTracking('RIDE'), isFalse);
      expect(
        OrderTypeHelper.shouldShowActivityLogOnTracking('CUSTOM_DELIVERY'),
        isTrue,
      );
      expect(OrderTypeHelper.shouldShowActivityLogOnTracking('STANDARD'), isTrue);

      expect(OrderTypeHelper.shouldShowStoreFulfillmentSections('RIDE'), isFalse);
      expect(
        OrderTypeHelper.shouldShowStoreFulfillmentSections('CUSTOM_DELIVERY'),
        isFalse,
      );
      expect(
        OrderTypeHelper.shouldShowStoreFulfillmentSections('STANDARD'),
        isTrue,
      );
    });

    test('formats customer card titles and status labels cleanly in EN and AR', () {
      final rideOrder = {'type': 'RIDE', 'status': 'PICKED_UP'};
      expect(
        OrderTypeHelper.customerCardTitle(
          rideOrder,
          isArabic: false,
          vendorFallback: 'Vendor',
        ),
        'Ride',
      );
      expect(
        OrderTypeHelper.customerCardTitle(
          rideOrder,
          isArabic: true,
          vendorFallback: 'البائع',
        ),
        'رحلة',
      );
      expect(
        OrderTypeHelper.customerStatusLabel(
          AppOrderType.ride,
          'PICKED_UP',
          isArabic: false,
        ),
        'Ride in Progress',
      );
      expect(
        OrderTypeHelper.customerStatusLabel(
          AppOrderType.ride,
          'PICKED_UP',
          isArabic: true,
        ),
        'الرحلة قيد التنفيذ',
      );
      expect(
        OrderTypeHelper.customerStatusLabel(
          AppOrderType.customDelivery,
          'PENDING',
          isArabic: true,
        ),
        'تم إرسال الطلب',
      );
    });

    test('OrderActivityHelper translates backend Ride transition notes', () {
      expect(
        OrderActivityHelper.formatEventNote(
          'Ride 1: READY_FOR_PICKUP → PICKED_UP',
          isArabic: true,
        ),
        'بدأت الرحلة',
      );
      expect(
        OrderActivityHelper.formatEventNote(
          'Ride 1: PICKED_UP → DELIVERED',
          isArabic: true,
        ),
        'اكتملت الرحلة',
      );
    });
  });

  group('OrderTypeHelper multi-vendor farthest-to-nearest steps', () {
    Map<String, dynamic> buildMultiVendorOrder({
      required String status,
      bool includeDeliveryGroups = true,
      bool stop1PickedUp = false,
      bool stop2PickedUp = false,
      bool stop3PickedUp = false,
    }) {
      return {
        'id': 'ord-mv-1',
        'type': 'STANDARD',
        'status': status,
        'deliveryLocation': {
          'type': 'Point',
          'coordinates': [31.2000, 30.0000], // Customer
        },
        if (includeDeliveryGroups)
          'deliveryGroups': [
            {
              'id': 'grp-1',
              'sequence': 1,
              'status': status,
              'items': [
                {'fulfillmentId': 'ff-far', 'sequence': 1},
                {'fulfillmentId': 'ff-mid', 'sequence': 2},
                {'fulfillmentId': 'ff-near', 'sequence': 3},
              ],
            },
          ],
        // Intentionally out-of-order in payload
        'vendorFulfillments': [
          {
            'id': 'ff-near',
            'vendorId': 'v-near',
            'status': stop3PickedUp ? 'PICKED_UP' : 'READY_FOR_PICKUP',
            if (stop3PickedUp) 'pickedUpAt': '2026-12-05T10:15:00Z',
            'vendor': {'storeName': 'Near Cafe', 'storeNameAr': 'كافيه قريب'},
            'vendorBranch': {
              'name': 'Near Branch',
              'location': {'type': 'Point', 'coordinates': [31.2100, 30.0000]}, // ~1 km
            },
          },
          {
            'id': 'ff-far',
            'vendorId': 'v-far',
            'status': stop1PickedUp ? 'PICKED_UP' : 'READY_FOR_PICKUP',
            if (stop1PickedUp) 'pickedUpAt': '2026-12-05T10:05:00Z',
            'vendor': {'storeName': 'Far Grill', 'storeNameAr': 'مشويات بعيد'},
            'vendorBranch': {
              'name': 'Far Branch',
              'location': {'type': 'Point', 'coordinates': [31.3500, 30.0000]}, // ~14.4 km
            },
          },
          {
            'id': 'ff-mid',
            'vendorId': 'v-mid',
            'status': stop2PickedUp ? 'PICKED_UP' : 'PREPARING',
            if (stop2PickedUp) 'pickedUpAt': '2026-12-05T10:10:00Z',
            'vendor': {'storeName': 'Mid Bakery', 'storeNameAr': 'مخبز وسط'},
            'vendorBranch': {
              'name': 'Mid Branch',
              'location': {'type': 'Point', 'coordinates': [31.2600, 30.0000]}, // ~5.8 km
            },
          },
        ],
      };
    }

    test('orders stops farthest -> middle -> nearest via backend sequence and distance fallback', () {
      final withGroups = buildMultiVendorOrder(
        status: 'READY_FOR_PICKUP',
        includeDeliveryGroups: true,
      );
      final stopsWithGroups = OrderTypeHelper.orderedVendorStops(
        withGroups,
        isArabic: false,
      );
      expect(
        stopsWithGroups.map((s) => s.fulfillmentId).toList(),
        ['ff-far', 'ff-mid', 'ff-near'],
      );
      expect(stopsWithGroups.map((s) => s.sequence).toList(), [1, 2, 3]);
      expect(
        stopsWithGroups[0].stopRoleBadge(totalStops: 3, isArabic: false),
        'Farthest',
      );
      expect(
        stopsWithGroups[2].stopRoleBadge(totalStops: 3, isArabic: false),
        'Nearest',
      );

      final withoutGroups = buildMultiVendorOrder(
        status: 'READY_FOR_PICKUP',
        includeDeliveryGroups: false,
      );
      final stopsFallback = OrderTypeHelper.orderedVendorStops(
        withoutGroups,
        isArabic: true,
      );
      expect(
        stopsFallback.map((s) => s.fulfillmentId).toList(),
        ['ff-far', 'ff-mid', 'ff-near'],
      );
      expect(
        stopsFallback[0].stopRoleBadge(totalStops: 3, isArabic: true),
        'الأبعد',
      );
      expect(
        stopsFallback[2].stopRoleBadge(totalStops: 3, isArabic: true),
        'الأقرب',
      );
    });

    test('progressSteps expands every vendor stop farthest -> nearest before To Customer and Delivered', () {
      final order = buildMultiVendorOrder(status: 'READY_FOR_PICKUP');
      final steps = OrderTypeHelper.progressSteps(
        AppOrderType.standard,
        isArabic: false,
        order: order,
      );

      expect(
        steps.map((s) => s.key).toList(),
        [
          'PENDING',
          'ACCEPTED',
          'LOOKING_FOR_DRIVER',
          'DRIVER_ASSIGNED',
          'PREPARING',
          'READY_FOR_PICKUP',
          'PICKUP_STOP_1',
          'PICKUP_STOP_2',
          'PICKUP_STOP_3',
          'PICKED_UP',
          'DELIVERED',
        ],
      );
      expect(steps[6].label, '1. Far Grill');
      expect(steps[6].subtitle, 'Farthest');
      expect(steps[7].label, '2. Mid Bakery');
      expect(steps[8].label, '3. Near Cafe');
      expect(steps[8].subtitle, 'Nearest');
      expect(steps[9].label, 'To Customer');
      expect(steps[10].label, 'Delivered');
    });

    test('currentProgressStepIndex advances stop-by-stop and never jumps to Customer until all stops are collected', () {
      final readyOrder = buildMultiVendorOrder(status: 'READY_FOR_PICKUP');
      expect(
        OrderTypeHelper.currentProgressStepIndex(
          AppOrderType.standard,
          'READY_FOR_PICKUP',
          order: readyOrder,
        ),
        5, // Ready (before Stop 1)
      );

      // Stop 1 (Farthest) collected -> Stop 2 active (index 7), NOT To Customer (index 9)
      final afterStop1 = buildMultiVendorOrder(
        status: 'PARTIALLY_PICKED_UP',
        stop1PickedUp: true,
      );
      expect(
        OrderTypeHelper.currentProgressStepIndex(
          AppOrderType.standard,
          'PARTIALLY_PICKED_UP',
          order: afterStop1,
        ),
        7,
      );
      expect(
        OrderTypeHelper.activeProgressStatusLabel(
          AppOrderType.standard,
          'PARTIALLY_PICKED_UP',
          isArabic: false,
          order: afterStop1,
        ),
        'Collected 1/3 • Next: Mid Bakery',
      );

      // Stops 1 & 2 collected -> Stop 3 (Nearest) active (index 8)
      final afterStop2 = buildMultiVendorOrder(
        status: 'PARTIALLY_PICKED_UP',
        stop1PickedUp: true,
        stop2PickedUp: true,
      );
      expect(
        OrderTypeHelper.currentProgressStepIndex(
          AppOrderType.standard,
          'PARTIALLY_PICKED_UP',
          order: afterStop2,
        ),
        8,
      );

      // All 3 stops collected -> To Customer active (index 9)
      final allPicked = buildMultiVendorOrder(
        status: 'PICKED_UP',
        stop1PickedUp: true,
        stop2PickedUp: true,
        stop3PickedUp: true,
      );
      expect(
        OrderTypeHelper.currentProgressStepIndex(
          AppOrderType.standard,
          'PICKED_UP',
          order: allPicked,
        ),
        9,
      );
      expect(
        OrderTypeHelper.activeProgressStatusLabel(
          AppOrderType.standard,
          'PICKED_UP',
          isArabic: true,
          order: allPicked,
        ),
        'تم استلام كل الأصناف (3/3) • في الطريق للعميل',
      );

      // Delivered -> final index (10)
      expect(
        OrderTypeHelper.currentProgressStepIndex(
          AppOrderType.standard,
          'DELIVERED',
          order: allPicked,
        ),
        10,
      );
    });
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:otlob_customer/features/home/presentation/providers/customer_location_provider.dart';
import 'package:otlob_customer/features/home/presentation/widgets/vendor_card_helpers.dart';
import 'package:otlob_customer/features/profile/presentation/providers/delivery_address_provider.dart';

Position _pos(double lat, double lng) {
  return Position(
    longitude: lng,
    latitude: lat,
    timestamp: DateTime(2026, 12, 14, 12, 0),
    accuracy: 10,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  group('extractEffectiveAddressLocation', () {
    test('parses GeoJSON Point map [lng, lat] correctly', () {
      final loc = extractEffectiveAddressLocation({
        'address': 'ميت بدر خميس',
        'location': {
          'type': 'Point',
          'coordinates': [31.3397, 31.0369],
        },
      });

      expect(loc, isNotNull);
      expect(loc!.lat, closeTo(31.0369, 1e-6));
      expect(loc.lng, closeTo(31.3397, 1e-6));
      expect(loc.isGps, isFalse);
      expect(loc.addressLabel, 'ميت بدر خميس');
    });

    test('parses flat [lng, lat] list correctly', () {
      final loc = extractEffectiveAddressLocation({
        'address': 'Home',
        'location': [31.3409, 31.0377],
      });

      expect(loc, isNotNull);
      expect(loc!.lat, closeTo(31.0377, 1e-6));
      expect(loc.lng, closeTo(31.3409, 1e-6));
    });

    test('rejects missing, zero, or out-of-range coordinates', () {
      expect(extractEffectiveAddressLocation(null), isNull);
      expect(extractEffectiveAddressLocation({'location': [0, 0]}), isNull);
      expect(
        extractEffectiveAddressLocation({
          'location': {'type': 'Point', 'coordinates': [0.0, 0.0]},
        }),
        isNull,
      );
      expect(
        extractEffectiveAddressLocation({'location': [31.34, 95.0]}),
        isNull,
      );
      expect(
        extractEffectiveAddressLocation({'location': [200.0, 31.03]}),
        isNull,
      );
    });
  });

  group('effectiveCustomerLocationProvider', () {
    test('uses saved delivery address directly without querying device GPS', () async {
      final container = ProviderContainer(
        overrides: [
          activeDeliveryAddressProvider.overrideWithValue({
            'id': 'addr-1',
            'address': 'المنصورة',
            'location': {
              'type': 'Point',
              'coordinates': [31.38649, 31.03757],
            },
          }),
        ],
      );
      addTearDown(container.dispose);

      final loc = await container.read(effectiveCustomerLocationProvider.future);
      expect(loc, isNotNull);
      expect(loc!.isGps, isFalse);
      expect(loc.lat, closeTo(31.03757, 1e-6));
      expect(loc.lng, closeTo(31.38649, 1e-6));
      expect(loc.addressLabel, 'المنصورة');
    });

    test('returns null when no saved address exists instead of falling back to device GPS', () async {
      final container = ProviderContainer(
        overrides: [
          activeDeliveryAddressProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      final loc = await container.read(effectiveCustomerLocationProvider.future);
      expect(loc, isNull);
    });
  });

  group('resolveFreshDevicePosition', () {
    test('prefers fresh getCurrentPosition over stale getLastKnownPosition', () async {
      var lastKnownCalled = false;
      final result = await resolveFreshDevicePosition(
        getCurrentPosition: () async => _pos(31.0369, 31.3397),
        getLastKnownPosition: () async {
          lastKnownCalled = true;
          return _pos(30.9995, 31.4120); // stale 8 km away
        },
      );

      expect(result, isNotNull);
      expect(result!.latitude, closeTo(31.0369, 1e-6));
      expect(result.longitude, closeTo(31.3397, 1e-6));
      expect(lastKnownCalled, isFalse);
    });

    test('falls back to getLastKnownPosition when live getCurrentPosition fails', () async {
      final result = await resolveFreshDevicePosition(
        getCurrentPosition: () async => throw Exception('GPS timeout'),
        getLastKnownPosition: () async => _pos(31.0353, 31.3395),
      );

      expect(result, isNotNull);
      expect(result!.latitude, closeTo(31.0353, 1e-6));
      expect(result.longitude, closeTo(31.3395, 1e-6));
    });

    test('returns null when both live and cached fixes are unavailable or (0, 0)', () async {
      final result = await resolveFreshDevicePosition(
        getCurrentPosition: () async => _pos(0, 0),
        getLastKnownPosition: () async => null,
      );

      expect(result, isNull);
    });
  });

  group('formatVendorDistance', () {
    test('displays meters when under 1 km', () {
      expect(formatVendorDistance(0.1, isAr: true), '100 م');
      expect(formatVendorDistance(0.1, isAr: false), '100 m');
      expect(formatVendorDistance(0.2, isAr: true), '200 م');
      expect(formatVendorDistance(0.24, isAr: true), '240 م');
      expect(formatVendorDistance(0.9, isAr: false), '900 m');
      expect(formatVendorDistance(0.9999, isAr: true), '1.0 كم');
    });

    test('preserves 2-decimal precision for km + meters while keeping 100m steps clean', () {
      expect(formatVendorDistance(7.96, isAr: true), '7.96 كم');
      expect(formatVendorDistance(8.02, isAr: true), '8.02 كم');
      expect(formatVendorDistance(8.0, isAr: true), '8.0 كم');
      expect(formatVendorDistance(8.1, isAr: true), '8.1 كم');
      expect(formatVendorDistance(8.2, isAr: false), '8.2 km');
      expect(formatVendorDistance(12.6, isAr: true), '12.6 كم');
    });

    test('returns null for invalid or negative distances', () {
      expect(formatVendorDistance(null, isAr: true), isNull);
      expect(formatVendorDistance(-1, isAr: true), isNull);
      expect(formatVendorDistance(double.nan, isAr: false), isNull);
    });
  });
}

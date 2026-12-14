import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter/foundation.dart';
import '../../../profile/presentation/providers/delivery_address_provider.dart';

class EffectiveLocation {
  final double lat;
  final double lng;
  final bool isGps;
  final String? addressLabel;

  const EffectiveLocation({
    required this.lat,
    required this.lng,
    required this.isGps,
    this.addressLabel,
  });
}

/// Extracts a valid GeoJSON `[longitude, latitude]` coordinate pair from a
/// saved customer delivery address map. Returns `null` when missing, non-finite,
/// out-of-bounds, or `(0, 0)`.
EffectiveLocation? extractEffectiveAddressLocation(
  Map<String, dynamic>? activeAddress,
) {
  if (activeAddress == null) return null;
  final locationData = activeAddress['location'];
  List<double> coords = [];
  if (locationData is List && locationData.length >= 2) {
    final lng = (locationData[0] as num?)?.toDouble();
    final lat = (locationData[1] as num?)?.toDouble();
    if (lng != null && lat != null) {
      coords = [lng, lat];
    }
  } else if (locationData is Map && locationData['coordinates'] is List) {
    final list = locationData['coordinates'] as List<dynamic>;
    if (list.length >= 2) {
      final lng = (list[0] as num?)?.toDouble();
      final lat = (list[1] as num?)?.toDouble();
      if (lng != null && lat != null) {
        coords = [lng, lat];
      }
    }
  }

  if (coords.length != 2) return null;
  final lng = coords[0];
  final lat = coords[1];
  if (!lat.isFinite || !lng.isFinite) return null;
  if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
  if (lat == 0 && lng == 0) return null;

  // GeoJSON standard is [longitude, latitude]
  return EffectiveLocation(
    lng: lng,
    lat: lat,
    isGps: false,
    addressLabel: activeAddress['address'] as String?,
  );
}

/// Resolves a live device GPS fix, always preferring a fresh
/// [getCurrentPosition] reading over a potentially stale cached
/// [getLastKnownPosition]. Falls back to [getLastKnownPosition] only when the
/// live fix fails or times out.
Future<Position?> resolveFreshDevicePosition({
  required Future<Position?> Function() getCurrentPosition,
  required Future<Position?> Function() getLastKnownPosition,
}) async {
  try {
    final fresh = await getCurrentPosition();
    if (fresh != null &&
        fresh.latitude.isFinite &&
        fresh.longitude.isFinite &&
        !(fresh.latitude == 0 && fresh.longitude == 0)) {
      return fresh;
    }
  } catch (_) {
    // Fall back to cached last-known position below.
  }

  try {
    final cached = await getLastKnownPosition();
    if (cached != null &&
        cached.latitude.isFinite &&
        cached.longitude.isFinite &&
        !(cached.latitude == 0 && cached.longitude == 0)) {
      return cached;
    }
  } catch (_) {
    return null;
  }
  return null;
}

final effectiveCustomerLocationProvider = FutureProvider<EffectiveLocation?>((ref) async {
  // Tier 1: Active saved delivery address in profile
  final activeAddress = ref.watch(activeDeliveryAddressProvider);
  final addressLocation = extractEffectiveAddressLocation(activeAddress);
  if (addressLocation != null) {
    return addressLocation;
  }

  // Tier 2: Live device GPS (prefer fresh fix; fall back to last-known only on error/timeout)
  try {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (serviceEnabled) {
      final permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final pos = await resolveFreshDevicePosition(
          getCurrentPosition: () => Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 5),
            ),
          ),
          getLastKnownPosition: () => Geolocator.getLastKnownPosition(),
        );

        if (pos != null) {
          return EffectiveLocation(
            lat: pos.latitude,
            lng: pos.longitude,
            isGps: true,
            addressLabel: null,
          );
        }
      }
    }
  } catch (e) {
    debugPrint('Device location check failed: $e');
  }

  // Tier 3: No address & GPS unavailable -> return null (backend falls back to popularity/open stores)
  return null;
});

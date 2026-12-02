import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:data/providers.dart';
import 'package:core/core.dart';
import 'home_state.dart';
import 'customer_location_provider.dart';
import 'package:flutter/foundation.dart';

part 'home_controller.g.dart';

/// Keeps only vendors inside the customer's zone when the customer has a
/// resolved location.
///
/// The backend (`GET /vendors?lat=...&lng=...`) is the authoritative source of
/// truth and returns only in-zone vendors with `inCustomerZone: true`. This
/// guard also protects older/unrestarted backend responses that still return
/// `inCustomerZone: false` items.
List<Map<String, dynamic>> filterVendorsForCustomerZone(
  List<Map<String, dynamic>> vendors, {
  required bool hasCustomerLocation,
}) {
  if (!hasCustomerLocation) return vendors;
  return vendors.where((v) {
    final inZone = v['inCustomerZone'];
    if (inZone is bool) return inZone;
    final nestedInZone = v['_proximity'] is Map
        ? (v['_proximity'] as Map)['inCustomerZone']
        : null;
    if (nestedInZone is bool) return nestedInZone;
    return true;
  }).toList();
}

@riverpod
class HomeController extends _$HomeController {
  @override
  FutureOr<HomeData> build() async {
    final effectiveLocation = await ref.watch(effectiveCustomerLocationProvider.future);
    return loadDashboardData(effectiveLocation: effectiveLocation);
  }

  Future<HomeData> loadDashboardData({EffectiveLocation? effectiveLocation}) async {
    final verticalsRepo = ref.read(sharedVerticalsRepositoryProvider);
    final vendorsRepo = ref.read(customerVendorsRepositoryProvider);
    final promotionsRepo = ref.read(customerPromotionsRepositoryProvider);
    final offersRepo = ref.read(customerOffersRepositoryProvider);

    try {
      final results = await Future.wait([
        verticalsRepo.getActiveVerticals().catchError((e) { debugPrint('Verticals error: $e'); return []; }),
        vendorsRepo.getVendors(
          limit: 50,
          lat: effectiveLocation?.lat,
          lng: effectiveLocation?.lng,
        ).catchError((e) { debugPrint('Vendors error: $e'); return []; }),
        promotionsRepo.getPromotions().catchError((e) { debugPrint('Promotions error: $e'); return []; }),
        offersRepo.getOffers().catchError((e) { debugPrint('Offers error: $e'); return []; }),
      ]);

      final resp0 = results[0];
      final resp1 = results[1];
      final resp2 = results[2];
      final resp3 = results[3];

      List<dynamic> verticalsData = [];
      if (resp0 is List) {
        verticalsData = resp0;
      } else if (resp0 is Map && resp0['data'] is List) {
        verticalsData = resp0['data'];
      }

      List<dynamic> vendorsData = [];
      if (resp1 is List) {
        vendorsData = resp1;
      } else if (resp1 is Map) {
        if (resp1.containsKey('vendors') && resp1['vendors'] is List) {
          vendorsData = resp1['vendors'];
        } else if (resp1.containsKey('data') && resp1['data'] is List) {
          vendorsData = resp1['data'];
        } else if (resp1.containsKey('data') && resp1['data'] is Map && resp1['data']['vendors'] is List) {
          vendorsData = resp1['data']['vendors'];
        }
      }

      // Map verticals to categories
      final categories = verticalsData.map((v) {
        final Map<String, dynamic> vert = Map<String, dynamic>.from(v as Map);
        return {
          'id': vert['id'],
          'name': vert['name'],
          'nameAr': vert['nameAr'],
          'iconUrl': vert['iconUrl'],
          'type': vert['slug'],
        };
      }).toList();

      // Add "All" category at the beginning
      categories.insert(0, {'id': 'all', 'name': 'All', 'nameAr': 'الكل', 'type': 'all'});

      // Map vendors and enforce strict customer-zone visibility
      final mappedVendors = vendorsData.map((v) {
        final Map<String, dynamic> vendor = Map<String, dynamic>.from(v as Map);
        // Map backend fields to frontend expectations
        vendor['name'] = vendor['storeName'];
        vendor['nameAr'] = vendor['storeNameAr'];
        vendor['image'] = vendor['coverImage'] ?? vendor['logo'];
        vendor['logo'] = vendor['logo'];
        vendor['coverImage'] = vendor['coverImage'];
        vendor['vendor'] = vendor['description'];
        vendor['vendorAr'] = vendor['descriptionAr'];
        vendor['type'] = vendor['vertical']?['slug'] ?? 'other';
        return vendor;
      }).toList();

      final hasCustomerLocation = effectiveLocation != null;
      final vendors = filterVendorsForCustomerZone(
        mappedVendors,
        hasCustomerLocation: hasCustomerLocation,
      );
      final inZoneVendorIds = vendors
          .map((v) => v['id']?.toString().trim() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet();

      List<dynamic> promotionsData = [];
      if (resp2 is List) {
        promotionsData = resp2;
      } else if (resp2 is Map && resp2['data'] is List) {
        promotionsData = resp2['data'];
      }
      
      final promotions = promotionsData
          .map((p) {
            final Map<String, dynamic> promo = Map<String, dynamic>.from(p as Map);
            return {
              'id': promo['id'],
              'title': promo['title'],
              'titleAr': promo['titleAr'],
              'description': promo['description'],
              'descriptionAr': promo['descriptionAr'],
              'imageUrl': promo['imageUrl'],
              'type': promo['type'],
              'vendorId': promo['vendorId'],
              'productId': promo['productId'],
              'verticalId': promo['verticalId'] ?? promo['vertical']?['id'],
              'verticalSlug': promo['vertical']?['slug'],
              'externalUrl': promo['externalUrl'],
            };
          })
          .where((promo) {
            if (!hasCustomerLocation) return true;
            final vendorId = promo['vendorId']?.toString().trim() ?? '';
            // Keep general platform banners (no vendorId) and only vendor promos in customer's zone.
            return vendorId.isEmpty || inZoneVendorIds.contains(vendorId);
          })
          .toList();

      List<dynamic> offersData = [];
      if (resp3 is List) {
        offersData = resp3;
      } else if (resp3 is Map && resp3['data'] is List) {
        offersData = resp3['data'];
      }

      final offers = offersData
          .map((o) {
            final Map<String, dynamic> offer = Map<String, dynamic>.from(o as Map);
            return {
              'id': offer['id'],
              'originalPrice': offer['originalPrice'],
              'offerPrice': offer['offerPrice'],
              'vendorId': offer['vendorId'],
              'productId': offer['productId'],
              'variantId': offer['variantId'],
              'verticalId': offer['verticalId'] ?? offer['vertical']?['id'],
              'verticalSlug': offer['vertical']?['slug'],
              'isActive': offer['isActive'],
              'sortOrder': offer['sortOrder'],
              'startDate': offer['startDate'],
              'endDate': offer['endDate'],
              // Enriched from relations
              'productImageUrl': (offer['variant']?['imageUrl']
                          ?.toString()
                          .trim()
                          .isNotEmpty ??
                      false)
                  ? offer['variant']!['imageUrl']
                  : offer['product']?['imageUrl'],
              'productName': offer['product']?['name'],
              'productNameAr': offer['product']?['nameAr'],
              'productBasePrice': offer['product']?['basePrice'],
              'productComparePrice': offer['product']?['comparePrice'],
              'productHasVariants': offer['product']?['hasVariants'] ?? false,
              'variantName': offer['variant']?['name'],
              'variantNameAr': offer['variant']?['nameAr'],
              'vendorStoreName': offer['vendor']?['storeName'],
              'vendorStoreNameAr': offer['vendor']?['storeNameAr'],
            };
          })
          .where((offer) {
            if (!hasCustomerLocation) return true;
            final vendorId = offer['vendorId']?.toString().trim() ?? '';
            return vendorId.isNotEmpty && inZoneVendorIds.contains(vendorId);
          })
          .toList();

      return HomeData(
        categories: categories,
        products: vendors,
        promotions: promotions,
        offers: offers,
        activeOrder: null,
      );
    } catch (e, stack) {
      debugPrint('Error loading dashboard data: $e');
      debugPrint('Stack trace: $stack');
      throw ApiErrorMapper.fromError(e);
    }
  }
}

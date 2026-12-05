import '../location/road_route_utils.dart';

/// Canonical client-side request-type classification & presentation helpers,
/// mirrored 1:1 from backend `OrderType` (`STANDARD`, `CUSTOM_DELIVERY`, `RIDE`).
enum AppOrderType {
  standard,
  customDelivery,
  ride;

  bool get isStandard => this == AppOrderType.standard;
  bool get isCustomDelivery => this == AppOrderType.customDelivery;
  bool get isRide => this == AppOrderType.ride;
  bool get isNonStandard => this != AppOrderType.standard;

  /// Mirrors backend `requiresOrderProofPhotos(orderType)`:
  /// `STANDARD` and `CUSTOM_DELIVERY` require pickup & delivery photos;
  /// normal passenger rides (`RIDE`) do not involve packages or goods.
  bool get requiresOrderPhotos => this != AppOrderType.ride;

  /// Mirrors backend vendor-fulfillment model: only `STANDARD` orders involve
  /// vendor stores and store cash/prepaid instructions.
  bool get hasStoreFulfillment => this == AppOrderType.standard;
}

/// A single step in the canonical order lifecycle timeline, derived from the
/// backend `OrderStatus` state machine.
class OrderProgressStep {
  final String key;
  final String label;
  final String? subtitle;

  const OrderProgressStep({
    required this.key,
    required this.label,
    this.subtitle,
  });
}

/// Canonical ordered pickup stop for a multi-vendor standard order.
///
/// Mirrors backend `OrderGroupingService.plan()` and `OrderRoleProjector`:
/// stops are always ordered **farthest-from-customer → nearest-to-customer**
/// so the driver collects every store's items before heading to the customer.
class OrderVendorStop {
  final String fulfillmentId;
  final String vendorId;
  final String? deliveryGroupId;

  /// 1-based pickup sequence in canonical farthest-to-nearest order.
  final int sequence;
  final int? backendStopSequence;
  final int? groupSequence;
  final String storeName;
  final String branchName;
  final String displayName;
  final String status;
  final bool isPickedUp;
  final bool isReady;
  final bool isRejectedOrCancelled;
  final double? distanceToCustomerKm;
  final double? latitude;
  final double? longitude;
  final Map<String, dynamic> rawFulfillment;

  const OrderVendorStop({
    required this.fulfillmentId,
    required this.vendorId,
    required this.deliveryGroupId,
    required this.sequence,
    required this.backendStopSequence,
    required this.groupSequence,
    required this.storeName,
    required this.branchName,
    required this.displayName,
    required this.status,
    required this.isPickedUp,
    required this.isReady,
    required this.isRejectedOrCancelled,
    required this.distanceToCustomerKm,
    required this.latitude,
    required this.longitude,
    required this.rawFulfillment,
  });

  /// Concise localized positional hint (`Farthest` / `Nearest` / `Stop k`)
  /// when multiple stops exist on the same order.
  String stopRoleBadge({required int totalStops, required bool isArabic}) {
    if (totalStops <= 1) return '';
    if (sequence == 1) return isArabic ? 'الأبعد' : 'Farthest';
    if (sequence == totalStops) return isArabic ? 'الأقرب' : 'Nearest';
    return isArabic ? 'محطة $sequence' : 'Stop $sequence';
  }
}

/// Shared single-source-of-truth helpers for distinguishing normal passenger
/// rides (`RIDE`), courier deliveries (`CUSTOM_DELIVERY`), and store orders
/// (`STANDARD`) across Customer, Driver, and Vendor Admin apps.
class OrderTypeHelper {
  const OrderTypeHelper._();

  /// Resolves [AppOrderType] from a raw enum/string or an order payload map.
  /// Explicit backend `type` ALWAYS takes precedence over field heuristics.
  static AppOrderType resolve(dynamic orderOrType) {
    if (orderOrType == null) return AppOrderType.standard;
    if (orderOrType is AppOrderType) return orderOrType;

    String? rawType;
    Map<String, dynamic>? map;
    if (orderOrType is String) {
      rawType = orderOrType;
    } else if (orderOrType is Map<String, dynamic>) {
      map = orderOrType;
      rawType = _nonEmptyString(orderOrType['type']);
    } else if (orderOrType is Map) {
      map = Map<String, dynamic>.from(orderOrType);
      rawType = _nonEmptyString(map['type']);
    } else {
      rawType = _nonEmptyString(orderOrType.toString());
    }

    if (rawType != null) {
      final normalized = rawType.trim().toUpperCase();
      if (normalized == 'RIDE' || normalized.endsWith('.RIDE')) {
        return AppOrderType.ride;
      }
      if (normalized == 'CUSTOM_DELIVERY' ||
          normalized.endsWith('.CUSTOM_DELIVERY') ||
          normalized == 'CUSTOMDELIVERY') {
        return AppOrderType.customDelivery;
      }
      if (normalized == 'STANDARD' || normalized.endsWith('.STANDARD')) {
        return AppOrderType.standard;
      }
    }

    // Legacy fallback ONLY when backend `type` is completely missing on a map.
    if (map != null) {
      final hasVendor =
          map['vendorId'] != null ||
          map['vendor'] != null ||
          (map['vendorFulfillments'] is List &&
              (map['vendorFulfillments'] as List).isNotEmpty);
      final hasCustomPoints =
          map['pickupAddress'] != null ||
          map['deliveryAddress'] != null ||
          map['itemDetails'] != null;
      if (!hasVendor && hasCustomPoints) {
        return AppOrderType.customDelivery;
      }
    }

    return AppOrderType.standard;
  }

  static bool isRide(dynamic orderOrType) =>
      resolve(orderOrType) == AppOrderType.ride;

  static bool isCustomDelivery(dynamic orderOrType) =>
      resolve(orderOrType) == AppOrderType.customDelivery;

  static bool isStandard(dynamic orderOrType) =>
      resolve(orderOrType) == AppOrderType.standard;

  static bool isNonStandard(dynamic orderOrType) =>
      resolve(orderOrType).isNonStandard;

  static bool requiresOrderPhotos(dynamic orderOrType) =>
      resolve(orderOrType).requiresOrderPhotos;

  static bool shouldShowActivityLogOnTracking(dynamic orderOrType) =>
      !isRide(orderOrType);

  static bool shouldShowStoreFulfillmentSections(dynamic orderOrType) =>
      isStandard(orderOrType);

  /// Request type display label (`Ride`, `Custom Delivery`, `Store Order`).
  static String requestTypeLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'رحلة' : 'Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'توصيل خاص' : 'Custom Delivery';
      case AppOrderType.standard:
        return isArabic ? 'طلب متجر' : 'Store Order';
    }
  }

  /// Short passenger vs package/store label for route/card titles.
  static String partnerRoleLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'كابتن الرحلة' : 'Driver';
      case AppOrderType.customDelivery:
        return isArabic ? 'مندوب التوصيل' : 'Courier';
      case AppOrderType.standard:
        return isArabic ? 'المتجر' : 'Vendor';
    }
  }

  /// Resolves the Customer app order card headline so rides never fall back
  /// to `"Vendor"`.
  static String customerCardTitle(
    Map<String, dynamic> order, {
    required bool isArabic,
    required String vendorFallback,
    String? resolvedVendorName,
  }) {
    final type = resolve(order);
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'رحلة' : 'Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'توصيل خاص' : 'Custom Delivery';
      case AppOrderType.standard:
        final trimmedVendor = resolvedVendorName?.trim();
        if (trimmedVendor != null && trimmedVendor.isNotEmpty) {
          return trimmedVendor;
        }
        return vendorFallback;
    }
  }

  /// Resolves a Customer app secondary badge/subtitle for the card header
  /// so a Ride shows Ride/Passenger metadata instead of `"Custom Delivery"`.
  static String? customerCardSubtitle(
    Map<String, dynamic> order, {
    required bool isArabic,
    required String customDeliveryLabel,
    String? multiVendorLabel,
  }) {
    final type = resolve(order);
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'توصيل ركاب' : 'Passenger Ride';
      case AppOrderType.customDelivery:
        return customDeliveryLabel;
      case AppOrderType.standard:
        return multiVendorLabel;
    }
  }

  /// Maps backend status into request-type-aware localized text for Customer
  /// list cards and tracking headers.
  static String customerStatusLabel(
    AppOrderType type,
    String? rawStatus, {
    required bool isArabic,
  }) {
    final s = (rawStatus ?? '').trim().toUpperCase();
    switch (s) {
      case 'PENDING':
        if (type.isNonStandard) {
          return isArabic ? 'تم إرسال الطلب' : 'Request Submitted';
        }
        return isArabic ? 'بانتظار المتجر' : 'Pending';
      case 'ACCEPTED':
        return isArabic ? 'تم القبول' : 'Accepted';
      case 'PREPARING':
        return isArabic ? 'جاري التحضير' : 'Preparing';
      case 'LOOKING_FOR_DRIVER':
        return isArabic
            ? (type.isRide ? 'جاري البحث عن كابتن' : 'جاري البحث عن سائق')
            : (type.isRide ? 'Finding Driver' : 'Finding Driver');
      case 'DRIVER_ASSIGNED':
        return isArabic
            ? (type.isRide ? 'الكابتن في طريقه إليك' : 'تم تعيين سائق')
            : 'Driver Assigned';
      case 'PENDING_PAYMENT':
        return isArabic ? 'بانتظار الدفع' : 'Awaiting Payment';
      case 'READY_FOR_PICKUP':
        if (type.isRide) {
          return isArabic ? 'وصل الكابتن' : 'Driver Arrived';
        }
        if (type.isCustomDelivery) {
          return isArabic ? 'وصل السائق' : 'Driver Arrived';
        }
        return isArabic ? 'جاهز للاستلام' : 'Ready for Pickup';
      case 'PARTIALLY_PICKED_UP':
        return isArabic ? 'تم استلام جزء من الطلب' : 'Partially Picked Up';
      case 'PICKED_UP':
        if (type.isRide) {
          return isArabic ? 'الرحلة قيد التنفيذ' : 'Ride in Progress';
        }
        if (type.isCustomDelivery) {
          return isArabic ? 'تم الاستلام وفي الطريق' : 'Picked Up';
        }
        return isArabic ? 'تم الاستلام من المتجر' : 'Picked Up';
      case 'DELIVERED':
        return isArabic
            ? (type.isRide ? 'اكتملت الرحلة' : 'تم التوصيل')
            : (type.isRide ? 'Ride Completed' : 'Delivered');
      case 'CANCELLED':
        return isArabic ? 'ملغي' : 'Cancelled';
      case 'CHANGES_REQUESTED':
        return isArabic ? 'مطلوب تعديلات' : 'Changes Requested';
      default:
        return rawStatus ?? (isArabic ? 'غير معروف' : 'Unknown');
    }
  }

  /// Driver-facing dispatch modal header copy.
  static String dispatchModalTitle(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'طلب رحلة جديد!' : 'New Ride Request!';
      case AppOrderType.customDelivery:
        return isArabic
            ? 'طلب توصيل خاص جديد!'
            : 'New Custom Delivery Request!';
      case AppOrderType.standard:
        return isArabic ? 'طلب توصيل جديد!' : 'New Delivery Request!';
    }
  }

  static String dispatchAcceptButtonLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'قبول الرحلة' : 'Accept Ride';
      case AppOrderType.customDelivery:
      case AppOrderType.standard:
        return isArabic ? 'قبول التوصيل' : 'Accept Delivery';
    }
  }

  static String driverExecutionScreenTitle(
    AppOrderType type, {
    required bool isArabic,
    required String standardFallback,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'رحلة نشطة' : 'Active Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'توصيل خاص نشط' : 'Active Custom Delivery';
      case AppOrderType.standard:
        return standardFallback;
    }
  }

  static String trackingScreenTitle(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'تتبع الرحلة' : 'Track Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'تتبع التوصيل' : 'Track Delivery';
      case AppOrderType.standard:
        return isArabic ? 'تتبع الطلب' : 'Track Order';
    }
  }

  static String chatTitle(
    AppOrderType type, {
    String? orderNumber,
    required bool isArabic,
  }) {
    final trimmed = orderNumber?.trim() ?? '';
    if (trimmed.isEmpty) {
      switch (type) {
        case AppOrderType.ride:
          return isArabic ? 'محادثة الرحلة' : 'Ride Chat';
        case AppOrderType.customDelivery:
          return isArabic ? 'محادثة التوصيل' : 'Delivery Chat';
        case AppOrderType.standard:
          return isArabic ? 'محادثة الطلب' : 'Order Chat';
      }
    }
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'رحلة #$trimmed' : 'Ride #$trimmed';
      case AppOrderType.customDelivery:
        return isArabic ? 'توصيل #$trimmed' : 'Delivery #$trimmed';
      case AppOrderType.standard:
        return isArabic ? 'طلب #$trimmed' : 'Order #$trimmed';
    }
  }

  static String paymentMethodLabel(
    AppOrderType type,
    String? rawMethod, {
    required bool isArabic,
  }) {
    switch ((rawMethod ?? '').trim().toUpperCase()) {
      case 'CASH_ON_DELIVERY':
      case 'CASH':
        if (type.isRide) {
          return isArabic ? 'نقدي' : 'Cash';
        }
        return isArabic ? 'الدفع عند الاستلام' : 'Cash on Delivery';
      case 'MOBILE_WALLET':
      case 'MOBILE_WALLET_VODAFONE':
      case 'VODAFONE':
        return isArabic ? 'محفظة إلكترونية' : 'Mobile Wallet';
      case 'MOBILE_WALLET_INSTAPAY':
      case 'INSTAPAY':
        return isArabic ? 'إنستاباي' : 'InstaPay';
      case 'CARD':
        return isArabic ? 'بطاقة بنكية' : 'Card';
      default:
        return isArabic ? 'نقدي' : 'Cash';
    }
  }

  static String pickupLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'نقطة الركوب' : 'Pickup Location';
      case AppOrderType.customDelivery:
      case AppOrderType.standard:
        return isArabic ? 'نقطة الاستلام' : 'Pickup Address';
    }
  }

  static String dropoffLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'الوجهة' : 'Destination';
      case AppOrderType.customDelivery:
        return isArabic ? 'نقطة التسليم' : 'Dropoff Address';
      case AppOrderType.standard:
        return isArabic ? 'عنوان التوصيل' : 'Delivery Address';
    }
  }

  static String rateActionLabel(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'تقييم الرحلة' : 'Rate Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'تقييم التوصيل' : 'Rate Delivery';
      case AppOrderType.standard:
        return isArabic ? 'تقييم الطلب' : 'Rate Order';
    }
  }

  static String cancelTitle(
    AppOrderType type, {
    required bool isArabic,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return isArabic ? 'إلغاء الرحلة' : 'Cancel Ride';
      case AppOrderType.customDelivery:
        return isArabic ? 'إلغاء التوصيل' : 'Cancel Delivery';
      case AppOrderType.standard:
        return isArabic ? 'إلغاء الطلب' : 'Cancel Order';
    }
  }

  /// Resolves the canonical ordered pickup stops for a `STANDARD` order.
  ///
  /// Ordering mirrors the backend (`OrderGroupingService.plan()` and
  /// `OrderRoleProjector`):
  /// 1. Active delivery group sequence ascending (`deliveryGroups.sequence`).
  /// 2. Stop sequence ascending (`deliveryGroups.items[].sequence` / `stopSequence`),
  ///    which the backend assigns **farthest-from-customer first**.
  /// 3. Fallback when sequence metadata is absent or tied: descending Haversine
  ///    distance from the customer's delivery address (farthest → nearest).
  /// 4. Stable original array order.
  static List<OrderVendorStop> orderedVendorStops(
    Map<dynamic, dynamic>? order, {
    required bool isArabic,
    String? activeDeliveryGroupId,
    bool includeRejectedOrCancelled = false,
  }) {
    if (order == null) return const [];
    final rawFulfillments = order['vendorFulfillments'];
    if (rawFulfillments is! List || rawFulfillments.isEmpty) return const [];

    final customerPoint = _extractCustomerPoint(order);

    // Build canonical (deliveryGroupId, groupSequence, stopSequence) lookup
    final metaByFulfillmentId = <String, _GroupStopMeta>{};
    final activeGroupFulfillmentIds = <String>{};
    final rawGroups = order['deliveryGroups'];
    if (rawGroups is List && rawGroups.isNotEmpty) {
      final nonCancelledGroups = rawGroups
          .whereType<Map>()
          .where((g) => (g['status']?.toString().toUpperCase() ?? '') != 'CANCELLED')
          .toList()
        ..sort((a, b) {
          final sa = (a['sequence'] as num?)?.toInt() ?? 0;
          final sb = (b['sequence'] as num?)?.toInt() ?? 0;
          return sa.compareTo(sb);
        });

      for (final grp in nonCancelledGroups) {
        final grpId = grp['id']?.toString();
        final matchesActiveScope = activeDeliveryGroupId == null ||
            activeDeliveryGroupId.isEmpty ||
            grpId == activeDeliveryGroupId;
        final grpSeq = (grp['sequence'] as num?)?.toInt() ?? 0;
        final grpItems = grp['items'];
        if (grpItems is List) {
          final sortedItems = grpItems.whereType<Map>().toList()
            ..sort((a, b) {
              final ia = (a['sequence'] as num?)?.toInt() ?? 0;
              final ib = (b['sequence'] as num?)?.toInt() ?? 0;
              return ia.compareTo(ib);
            });
          for (final gi in sortedItems) {
            final fId = gi['fulfillmentId']?.toString();
            if (fId == null || fId.isEmpty) continue;
            if (matchesActiveScope) {
              activeGroupFulfillmentIds.add(fId);
            }
            metaByFulfillmentId[fId] = _GroupStopMeta(
              deliveryGroupId: grpId,
              groupSequence: grpSeq,
              stopSequence: (gi['sequence'] as num?)?.toInt() ?? 0,
            );
          }
        }
      }
    }

    final shouldScopeToActiveGroup = activeDeliveryGroupId != null &&
        activeDeliveryGroupId.isNotEmpty &&
        activeGroupFulfillmentIds.isNotEmpty;

    final entries = <_IndexedStop>[];
    for (int i = 0; i < rawFulfillments.length; i++) {
      final raw = rawFulfillments[i];
      if (raw is! Map) continue;
      final f = Map<String, dynamic>.from(raw);
      final fId = f['id']?.toString() ?? '';
      final fStatus = (f['status']?.toString() ?? 'PENDING').trim().toUpperCase();
      final isDead = fStatus == 'REJECTED' || fStatus == 'CANCELLED';
      if (isDead && !includeRejectedOrCancelled) continue;

      if (shouldScopeToActiveGroup &&
          fId.isNotEmpty &&
          !activeGroupFulfillmentIds.contains(fId)) {
        continue;
      }

      final v = f['vendor'] is Map
          ? Map<String, dynamic>.from(f['vendor'] as Map)
          : const <String, dynamic>{};
      final b = f['vendorBranch'] is Map
          ? Map<String, dynamic>.from(f['vendorBranch'] as Map)
          : const <String, dynamic>{};

      final storeName = (isArabic
              ? (v['storeNameAr'] ?? v['storeName'] ?? v['name'])
              : (v['storeName'] ?? v['storeNameAr'] ?? v['name']))
          ?.toString()
          .trim();
      final resolvedStore = (storeName != null && storeName.isNotEmpty)
          ? storeName
          : (isArabic ? 'متجر' : 'Store');
      final branchName = (isArabic
              ? (b['nameAr'] ?? b['name'])
              : (b['name'] ?? b['nameAr']))
          ?.toString()
          .trim() ??
          '';
      final displayName = branchName.isNotEmpty
          ? '$resolvedStore ($branchName)'
          : resolvedStore;

      final stopPoint = GeoPointUtils.extractPoint(b['location']) ??
          GeoPointUtils.extractPoint({'lat': b['lat'], 'lng': b['lng']}) ??
          GeoPointUtils.extractPoint(v['location']) ??
          GeoPointUtils.extractPoint({
            'lat': v['latitude'],
            'lng': v['longitude'],
          });

      double? distanceKm;
      final rawBackendDist = f['distanceToCustomerKm'];
      if (rawBackendDist is num && rawBackendDist.isFinite) {
        distanceKm = rawBackendDist.toDouble();
      } else if (stopPoint != null && customerPoint != null) {
        distanceKm = GeoPointUtils.distanceKm(stopPoint, customerPoint);
      }

      final meta = fId.isNotEmpty ? metaByFulfillmentId[fId] : null;
      final backendStopSeq = meta?.stopSequence ??
          (f['stopSequence'] is num ? (f['stopSequence'] as num).toInt() : null);
      final groupSeq = meta?.groupSequence ??
          (f['groupSequence'] is num ? (f['groupSequence'] as num).toInt() : null);
      final deliveryGroupId =
          meta?.deliveryGroupId ?? _nonEmptyString(f['deliveryGroupId']);

      final isPickedUp = fStatus == 'PICKED_UP' ||
          fStatus == 'DELIVERED' ||
          f['pickedUpAt'] != null;
      final isReady = fStatus == 'READY_FOR_PICKUP' || isPickedUp;

      entries.add(
        _IndexedStop(
          originalIndex: i,
          isDead: isDead,
          groupSequence: groupSeq,
          backendStopSequence: backendStopSeq,
          distanceToCustomerKm: distanceKm,
          fulfillmentId: fId,
          vendorId: f['vendorId']?.toString() ?? '',
          deliveryGroupId: deliveryGroupId,
          storeName: resolvedStore,
          branchName: branchName,
          displayName: displayName,
          status: fStatus,
          isPickedUp: isPickedUp,
          isReady: isReady,
          latitude: stopPoint?.latitude,
          longitude: stopPoint?.longitude,
          rawFulfillment: f,
        ),
      );
    }

    entries.sort((a, b) {
      if (a.isDead != b.isDead) return a.isDead ? 1 : -1;

      final aHasSeq = a.backendStopSequence != null;
      final bHasSeq = b.backendStopSequence != null;
      if (aHasSeq && bHasSeq) {
        final ga = a.groupSequence ?? 0;
        final gb = b.groupSequence ?? 0;
        if (ga != gb) return ga.compareTo(gb);
        final sa = a.backendStopSequence!;
        final sb = b.backendStopSequence!;
        if (sa != sb) return sa.compareTo(sb);
      } else if (aHasSeq != bHasSeq) {
        return aHasSeq ? -1 : 1;
      }

      // Fallback: farthest from customer first -> nearest to customer last
      if (a.distanceToCustomerKm != null &&
          b.distanceToCustomerKm != null &&
          (a.distanceToCustomerKm! - b.distanceToCustomerKm!).abs() > 1e-6) {
        return b.distanceToCustomerKm!.compareTo(a.distanceToCustomerKm!);
      }

      return a.originalIndex.compareTo(b.originalIndex);
    });

    var liveSeq = 0;
    return entries.map((e) {
      if (!e.isDead) liveSeq += 1;
      return OrderVendorStop(
        fulfillmentId: e.fulfillmentId,
        vendorId: e.vendorId,
        deliveryGroupId: e.deliveryGroupId,
        sequence: e.isDead ? 0 : liveSeq,
        backendStopSequence: e.backendStopSequence,
        groupSequence: e.groupSequence,
        storeName: e.storeName,
        branchName: e.branchName,
        displayName: e.displayName,
        status: e.status,
        isPickedUp: e.isPickedUp,
        isReady: e.isReady,
        isRejectedOrCancelled: e.isDead,
        distanceToCustomerKm: e.distanceToCustomerKm,
        latitude: e.latitude,
        longitude: e.longitude,
        rawFulfillment: e.rawFulfillment,
      );
    }).toList(growable: false);
  }

  /// Ordered lifecycle steps for the order progress line, mirroring the
  /// backend `OrderStatus` state machine for each [AppOrderType].
  ///
  /// When [order] represents a multi-vendor `STANDARD` order (2+ active vendor
  /// stops), each vendor pickup stop is expanded in canonical
  /// **farthest-from-customer → nearest-to-customer** order before the final
  /// customer delivery stages so every item is collected before heading to
  /// the customer.
  static List<OrderProgressStep> progressSteps(
    AppOrderType type, {
    required bool isArabic,
    Map<dynamic, dynamic>? order,
  }) {
    switch (type) {
      case AppOrderType.ride:
        return [
          OrderProgressStep(
            key: 'PENDING',
            label: isArabic ? 'تم الطلب' : 'Requested',
          ),
          OrderProgressStep(
            key: 'LOOKING_FOR_DRIVER',
            label: isArabic ? 'بحث عن كابتن' : 'Finding Driver',
          ),
          OrderProgressStep(
            key: 'DRIVER_ASSIGNED',
            label: isArabic ? 'تعيين كابتن' : 'Driver Assigned',
          ),
          OrderProgressStep(
            key: 'READY_FOR_PICKUP',
            label: isArabic ? 'وصل الكابتن' : 'Arrived',
          ),
          OrderProgressStep(
            key: 'PICKED_UP',
            label: isArabic ? 'قيد التنفيذ' : 'In Progress',
          ),
          OrderProgressStep(
            key: 'DELIVERED',
            label: isArabic ? 'مكتملة' : 'Completed',
          ),
        ];
      case AppOrderType.customDelivery:
        return [
          OrderProgressStep(
            key: 'PENDING',
            label: isArabic ? 'تم الطلب' : 'Requested',
          ),
          OrderProgressStep(
            key: 'LOOKING_FOR_DRIVER',
            label: isArabic ? 'بحث عن سائق' : 'Finding Driver',
          ),
          OrderProgressStep(
            key: 'DRIVER_ASSIGNED',
            label: isArabic ? 'تعيين سائق' : 'Driver Assigned',
          ),
          OrderProgressStep(
            key: 'READY_FOR_PICKUP',
            label: isArabic ? 'وصل السائق' : 'Arrived',
          ),
          OrderProgressStep(
            key: 'PICKED_UP',
            label: isArabic ? 'تم الاستلام' : 'Picked Up',
          ),
          OrderProgressStep(
            key: 'DELIVERED',
            label: isArabic ? 'تم التوصيل' : 'Delivered',
          ),
        ];
      case AppOrderType.standard:
        final stops = order != null
            ? orderedVendorStops(order, isArabic: isArabic)
            : const <OrderVendorStop>[];
        if (stops.length > 1) {
          return [
            OrderProgressStep(
              key: 'PENDING',
              label: isArabic ? 'تم الطلب' : 'Placed',
            ),
            OrderProgressStep(
              key: 'ACCEPTED',
              label: isArabic ? 'تم القبول' : 'Accepted',
            ),
            OrderProgressStep(
              key: 'LOOKING_FOR_DRIVER',
              label: isArabic ? 'بحث عن سائق' : 'Finding Driver',
            ),
            OrderProgressStep(
              key: 'DRIVER_ASSIGNED',
              label: isArabic ? 'تعيين سائق' : 'Driver Assigned',
            ),
            OrderProgressStep(
              key: 'PREPARING',
              label: isArabic ? 'التحضير' : 'Preparing',
            ),
            OrderProgressStep(
              key: 'READY_FOR_PICKUP',
              label: isArabic ? 'جاهز' : 'Ready',
            ),
            for (final stop in stops)
              OrderProgressStep(
                key: 'PICKUP_STOP_${stop.sequence}',
                label: '${stop.sequence}. ${stop.storeName}',
                subtitle: stop.stopRoleBadge(
                  totalStops: stops.length,
                  isArabic: isArabic,
                ),
              ),
            OrderProgressStep(
              key: 'PICKED_UP',
              label: isArabic ? 'التوجه للعميل' : 'To Customer',
              subtitle: isArabic ? 'كل الأصناف' : 'All Items',
            ),
            OrderProgressStep(
              key: 'DELIVERED',
              label: isArabic ? 'تم التوصيل' : 'Delivered',
            ),
          ];
        }
        return [
          OrderProgressStep(
            key: 'PENDING',
            label: isArabic ? 'تم الطلب' : 'Placed',
          ),
          OrderProgressStep(
            key: 'ACCEPTED',
            label: isArabic ? 'تم القبول' : 'Accepted',
          ),
          OrderProgressStep(
            key: 'LOOKING_FOR_DRIVER',
            label: isArabic ? 'بحث عن سائق' : 'Finding Driver',
          ),
          OrderProgressStep(
            key: 'DRIVER_ASSIGNED',
            label: isArabic ? 'تعيين سائق' : 'Driver Assigned',
          ),
          OrderProgressStep(
            key: 'PREPARING',
            label: isArabic ? 'التحضير' : 'Preparing',
          ),
          OrderProgressStep(
            key: 'READY_FOR_PICKUP',
            label: isArabic ? 'جاهز' : 'Ready',
          ),
          OrderProgressStep(
            key: 'PICKED_UP',
            label: isArabic ? 'تم الاستلام' : 'Picked Up',
          ),
          OrderProgressStep(
            key: 'DELIVERED',
            label: isArabic ? 'تم التوصيل' : 'Delivered',
          ),
        ];
    }
  }

  /// Resolves the 0-based active index into [progressSteps] for [rawStatus],
  /// or `-1` when the order is cancelled (timeline should be hidden).
  static int currentProgressStepIndex(
    AppOrderType type,
    String? rawStatus, {
    Map<dynamic, dynamic>? order,
  }) {
    final s = (rawStatus ?? '').trim().toUpperCase();
    if (s == 'CANCELLED') return -1;

    if (type.isNonStandard) {
      switch (s) {
        case 'LOOKING_FOR_DRIVER':
          return 1;
        case 'DRIVER_ASSIGNED':
        case 'PENDING_PAYMENT':
          return 2;
        case 'READY_FOR_PICKUP':
          return 3;
        case 'PARTIALLY_PICKED_UP':
        case 'PICKED_UP':
        case 'IN_TRANSIT':
        case 'ARRIVING':
          return 4;
        case 'DELIVERED':
          return 5;
        case 'PENDING':
        case 'CHANGES_REQUESTED':
        case 'ACCEPTED':
        default:
          return 0;
      }
    }

    if (order != null) {
      final stops = orderedVendorStops(order, isArabic: false);
      if (stops.length > 1) {
        final n = stops.length;
        final completedCount = stops.where((st) => st.isPickedUp).length;
        if (s == 'DELIVERED') return 6 + n + 1;
        if (s == 'PICKED_UP' || s == 'IN_TRANSIT' || s == 'ARRIVING') {
          if (completedCount > 0 && completedCount < n) {
            return 6 + completedCount;
          }
          return 6 + n;
        }
        if (completedCount >= n) return 6 + n;
        if (completedCount > 0) return 6 + completedCount;
        if (s == 'PARTIALLY_PICKED_UP') return 6;
        switch (s) {
          case 'ACCEPTED':
            return 1;
          case 'LOOKING_FOR_DRIVER':
            return 2;
          case 'DRIVER_ASSIGNED':
          case 'PENDING_PAYMENT':
            return 3;
          case 'PREPARING':
          case 'COOKING':
            return 4;
          case 'READY_FOR_PICKUP':
            return 5;
          case 'PENDING':
          case 'CHANGES_REQUESTED':
          default:
            return 0;
        }
      }
    }

    switch (s) {
      case 'ACCEPTED':
        return 1;
      case 'LOOKING_FOR_DRIVER':
        return 2;
      case 'DRIVER_ASSIGNED':
      case 'PENDING_PAYMENT':
        return 3;
      case 'PREPARING':
      case 'COOKING':
        return 4;
      case 'READY_FOR_PICKUP':
        return 5;
      case 'PARTIALLY_PICKED_UP':
      case 'PICKED_UP':
      case 'IN_TRANSIT':
      case 'ARRIVING':
        return 6;
      case 'DELIVERED':
        return 7;
      case 'PENDING':
      case 'CHANGES_REQUESTED':
      default:
        return 0;
    }
  }

  /// Concise header status text for the progress timeline, enriched with
  /// live multi-vendor stop progress (farthest → nearest → customer).
  static String activeProgressStatusLabel(
    AppOrderType type,
    String? rawStatus, {
    required bool isArabic,
    Map<dynamic, dynamic>? order,
  }) {
    if (type.isStandard && order != null) {
      final stops = orderedVendorStops(order, isArabic: isArabic);
      if (stops.length > 1) {
        final s = (rawStatus ?? '').trim().toUpperCase();
        if (s == 'DELIVERED' || s == 'CANCELLED') {
          return customerStatusLabel(type, rawStatus, isArabic: isArabic);
        }
        final completed = stops.where((st) => st.isPickedUp).length;
        if (completed > 0 && completed < stops.length) {
          final nextStop = stops.firstWhere(
            (st) => !st.isPickedUp,
            orElse: () => stops.last,
          );
          return isArabic
              ? 'تم استلام $completed/${stops.length} • التالي: ${nextStop.storeName}'
              : 'Collected $completed/${stops.length} • Next: ${nextStop.storeName}';
        }
        if (s == 'PARTIALLY_PICKED_UP') {
          return isArabic
              ? 'استلام المحطة 1 (الأبعد): ${stops.first.storeName}'
              : 'Collecting Stop 1 (Farthest): ${stops.first.storeName}';
        }
        if (s == 'PICKED_UP' ||
            s == 'IN_TRANSIT' ||
            s == 'ARRIVING' ||
            completed >= stops.length) {
          return isArabic
              ? 'تم استلام كل الأصناف (${stops.length}/${stops.length}) • في الطريق للعميل'
              : 'All items collected (${stops.length}/${stops.length}) • Heading to customer';
        }
        if (s == 'READY_FOR_PICKUP') {
          return isArabic
              ? 'جاهز • المحطة 1 (الأبعد): ${stops.first.storeName}'
              : 'Ready • Stop 1 (Farthest): ${stops.first.storeName}';
        }
      }
    }
    return customerStatusLabel(type, rawStatus, isArabic: isArabic);
  }

  static RoadRoutePoint? _extractCustomerPoint(Map<dynamic, dynamic> order) {
    final direct = GeoPointUtils.extractPoint(order['deliveryLocation']) ??
        GeoPointUtils.extractPoint(
          order['customer'] is Map ? order['customer']['location'] : null,
        ) ??
        GeoPointUtils.extractPoint(order['destinationLocation']);
    if (direct != null) return direct;
    final addr = order['deliveryAddress'];
    if (addr is Map) {
      return GeoPointUtils.extractPoint({
        'lat': addr['latitude'] ?? addr['lat'],
        'lng': addr['longitude'] ?? addr['lng'] ?? addr['long'],
      });
    }
    return null;
  }

  static String? _nonEmptyString(dynamic value) {
    if (value == null) return null;
    final str = value.toString().trim();
    return str.isEmpty ? null : str;
  }
}

class _GroupStopMeta {
  final String? deliveryGroupId;
  final int groupSequence;
  final int stopSequence;

  const _GroupStopMeta({
    required this.deliveryGroupId,
    required this.groupSequence,
    required this.stopSequence,
  });
}

class _IndexedStop {
  final int originalIndex;
  final bool isDead;
  final int? groupSequence;
  final int? backendStopSequence;
  final double? distanceToCustomerKm;
  final String fulfillmentId;
  final String vendorId;
  final String? deliveryGroupId;
  final String storeName;
  final String branchName;
  final String displayName;
  final String status;
  final bool isPickedUp;
  final bool isReady;
  final double? latitude;
  final double? longitude;
  final Map<String, dynamic> rawFulfillment;

  const _IndexedStop({
    required this.originalIndex,
    required this.isDead,
    required this.groupSequence,
    required this.backendStopSequence,
    required this.distanceToCustomerKm,
    required this.fulfillmentId,
    required this.vendorId,
    required this.deliveryGroupId,
    required this.storeName,
    required this.branchName,
    required this.displayName,
    required this.status,
    required this.isPickedUp,
    required this.isReady,
    required this.latitude,
    required this.longitude,
    required this.rawFulfillment,
  });
}

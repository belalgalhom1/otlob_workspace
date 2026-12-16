import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:data/data.dart' show CustomerRetrySearchResult;
import 'package:data/providers.dart';
import 'package:api/api.dart' hide CartItem;
import 'package:built_collection/built_collection.dart';
import 'package:core/core.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../profile/presentation/providers/coin_history_provider.dart';
import 'package:flutter/foundation.dart';
import 'dart:math';

part 'orders_provider.g.dart';

class PlaceCustomOrderOutcome {
  const PlaceCustomOrderOutcome({
    this.orderId,
    this.order,
    this.errorKey,
  });

  final String? orderId;
  final Map<String, dynamic>? order;
  final String? errorKey;

  bool get isSuccess => orderId != null && orderId!.isNotEmpty;
}

String? _extractDioErrorKey(Object error) {
  return ApiErrorMapper.fromError(error);
}

final _keyRandom = Random.secure();

/// Generates a random UUID (v4) used as the Idempotency-Key for order
/// creation. The key is created once per checkout intent and re-sent unchanged
/// on retries so the server can deduplicate a double-tap or a repeated request.
String generateClientOrderKey() {
  final bytes = List<int>.generate(16, (_) => _keyRandom.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant
  final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-'
      '${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

class OrdersState {
  final List<Map<String, dynamic>> activeOrders;
  final List<Map<String, dynamic>> pastOrders;
  final bool isLoading;
  final bool isLoadingMoreActive;
  final bool isLoadingMorePast;
  final int activePage;
  final int pastPage;
  final bool hasMoreActive;
  final bool hasMorePast;
  final String? error;

  OrdersState({
    this.activeOrders = const <Map<String, dynamic>>[],
    this.pastOrders = const <Map<String, dynamic>>[],
    this.isLoading = true,
    this.isLoadingMoreActive = false,
    this.isLoadingMorePast = false,
    this.activePage = 1,
    this.pastPage = 1,
    this.hasMoreActive = true,
    this.hasMorePast = true,
    this.error,
  });

  OrdersState copyWith({
    List<Map<String, dynamic>>? activeOrders,
    List<Map<String, dynamic>>? pastOrders,
    bool? isLoading,
    bool? isLoadingMoreActive,
    bool? isLoadingMorePast,
    int? activePage,
    int? pastPage,
    bool? hasMoreActive,
    bool? hasMorePast,
    String? error,
    bool clearError = false,
  }) {
    return OrdersState(
      activeOrders: activeOrders ?? this.activeOrders,
      pastOrders: pastOrders ?? this.pastOrders,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMoreActive: isLoadingMoreActive ?? this.isLoadingMoreActive,
      isLoadingMorePast: isLoadingMorePast ?? this.isLoadingMorePast,
      activePage: activePage ?? this.activePage,
      pastPage: pastPage ?? this.pastPage,
      hasMoreActive: hasMoreActive ?? this.hasMoreActive,
      hasMorePast: hasMorePast ?? this.hasMorePast,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

@Riverpod(keepAlive: true)
class Orders extends _$Orders {
  static const int _limit = 10;

  @override
  OrdersState build() {
    ref.listen<AuthStatus>(authControllerProvider, (prev, next) {
      if (next == AuthStatus.authenticated) {
        _initFetch();
      } else if (next == AuthStatus.unauthenticated) {
        clear();
      }
    });

    final authStatus = ref.read(authControllerProvider);
    if (authStatus == AuthStatus.authenticated) {
      Future.microtask(() => _initFetch());
    }
    return OrdersState(isLoading: authStatus == AuthStatus.authenticated);
  }

  void clear() {
    ref.read(orderRevisionTrackerProvider).clear();
    state = OrdersState(
      activeOrders: const [],
      pastOrders: const [],
      isLoading: false,
    );
  }

  Future<void> _initFetch() async {
    final authStatus = ref.read(authControllerProvider);
    if (authStatus != AuthStatus.authenticated) {
      clear();
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true, activePage: 1, pastPage: 1);
    try {
      final repo = ref.read(customerOrderRepositoryProvider);
      final allOrders = await repo.getMyOrders(page: 1, limit: _limit);
      final rawList = allOrders is Map
          ? (allOrders['orders'] ?? allOrders['data'] ?? allOrders['items'])
          : allOrders;
      final totalPages =
          allOrders is Map ? (allOrders['totalPages'] as num?)?.toInt() ?? 1 : 1;
      final hasMore = 1 < totalPages;

      final active = <Map<String, dynamic>>[];
      final past = <Map<String, dynamic>>[];
      if (rawList is List) {
        final revisions = ref.read(orderRevisionTrackerProvider);
        for (final item in rawList.whereType<Map>()) {
          final order = Map<String, dynamic>.from(item);
          final st = order['status']?.toString();
          if (_activeStatuses.contains(st)) {
            revisions.observeOrder(order);
            active.add(order);
          } else if (_pastStatuses.contains(st)) {
            revisions.observeOrder(order);
            past.add(order);
          }
        }
      }

      state = state.copyWith(
        activeOrders: active,
        pastOrders: past,
        isLoading: false,
        hasMoreActive: hasMore,
        hasMorePast: hasMore,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: ApiErrorMapper.fromError(e),
      );
    }
  }

  static const _activeStatuses = {
    'PENDING', 'ACCEPTED', 'PREPARING', 'CHANGES_REQUESTED',
    'LOOKING_FOR_DRIVER', 'DRIVER_ASSIGNED', 'PENDING_PAYMENT',
    'READY_FOR_PICKUP', 'PARTIALLY_PICKED_UP', 'PICKED_UP',
  };

  static const _pastStatuses = {'DELIVERED', 'CANCELLED', 'REJECTED'};

  Future<({List<Map<String, dynamic>> orders, bool hasMore})> _fetchFromApi({
    required int page,
    required int limit,
    required bool isActive,
  }) async {
    final repo = ref.read(customerOrderRepositoryProvider);
    try {
      final allOrders = await repo.getMyOrders(page: page, limit: limit);
      if (allOrders != null) {
        final targetSet = isActive ? _activeStatuses : _pastStatuses;
        final rawList = allOrders is Map
            ? (allOrders['orders'] ?? allOrders['data'] ?? allOrders['items'])
            : allOrders;

        final totalPages = allOrders is Map ? (allOrders['totalPages'] as num?)?.toInt() ?? 1 : 1;
        final hasMore = page < totalPages;

        if (rawList is List) {
          final mapped = rawList
              .whereType<Map>()
              .where((o) => targetSet.contains(o['status']?.toString()))
              .map((o) => Map<String, dynamic>.from(o))
              .toList();
          // Seed the realtime revision guard with the authoritative snapshot so
          // a socket event that was already in flight cannot regress it.
          final revisions = ref.read(orderRevisionTrackerProvider);
          for (final order in mapped) {
            revisions.observeOrder(order);
          }
          return (orders: mapped, hasMore: hasMore);
        }
      }
    } catch (e) {
      debugPrint('Error fetching orders: $e');
    }
    return (orders: <Map<String, dynamic>>[], hasMore: false);
  }

  Future<void> loadMoreActive() async {
    if (state.isLoadingMoreActive || !state.hasMoreActive) return;
    state = state.copyWith(isLoadingMoreActive: true);
    
    final nextPage = state.activePage + 1;
    final result = await _fetchFromApi(page: nextPage, limit: _limit, isActive: true);
    
    state = state.copyWith(
      activeOrders: [...state.activeOrders, ...result.orders],
      activePage: nextPage,
      hasMoreActive: result.hasMore,
      isLoadingMoreActive: false,
    );
  }

  Future<void> loadMorePast() async {
    if (state.isLoadingMorePast || !state.hasMorePast) return;
    state = state.copyWith(isLoadingMorePast: true);
    
    final nextPage = state.pastPage + 1;
    final result = await _fetchFromApi(page: nextPage, limit: _limit, isActive: false);
    
    state = state.copyWith(
      pastOrders: [...state.pastOrders, ...result.orders],
      pastPage: nextPage,
      hasMorePast: result.hasMore,
      isLoadingMorePast: false,
    );
  }

  
  void updateOrderStatusFast(String orderId, String newStatus) {
    bool updated = false;
    final activeIndex = state.activeOrders.indexWhere((o) => o['id'] == orderId);
    if (activeIndex != -1) {
      final newOrders = List<Map<String, dynamic>>.from(state.activeOrders);
      newOrders[activeIndex] = {
        ...newOrders[activeIndex],
        'status': newStatus,
      };
      if (_pastStatuses.contains(newStatus)) {
        final orderToMove = newOrders.removeAt(activeIndex);
        state = state.copyWith(
          activeOrders: newOrders,
          pastOrders: [orderToMove, ...state.pastOrders],
        );
      } else {
        state = state.copyWith(activeOrders: newOrders);
      }
      updated = true;
    }
    
    if (!updated) {
      final pastIndex = state.pastOrders.indexWhere((o) => o['id'] == orderId);
      if (pastIndex != -1) {
        final newOrders = List<Map<String, dynamic>>.from(state.pastOrders);
        newOrders[pastIndex] = {
          ...newOrders[pastIndex],
          'status': newStatus,
        };
        if (_activeStatuses.contains(newStatus)) {
          final orderToMove = newOrders.removeAt(pastIndex);
          state = state.copyWith(
            pastOrders: newOrders,
            activeOrders: [orderToMove, ...state.activeOrders],
          );
        } else {
          state = state.copyWith(pastOrders: newOrders);
        }
      }
    }
  }

  Future<void> refresh() async {
    await _initFetch();
  }

  Future<Map<String, dynamic>?> fetchOrderDetails(String orderId) async {
    final repo = ref.read(customerOrderRepositoryProvider);
    try {
      final result = await repo.getOrderById(orderId);
      if (result is Map) {
        final updatedOrder = Map<String, dynamic>.from(result);
        // Detail is authoritative: keep the revision guard above any event
        // that may still be queued behind this response.
        ref.read(orderRevisionTrackerProvider).observeOrder(updatedOrder);
        final existsInLists =
            state.activeOrders.any((o) => o['id']?.toString() == orderId) ||
            state.pastOrders.any((o) => o['id']?.toString() == orderId);
        if (existsInLists) {
          upsertOrder(updatedOrder);
        }
        return updatedOrder;
      }
    } catch (e) {
      debugPrint('Error fetching order details: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> estimateOrder({
    required String vendorId,
    required String paymentMethod,
    required String address,
    required List<double> location,
    String? specialRequest,
    int? coinsToUse,
  }) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      PlaceOrderDtoPaymentMethodEnum method;
      if (paymentMethod.startsWith('MOBILE_WALLET')) {
        method = PlaceOrderDtoPaymentMethodEnum.MOBILE_WALLET;
      } else {
        method = PlaceOrderDtoPaymentMethodEnum.CASH_ON_DELIVERY;
      }

      final builder = PlaceOrderDtoBuilder()
        ..vendorId = vendorId
        ..paymentMethod = method
        ..deliveryAddress = address;

      if (specialRequest != null) {
        builder.specialRequest = specialRequest;
      }

      if (coinsToUse != null && coinsToUse > 0) {
        builder.coinsToUse = coinsToUse;
      }

      if (location.length >= 2) {
        builder.deliveryLocation.replace([location[0], location[1]]);
      }

      final result = await repository.estimateOrder(builder.build());
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }
      return null;
    } catch (e) {
      debugPrint('Estimate order error: $e');
      rethrow;
    }
  }

  PlaceCustomOrderDto _buildCustomOrderDto({
    required String type,
    required String pickup,
    required List<double> pickupLocation,
    required String dropoff,
    required List<double> deliveryLocation,
    String? vehicleType,
    String? details,
    String? specialRequest,
    String paymentMethod = 'CASH_ON_DELIVERY',
    int? coinsToUse,
  }) {
    final normalizedVehicle = vehicleType?.trim().toUpperCase();
    final vType = switch (normalizedVehicle) {
      'MOTORCYCLE' => PlaceCustomOrderDtoVehicleTypeEnum.MOTORCYCLE,
      'CAR' => PlaceCustomOrderDtoVehicleTypeEnum.CAR,
      'MINIBUS' => PlaceCustomOrderDtoVehicleTypeEnum.MINIBUS,
      'TUK_TUK' => PlaceCustomOrderDtoVehicleTypeEnum.TUK_TUK,
      'MOTOR_TRICYCLE' => PlaceCustomOrderDtoVehicleTypeEnum.MOTOR_TRICYCLE,
      'QUARTER_TRUCK' => PlaceCustomOrderDtoVehicleTypeEnum.QUARTER_TRUCK,
      'HALF_TRUCK' => PlaceCustomOrderDtoVehicleTypeEnum.HALF_TRUCK,
      'BICYCLE' => PlaceCustomOrderDtoVehicleTypeEnum.BICYCLE,
      _ => PlaceCustomOrderDtoVehicleTypeEnum.MOTORCYCLE,
    };

    final pMethod = paymentMethod.startsWith('MOBILE_WALLET')
        ? PlaceCustomOrderDtoPaymentMethodEnum.MOBILE_WALLET
        : PlaceCustomOrderDtoPaymentMethodEnum.CASH_ON_DELIVERY;

    return PlaceCustomOrderDto((b) => b
      ..type = type == 'ride'
          ? PlaceCustomOrderDtoTypeEnum.RIDE
          : PlaceCustomOrderDtoTypeEnum.CUSTOM_DELIVERY
      ..paymentMethod = pMethod
      ..pickupAddress = pickup
      ..deliveryAddress = dropoff
      ..vehicleType = vType
      ..pickupLocation = ListBuilder<num>(pickupLocation.length >= 2
          ? [pickupLocation[0], pickupLocation[1]]
          : [0.0, 0.0])
      ..deliveryLocation = ListBuilder<num>(deliveryLocation.length >= 2
          ? [deliveryLocation[0], deliveryLocation[1]]
          : [0.0, 0.0])
      ..itemDetails = details
      ..specialRequest = specialRequest
      ..coinsToUse = coinsToUse);
  }

  String? _lastCustomEstimateErrorKey;
  String? get lastCustomEstimateErrorKey => _lastCustomEstimateErrorKey;

  Future<({Map<String, dynamic>? estimate, String? errorKey})>
      estimateCustomOrderDetailed({
    required String type,
    required String pickup,
    required List<double> pickupLocation,
    required String dropoff,
    required List<double> deliveryLocation,
    String? vehicleType,
    String? details,
    String? specialRequest,
    String paymentMethod = 'CASH_ON_DELIVERY',
    int? coinsToUse,
  }) async {
    _lastCustomEstimateErrorKey = null;
    final repo = ref.read(customerOrderRepositoryProvider);
    try {
      final dto = _buildCustomOrderDto(
        type: type,
        pickup: pickup,
        pickupLocation: pickupLocation,
        dropoff: dropoff,
        deliveryLocation: deliveryLocation,
        vehicleType: vehicleType,
        details: details,
        specialRequest: specialRequest,
        paymentMethod: paymentMethod,
        coinsToUse: coinsToUse,
      );

      final result = await repo.estimateCustomOrder(dto);
      if (result is Map) {
        return (estimate: Map<String, dynamic>.from(result), errorKey: null);
      }
      return (estimate: null, errorKey: null);
    } catch (e) {
      debugPrint('Estimate custom order error: $e');
      final key = _extractDioErrorKey(e);
      _lastCustomEstimateErrorKey = key;
      return (estimate: null, errorKey: key);
    }
  }

  Future<Map<String, dynamic>?> estimateCustomOrder({
    required String type,
    required String pickup,
    required List<double> pickupLocation,
    required String dropoff,
    required List<double> deliveryLocation,
    String? vehicleType,
    String? details,
    String? specialRequest,
    String paymentMethod = 'CASH_ON_DELIVERY',
    int? coinsToUse,
  }) async {
    final outcome = await estimateCustomOrderDetailed(
      type: type,
      pickup: pickup,
      pickupLocation: pickupLocation,
      dropoff: dropoff,
      deliveryLocation: deliveryLocation,
      vehicleType: vehicleType,
      details: details,
      specialRequest: specialRequest,
      paymentMethod: paymentMethod,
      coinsToUse: coinsToUse,
    );
    return outcome.estimate;
  }

  (String?, List<Map<String, dynamic>>) _extractOrderPlacementResult(
    dynamic result,
  ) {
    Map<String, dynamic>? payload;
    if (result is Map) {
      if (result['id'] != null) {
        payload = Map<String, dynamic>.from(result);
      } else if (result['data'] is Map) {
        payload = Map<String, dynamic>.from(result['data'] as Map);
      }
    }
    if (payload == null) return (null, const []);

    final primaryId = payload['id']?.toString();
    final rawSplit = payload['splitOrders'];
    final splitOrders = <Map<String, dynamic>>[];
    if (rawSplit is List) {
      for (final item in rawSplit) {
        if (item is Map && item['id'] != null) {
          splitOrders.add(Map<String, dynamic>.from(item));
        }
      }
    }
    return (primaryId, splitOrders);
  }

  Future<(String?, String?, List<Map<String, dynamic>>)> placeOrder({
    required String vendorId,
    required List<CartItem> items,
    required String paymentMethod,
    required String address,
    required List<double> location,
    String? specialRequest,
    int? coinsToUse,
    String? idempotencyKey,
  }) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    
    try {
      PlaceOrderDtoPaymentMethodEnum method;
      if (paymentMethod.startsWith('MOBILE_WALLET')) {
        method = PlaceOrderDtoPaymentMethodEnum.MOBILE_WALLET;
      } else {
        method = PlaceOrderDtoPaymentMethodEnum.CASH_ON_DELIVERY;
      }

      final builder = PlaceOrderDtoBuilder()
        ..vendorId = vendorId
        ..paymentMethod = method
        ..deliveryAddress = address;

      if (specialRequest != null) {
        builder.specialRequest = specialRequest;
      }

      if (coinsToUse != null && coinsToUse > 0) {
        builder.coinsToUse = coinsToUse;
      }

      if (location.length >= 2) {
        builder.deliveryLocation.replace([
          location[0],
          location[1]
        ]);
      }

      final result = await repository.placeOrder(builder.build(),
          idempotencyKey: idempotencyKey);
      ref.invalidateSelf();
      ref.invalidate(coinHistoryProvider);

      final (orderId, splitOrders) = _extractOrderPlacementResult(result);
      return (null, orderId, splitOrders); // Success
    } catch (e) {
      debugPrint('Place order error: $e');
      final mapped = ApiErrorMapper.fromError(e);
      if (mapped != 'common_error_unknown') {
        return (mapped, null, const <Map<String, dynamic>>[]);
      }
      return ('order.error.place_failed', null, const <Map<String, dynamic>>[]);
    }
  }

  Future<PlaceCustomOrderOutcome> placeCustomOrderDetailed({
    required String type,
    required String pickup,
    required List<double> pickupLocation,
    required String dropoff,
    required List<double> deliveryLocation,
    String? vehicleType,
    String? details,
    String? specialRequest,
    String paymentMethod = 'CASH_ON_DELIVERY',
    int? coinsToUse,
    String? idempotencyKey,
  }) async {
    final repo = ref.read(customerOrderRepositoryProvider);
    try {
      final dto = _buildCustomOrderDto(
        type: type,
        pickup: pickup,
        pickupLocation: pickupLocation,
        dropoff: dropoff,
        deliveryLocation: deliveryLocation,
        vehicleType: vehicleType,
        details: details,
        specialRequest: specialRequest,
        paymentMethod: paymentMethod,
        coinsToUse: coinsToUse,
      );

      final result =
          await repo.placeCustomOrder(dto, idempotencyKey: idempotencyKey);

      Map<String, dynamic>? orderMap;
      if (result is Map) {
        final rawData = result['data'];
        if (rawData is Map) {
          orderMap = Map<String, dynamic>.from(rawData);
        } else {
          orderMap = Map<String, dynamic>.from(result);
        }
      }
      final orderId = orderMap?['id']?.toString();
      if (orderMap != null && orderId != null && orderId.isNotEmpty) {
        upsertOrder(orderMap);
      } else {
        ref.invalidateSelf();
      }
      ref.invalidate(coinHistoryProvider);
      return PlaceCustomOrderOutcome(
        orderId: (orderId != null && orderId.isNotEmpty) ? orderId : 'SUCCESS',
        order: orderMap,
      );
    } catch (e) {
      debugPrint('Custom order error: $e');
      return PlaceCustomOrderOutcome(errorKey: _extractDioErrorKey(e));
    }
  }

  Future<String?> placeCustomOrder({
    required String type,
    required String pickup,
    required List<double> pickupLocation,
    required String dropoff,
    required List<double> deliveryLocation,
    String? vehicleType,
    String? details,
    String? specialRequest,
    String paymentMethod = 'CASH_ON_DELIVERY',
    int? coinsToUse,
    String? idempotencyKey,
  }) async {
    final outcome = await placeCustomOrderDetailed(
      type: type,
      pickup: pickup,
      pickupLocation: pickupLocation,
      dropoff: dropoff,
      deliveryLocation: deliveryLocation,
      vehicleType: vehicleType,
      details: details,
      specialRequest: specialRequest,
      paymentMethod: paymentMethod,
      coinsToUse: coinsToUse,
      idempotencyKey: idempotencyKey,
    );
    return outcome.orderId;
  }

  Future<({bool success, String? errorKey})> cancelOrderDetailed(
    String orderId,
    String reason,
  ) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      final result = await repository.cancelOrder(orderId, reason: reason);
      if (result is Map) {
        upsertOrder(Map<String, dynamic>.from(result));
      } else {
        ref.invalidateSelf();
      }
      ref.invalidate(coinHistoryProvider);
      return (success: true, errorKey: null);
    } catch (e) {
      debugPrint('Cancel order error: $e');
      return (success: false, errorKey: _extractDioErrorKey(e));
    }
  }

  Future<bool> cancelOrder(String orderId, String reason) async {
    final res = await cancelOrderDetailed(orderId, reason);
    return res.success;
  }

  Future<CustomerRetrySearchResult> retryCustomSearch(String orderId) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    final result = await repository.retryCustomSearch(orderId);
    if (result.order.isNotEmpty) {
      upsertOrder(result.order);
    }
    ref.invalidate(coinHistoryProvider);
    return result;
  }

  void upsertOrder(Map<String, dynamic> order) {
    final id = order['id']?.toString();
    if (id == null || id.isEmpty) return;
    ref.read(orderRevisionTrackerProvider).observeOrder(order);
    final status = order['status']?.toString() ?? '';
    final isTerminal =
        status == 'DELIVERED' || status == 'CANCELLED' || status == 'REJECTED';

    final nextActive =
        state.activeOrders.where((o) => o['id']?.toString() != id).toList();
    final nextPast =
        state.pastOrders.where((o) => o['id']?.toString() != id).toList();

    if (isTerminal) {
      nextPast.insert(0, order);
    } else {
      nextActive.insert(0, order);
    }

    state = state.copyWith(
      activeOrders: nextActive,
      pastOrders: nextPast,
    );
  }

  Future<bool> markPaymentPaid(
    String orderId, {
    String? receiptPath,
  }) async {
    final repo = ref.read(customerOrderRepositoryProvider);
    try {
      MultipartFile? receipt;
      if (receiptPath != null && receiptPath.isNotEmpty) {
        receipt = await MultipartFile.fromFile(receiptPath);
      }
      final updated = await repo.markPaid(orderId, receipt: receipt);
      if (updated is Map) {
        upsertOrder(Map<String, dynamic>.from(updated));
      } else {
        ref.invalidateSelf();
      }
      return true;
    } catch (e) {
      debugPrint('Mark payment paid error: $e');
      return false;
    }
  }

  Future<bool> rateOrder(
    String orderId,
    int rating,
    String comment, {
    bool includeVendorRating = true,
    bool includeDriverRating = true,
    List<({String fulfillmentId, int rating, String? comment})>? fulfillmentRatings,
    List<({String deliveryGroupId, int rating, String? comment})>? deliveryGroupRatings,
  }) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      final builder = CreateReviewDtoBuilder()
        ..comment = comment.isEmpty ? null : comment;

      if (fulfillmentRatings != null && fulfillmentRatings.isNotEmpty) {
        builder.fulfillmentRatings = ListBuilder<FulfillmentRatingInputDto>(
          fulfillmentRatings.map(
            (e) => FulfillmentRatingInputDto((b) => b
              ..fulfillmentId = e.fulfillmentId
              ..rating = e.rating
              ..comment = e.comment),
          ),
        );
      } else if (includeVendorRating) {
        builder.vendorRating = rating;
      }

      if (deliveryGroupRatings != null && deliveryGroupRatings.isNotEmpty) {
        builder.deliveryGroupRatings = ListBuilder<DeliveryGroupRatingInputDto>(
          deliveryGroupRatings.map(
            (e) => DeliveryGroupRatingInputDto((b) => b
              ..deliveryGroupId = e.deliveryGroupId
              ..rating = e.rating
              ..comment = e.comment),
          ),
        );
      } else if (includeDriverRating) {
        builder.driverRating = rating;
      }

      await repository.rateOrder(orderId, builder.build());
      ref.invalidateSelf();
      return true;
    } catch (e) {
      debugPrint('Rate order error: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>?> estimateMultiVendorOrder({
    required List<String> vendorIds,
    required String paymentMethod,
    required String address,
    required List<double> location,
    int? coinsToUse,
  }) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      final dto = PlaceMultiVendorOrderDto((b) => b
        ..vendorIds = ListBuilder<String>(vendorIds)
        ..paymentMethod = paymentMethod.startsWith('MOBILE_WALLET') ? PlaceMultiVendorOrderDtoPaymentMethodEnum.MOBILE_WALLET : PlaceMultiVendorOrderDtoPaymentMethodEnum.CASH_ON_DELIVERY
        ..deliveryAddress = address
        ..deliveryLocation = ListBuilder<num>(location.length >= 2 ? [location[0], location[1]] : <num>[0.0, 0.0])
        ..coinsToUse = coinsToUse
      );
      final result = await repository.estimateMultiVendor(dto);
      if (result is Map) {
        return Map<String, dynamic>.from(result);
      }
      return null;
    } catch (e) {
      debugPrint('Estimate multi vendor error: $e');
      rethrow;
    }
  }

  Future<(String?, String?, List<Map<String, dynamic>>)> placeMultiVendorOrder({
    required List<String> vendorIds,
    required String paymentMethod,
    required String address,
    required List<double> location,
    String? specialRequest,
    int? coinsToUse,
    String? idempotencyKey,
  }) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      final dto = PlaceMultiVendorOrderDto((b) => b
        ..vendorIds = ListBuilder<String>(vendorIds)
        ..paymentMethod = paymentMethod.startsWith('MOBILE_WALLET') ? PlaceMultiVendorOrderDtoPaymentMethodEnum.MOBILE_WALLET : PlaceMultiVendorOrderDtoPaymentMethodEnum.CASH_ON_DELIVERY
        ..deliveryAddress = address
        ..deliveryLocation = ListBuilder<num>(location.length >= 2 ? [location[0], location[1]] : <num>[0.0, 0.0])
        ..specialRequest = specialRequest
        ..coinsToUse = coinsToUse
      );
      final result = await repository.placeMultiVendorOrder(dto, idempotencyKey: idempotencyKey);
      ref.invalidateSelf();
      ref.invalidate(coinHistoryProvider);
      final (orderId, splitOrders) = _extractOrderPlacementResult(result);
      return (null, orderId, splitOrders);
    } catch (e) {
      debugPrint('Place multi vendor order error: $e');
      final mapped = ApiErrorMapper.fromError(e);
      if (mapped != 'common_error_unknown') {
        return (mapped, null, const <Map<String, dynamic>>[]);
      }
      return (
        'order.error.multi_vendor_place_failed',
        null,
        const <Map<String, dynamic>>[],
      );
    }
  }

  Future<bool> decideAssistOrder(String orderId, {required bool approve, String? deliveryGroupId}) async {
    final repository = ref.read(customerOrderRepositoryProvider);
    try {
      await repository.decideAssistOrder(orderId, approved: approve, deliveryGroupId: deliveryGroupId);
      ref.invalidateSelf();
      return true;
    } catch (e) {
      debugPrint('Customer decide assist error: $e');
      return false;
    }
  }
}

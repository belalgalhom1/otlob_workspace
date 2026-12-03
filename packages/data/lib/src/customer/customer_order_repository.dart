import 'dart:math';

import 'package:api/api.dart';
import '../models/quick_reorder_item.dart';
import '../shared/response_parser.dart';

import 'package:dio/dio.dart';

final _idempotencyRandom = Random.secure();

String _generateFallbackIdempotencyKey(String prefix) {
  final bytes = List<int>.generate(12, (_) => _idempotencyRandom.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$hex';
}

class CustomerRetrySearchResult {
  const CustomerRetrySearchResult({
    required this.order,
    required this.retried,
    required this.alreadySearching,
    required this.alreadyAssigned,
    required this.searchStatus,
  });

  final Map<String, dynamic> order;
  final bool retried;
  final bool alreadySearching;
  final bool alreadyAssigned;
  final OrderSearchStatusDto searchStatus;
}

class CustomerOrderRepository {
  final OrdersApi _api;
  final ReviewsApi _reviewsApi;
  final Dio? dio;
  CustomerOrderRepository(this._api, this._reviewsApi, {this.dio});

  Future<dynamic> getMyOrders({String? status, num limit = 20, num page = 1}) async {
    final response = await _api.ordersControllerGetMyOrdersAsCustomer(
      status: status,
      limit: limit,
      page: page
    );
    return ResponseParser.parseList(response);
  }

  Future<List<QuickReorderItem>> getQuickReorderItems({num limit = 12}) async {
    final response = await _api.ordersControllerGetQuickReorderItems(
      limit: limit,
    );
    final typed = ResponseParser.parseTyped(
      response,
      QuickReorderResponseDto.serializer,
    );
    return typed.items
        .map(QuickReorderItem.fromDto)
        .toList(growable: false);
  }

  Future<dynamic> markPaid(String orderId, {MultipartFile? receipt}) async {
    final response = await _api.ordersControllerCustomerMarkPaid(
      orderId: orderId,
      file: receipt,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> placeCustomOrder(PlaceCustomOrderDto placeCustomOrderDto,
      {String? idempotencyKey}) async {
    final key = idempotencyKey ?? _generateFallbackIdempotencyKey('order');
    final response = await _api.ordersControllerPlaceCustomOrder(
      idempotencyKey: key,
      placeCustomOrderDto: placeCustomOrderDto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> estimateCustomOrder(PlaceCustomOrderDto placeCustomOrderDto) async {
    final response = await _api.ordersControllerEstimateCustomOrder(
      placeCustomOrderDto: placeCustomOrderDto
    );
    return ResponseParser.parse(response);
  }

  Future<OrderFeeEstimateDto> estimateCustomOrderTyped(
    PlaceCustomOrderDto placeCustomOrderDto,
  ) async {
    final response = await _api.ordersControllerEstimateCustomOrder(
      placeCustomOrderDto: placeCustomOrderDto,
    );
    return ResponseParser.parseTyped(
      response,
      OrderFeeEstimateDto.serializer,
    );
  }

  Future<dynamic> placeOrder(PlaceOrderDto dto, {String? idempotencyKey}) async {
    final key = idempotencyKey ?? _generateFallbackIdempotencyKey('order');
    final response = await _api.ordersControllerPlaceOrder(
      idempotencyKey: key,
      placeOrderDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> estimateOrder(PlaceOrderDto dto) async {
    final response = await _api.ordersControllerEstimateOrder(placeOrderDto: dto);
    return ResponseParser.parse(response);
  }

  Future<dynamic> cancelOrder(String orderId, {String? reason}) async {
    final trimmedReason = reason?.trim();
    final response = await _api.ordersControllerCancelOrder(
      orderId: orderId,
      cancelOrderDto: CancelOrderDto((b) {
        if (trimmedReason != null && trimmedReason.isNotEmpty) {
          b.reason = trimmedReason;
        }
      }),
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> getOrderById(String orderId) async {
    final response = await _api.ordersControllerGetOne(orderId: orderId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> rateOrder(String orderId, CreateReviewDto dto) async {
    final response = await _reviewsApi.reviewsControllerSubmitReview(
      orderId: orderId,
      createReviewDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> placeMultiVendorOrder(PlaceMultiVendorOrderDto dto, {String? idempotencyKey}) async {
    final key = idempotencyKey ?? _generateFallbackIdempotencyKey('mvo');
    final response = await _api.ordersControllerPlaceMultiVendorOrder(
      idempotencyKey: key,
      placeMultiVendorOrderDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> estimateMultiVendor(PlaceMultiVendorOrderDto dto) async {
    final response = await _api.ordersControllerEstimateMultiVendor(
      placeMultiVendorOrderDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> decideAssistOrder(String orderId, {required bool approved, String? deliveryGroupId}) async {
    final dto = CustomerDecideAssistDto((b) => b..approved = approved);
    final response = deliveryGroupId != null && deliveryGroupId.isNotEmpty
        ? await _api.orderAssistDecisionControllerDecideAssist(
            orderId: orderId,
            deliveryGroupId: deliveryGroupId,
            customerDecideAssistDto: dto,
          )
        : await _api.orderAssistDecisionControllerDecideAssistOrder(
            orderId: orderId,
            customerDecideAssistDto: dto,
          );
    return ResponseParser.parse(response);
  }

  Future<NearbyDriversResponseDto> getCustomNearbyDrivers({
    required double lat,
    required double lng,
    VehicleType? vehicleType,
    CustomOrderPreviewType? type,
  }) async {
    final response = await _api.ordersControllerGetCustomNearbyDrivers(
      lat: lat,
      lng: lng,
      vehicleType: vehicleType,
      type: type,
    );
    return ResponseParser.parseTyped(
      response,
      NearbyDriversResponseDto.serializer,
    );
  }

  Future<OrderSearchStatusDto> getOrderSearchStatus(String orderId) async {
    final response = await _api.ordersControllerGetSearchStatus(
      orderId: orderId,
    );
    return ResponseParser.parseTyped(
      response,
      OrderSearchStatusDto.serializer,
    );
  }

  Future<CustomerRetrySearchResult> retryCustomSearch(String orderId) async {
    final response = await _api.ordersControllerRetryCustomSearch(
      orderId: orderId,
    );
    final parsed = ResponseParser.parse(response);
    if (parsed is! Map) {
      throw StateError('Unexpected retryCustomSearch payload: $parsed');
    }
    final map = Map<String, dynamic>.from(parsed);
    final rawStatus = map['searchStatus'];
    final searchStatus = standardSerializers.deserializeWith(
      OrderSearchStatusDto.serializer,
      rawStatus,
    );
    if (searchStatus == null) {
      throw StateError('Failed to parse searchStatus from retryCustomSearch');
    }
    return CustomerRetrySearchResult(
      order: map['order'] is Map
          ? Map<String, dynamic>.from(map['order'] as Map)
          : const <String, dynamic>{},
      retried: map['retried'] == true,
      alreadySearching: map['alreadySearching'] == true,
      alreadyAssigned: map['alreadyAssigned'] == true,
      searchStatus: searchStatus,
    );
  }
}

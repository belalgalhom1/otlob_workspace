import 'dart:math';

import 'package:api/api.dart';
import '../shared/response_parser.dart';

final _adminIdempotencyRandom = Random.secure();

String _generateAdminIdempotencyKey() {
  final bytes =
      List<int>.generate(12, (_) => _adminIdempotencyRandom.nextInt(256));
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return 'admin_${DateTime.now().microsecondsSinceEpoch}_$hex';
}

class AdminOrdersRepository {
  final OrdersApi _api;
  AdminOrdersRepository(this._api);

  Future<List<dynamic>> getOrders() async {
    final response = await _api.ordersControllerAdminFindAll();
    return ResponseParser.parseList(response);
  }

  Future<dynamic> ordersAdminPlaceDirectOrder(
      {required PlaceDirectOrderDto placeDirectOrderDto, String? idempotencyKey}) async {
    final key = idempotencyKey ?? _generateAdminIdempotencyKey();
    final response = await _api.ordersControllerAdminPlaceDirectOrder(
      idempotencyKey: key,
      placeDirectOrderDto: placeDirectOrderDto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> ordersFindAll({
    String? vendorId,
    String? driverId,
    String? status,
    DateTime? from,
    DateTime? to,
    num? limit = 20,
    num? page = 1,
  }) async {
    final response = await _api.ordersControllerAdminFindAll(
      vendorId: vendorId,
      driverId: driverId,
      status: status,
      from: from?.toUtc().toIso8601String(),
      to: to?.toUtc().toIso8601String(),
      limit: limit,
      page: page,
    );
    return ResponseParser.parse(response);
  }

  /// Fetches every page of orders within the inclusive `[from, to]` date-time
  /// window (up to [maxPages] * 50 orders) for comprehensive PDF/report exports.
  Future<List<Map<String, dynamic>>> fetchAllOrdersInRange({
    required DateTime from,
    required DateTime to,
    String? vendorId,
    String? driverId,
    String? status,
    int maxPages = 40,
  }) async {
    final all = <Map<String, dynamic>>[];
    for (var page = 1; page <= maxPages; page++) {
      final raw = await ordersFindAll(
        vendorId: vendorId,
        driverId: driverId,
        status: status,
        from: from,
        to: to,
        limit: 50,
        page: page,
      );
      final List<dynamic> batch;
      int totalPages = 1;
      if (raw is Map) {
        batch = raw['orders'] is List ? raw['orders'] as List<dynamic> : const [];
        final parsedTotalPages =
            int.tryParse((raw['totalPages'] ?? 1).toString()) ?? 1;
        totalPages = parsedTotalPages < 1 ? 1 : parsedTotalPages;
      } else if (raw is List) {
        batch = raw;
      } else {
        batch = const [];
      }
      for (final item in batch) {
        if (item is Map) {
          all.add(Map<String, dynamic>.from(item));
        }
      }
      if (page >= totalPages || batch.isEmpty) break;
    }
    return all;
  }

  Future<dynamic> ordersUpdate({required String orderId, required UpdateOrderStatusDto updateOrderStatusDto}) async {
    // Note: Reusing vendor update status for admin as there's no specific admin update status endpoint
    final response = await _api.ordersControllerVendorUpdateStatus(orderId: orderId, updateOrderStatusDto: updateOrderStatusDto);
    return ResponseParser.parse(response);
  }

  Future<dynamic> getOrderById(String orderId) async {
    final response = await _api.ordersControllerGetOne(orderId: orderId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> acceptFulfillment(String fulfillmentId) async {
    final response = await _api.ordersControllerAcceptFulfillment(fulfillmentId: fulfillmentId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> rejectFulfillment(String fulfillmentId, {required String reason, String code = 'OTHER'}) async {
    final dto = RejectVendorFulfillmentDto((b) => b
      ..reason = reason
      ..code = RejectVendorFulfillmentDtoCodeEnum.valueOf(code));
    final response = await _api.ordersControllerRejectFulfillment(
      fulfillmentId: fulfillmentId,
      rejectVendorFulfillmentDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> editFulfillmentItems(
    String fulfillmentId,
    EditVendorOrderItemsDto dto,
  ) async {
    final response = await _api.ordersControllerEditFulfillmentItems(
      fulfillmentId: fulfillmentId,
      editVendorOrderItemsDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> cancelOrder(
    String orderId, {
    String? reason,
    DeliveryIncidentResponsibility? responsibility,
    String? responsibleDriverId,
  }) async {
    final trimmedReason = reason?.trim();
    final trimmedDriverId = responsibleDriverId?.trim();
    final response = await _api.ordersControllerCancelOrder(
      orderId: orderId,
      cancelOrderDto: CancelOrderDto((b) {
        if (trimmedReason != null && trimmedReason.isNotEmpty) {
          b.reason = trimmedReason;
        }
        if (responsibility != null) {
          b.responsibility = responsibility;
        }
        if (trimmedDriverId != null && trimmedDriverId.isNotEmpty) {
          b.responsibleDriverId = trimmedDriverId;
        }
      }),
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> assignDriver({
    required String orderId,
    required String driverId,
    String? deliveryGroupId,
    DeliveryIncidentResponsibility? previousDriverResponsibility,
    String? reassignmentReason,
  }) async {
    final trimmedReason = reassignmentReason?.trim();
    final dto = AdminAssignDriverDto((b) {
      b.driverId = driverId;
      if (deliveryGroupId != null && deliveryGroupId.isNotEmpty) {
        b.deliveryGroupId = deliveryGroupId;
      }
      if (previousDriverResponsibility != null) {
        b.previousDriverResponsibility = previousDriverResponsibility;
      }
      if (trimmedReason != null && trimmedReason.isNotEmpty) {
        b.reassignmentReason = trimmedReason;
      }
    });
    final response = await _api.ordersControllerAdminForceAssignDriver(
      orderId: orderId,
      adminAssignDriverDto: dto,
    );
    return ResponseParser.parse(response);
  }
}

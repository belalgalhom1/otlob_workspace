import 'package:api/api.dart';
import '../shared/response_parser.dart';

class VendorOrdersRepository {
  final OrdersApi _ordersApi;
  VendorOrdersRepository(this._ordersApi);

  Future<dynamic> getOrders(
    String vendorId, {
    String? status,
    DateTime? from,
    DateTime? to,
    num limit = 20,
    num page = 1,
  }) async {
    final response = await _ordersApi.ordersControllerGetVendorOrders(
      vendorId: vendorId,
      status: status,
      from: from?.toUtc().toIso8601String(),
      to: to?.toUtc().toIso8601String(),
      limit: limit,
      page: page,
    );
    return ResponseParser.parseList(response);
  }

  /// Alias kept for backward compatibility — delegates to [getOrders].
  Future<dynamic> ordersFindAll({
    required String vendorId,
    String? status,
    DateTime? from,
    DateTime? to,
    num limit = 20,
    num page = 1,
  }) async {
    return ResponseParser.parse(
      await _ordersApi.ordersControllerGetVendorOrders(
        vendorId: vendorId,
        status: status,
        from: from?.toUtc().toIso8601String(),
        to: to?.toUtc().toIso8601String(),
        limit: limit,
        page: page,
      ),
    );
  }

  /// Fetches every page of vendor-scoped orders within the inclusive
  /// `[from, to]` date-time window (up to [maxPages] * 50 orders).
  Future<List<Map<String, dynamic>>> fetchAllOrdersInRange({
    required String vendorId,
    required DateTime from,
    required DateTime to,
    String? status,
    int maxPages = 40,
  }) async {
    final all = <Map<String, dynamic>>[];
    for (var page = 1; page <= maxPages; page++) {
      final raw = await ordersFindAll(
        vendorId: vendorId,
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

  Future<dynamic> updateStatus({required String orderId, required UpdateOrderStatusDto dto}) async {
    final response = await _ordersApi.ordersControllerVendorUpdateStatus(orderId: orderId, updateOrderStatusDto: dto);
    return ResponseParser.parse(response);
  }

  /// Alias kept for backward compatibility — delegates to [updateStatus].
  Future<dynamic> ordersUpdate({required String orderId, required UpdateOrderStatusDto updateOrderStatusDto}) async {
    return updateStatus(orderId: orderId, dto: updateOrderStatusDto);
  }

  Future<dynamic> getOrderById(String orderId) async {
    final response = await _ordersApi.ordersControllerGetOne(orderId: orderId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> acceptFulfillment(String fulfillmentId) async {
    final response = await _ordersApi.ordersControllerAcceptFulfillment(fulfillmentId: fulfillmentId);
    return ResponseParser.parse(response);
  }

  Future<dynamic> rejectFulfillment(String fulfillmentId, {required String reason, String code = 'OTHER'}) async {
    final dto = RejectVendorFulfillmentDto((b) => b
      ..reason = reason
      ..code = RejectVendorFulfillmentDtoCodeEnum.valueOf(code));
    final response = await _ordersApi.ordersControllerRejectFulfillment(
      fulfillmentId: fulfillmentId,
      rejectVendorFulfillmentDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> editFulfillmentItems(
    String fulfillmentId,
    EditVendorOrderItemsDto dto,
  ) async {
    final response = await _ordersApi.ordersControllerEditFulfillmentItems(
      fulfillmentId: fulfillmentId,
      editVendorOrderItemsDto: dto,
    );
    return ResponseParser.parse(response);
  }

  Future<dynamic> cancelOrder(String orderId, {String? reason}) async {
    final trimmedReason = reason?.trim();
    final response = await _ordersApi.ordersControllerCancelOrder(
      orderId: orderId,
      cancelOrderDto: CancelOrderDto((b) {
        if (trimmedReason != null && trimmedReason.isNotEmpty) {
          b.reason = trimmedReason;
        }
      }),
    );
    return ResponseParser.parse(response);
  }
}

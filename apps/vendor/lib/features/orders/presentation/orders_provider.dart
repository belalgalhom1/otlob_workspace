import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:core/core.dart';
import 'package:vendor/core/providers.dart';
import 'package:api/api.dart';

part 'orders_provider.g.dart';

class OrdersStateData {
  final List<dynamic> orders;
  final int total;
  final Map<String, dynamic> params;
  final int completedTotal;

  OrdersStateData(
    this.orders,
    this.total,
    this.params, {
    int? completedTotal,
  }) : completedTotal = completedTotal ?? _countDeliveredOrders(orders);

  static int _countDeliveredOrders(List<dynamic> orders) {
    int count = 0;
    for (final o in orders) {
      if (o is Map && o['status']?.toString() == 'DELIVERED') {
        count++;
      }
    }
    return count;
  }
}

class OrdersRefreshError extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? value) => state = value;
}

final ordersRefreshErrorProvider =
    NotifierProvider<OrdersRefreshError, String?>(OrdersRefreshError.new);

@Riverpod(keepAlive: true)
class OrdersNotifier extends _$OrdersNotifier {
  @override
  AsyncValue<OrdersStateData> build() {
    ref.listen<String?>(activeVendorProvider, (prev, next) {
      if (next != null && next.isNotEmpty && next != prev) {
        final currentParams =
            state.hasValue ? state.value!.params : const <String, dynamic>{};
        fetchOrders(params: currentParams);
      }
    });
    return const AsyncValue.loading();
  }

  void clear() {
    ref.read(orderRevisionTrackerProvider).clear();
    state = AsyncValue.data(OrdersStateData([], 0, {}));
  }

  Future<void> fetchOrders({Map<String, dynamic>? params}) async {
    final authRepo = ref.read(sharedAuthRepositoryProvider);
    if (!await authRepo.isLoggedIn()) {
      clear();
      return;
    }
    final effectiveParams = params ??
        (state.hasValue ? state.value!.params : const <String, dynamic>{});
    final isInitialLoad = !state.hasValue;
    if (isInitialLoad) {
      state = const AsyncValue.loading();
    }

    try {
      final role = await authRepo.getUserRole();
      final status = effectiveParams['status'];
      final page = effectiveParams['page'] ?? 1;
      final limit = effectiveParams['limit'] ?? 20;

      dynamic result;
      if (role == 'VENDOR_MEMBER') {
        String? vendorId = ref.read(activeVendorProvider);
        if (vendorId == null || vendorId.isEmpty) {
          final memberships = await authRepo.getVendorMemberships();
          if (memberships.isNotEmpty && memberships.first is Map) {
            vendorId = (memberships.first as Map)['vendorId']?.toString();
            if (vendorId != null && vendorId.isNotEmpty) {
              await ref
                  .read(activeVendorProvider.notifier)
                  .setActiveVendor(vendorId);
            }
          }
        }
        final targetVendorId =
            (vendorId != null && vendorId.isNotEmpty) ? vendorId : 'my';
        result = await ref.read(vendorOrdersRepositoryProvider).ordersFindAll(
          vendorId: targetVendorId,
          page: page,
          limit: limit,
          status: status,
        );
      } else {
        result = await ref.read(adminOrdersRepositoryProvider).ordersFindAll(
          page: page,
          limit: limit,
          status: status,
        );
      }

      final orders = result['orders'] ?? result['items'] ?? [];
      // Seed the realtime revision guard with the authoritative snapshot so a
      // socket event that was already in flight cannot regress it.
      if (orders is List) {
        final revisions = ref.read(orderRevisionTrackerProvider);
        for (final order in orders) {
          revisions.observeOrder(order);
        }
      }
      final rawCompleted = result is Map ? result['completedTotal'] : null;
      final int? completedTotal = rawCompleted is num
          ? rawCompleted.toInt()
          : int.tryParse(rawCompleted?.toString() ?? '');
      state = AsyncValue.data(
        OrdersStateData(
          orders,
          result['total'] ?? 0,
          effectiveParams,
          completedTotal: completedTotal,
        ),
      );
      ref.read(ordersRefreshErrorProvider.notifier).set(null);
    } catch (e, st) {
      if (state.hasValue) {
        // Refresh/pagination failure: keep the stale list visible and flag
        // the error on a side channel so the screen can offer a retry.
        ref
            .read(ordersRefreshErrorProvider.notifier)
            .set(ApiErrorMapper.fromError(e));
      } else {
        state = AsyncValue.error(e, st);
      }
    }
  }

  
  void updateOrderStatusFast(
    String orderId,
    String newStatus, {
    bool isFulfillmentDelta = false,
    String? fulfillmentId,
  }) {
    if (!state.hasValue) return;
    final currentData = state.value!;
    final newOrders = List<dynamic>.from(currentData.orders);
    final index = newOrders.indexWhere((o) => o['id'] == orderId);
    if (index == -1) return;

    final Map<String, dynamic> updatedOrder =
        Map<String, dynamic>.from(newOrders[index]);
    final previousStatus = updatedOrder['status']?.toString();
    final isMultiVendorPortion = updatedOrder['myFulfillmentStatus'] != null;
    final myFulfillmentId = updatedOrder['myFulfillmentId']?.toString();

    bool updatedChild = false;
    if (isFulfillmentDelta &&
        fulfillmentId != null &&
        updatedOrder['vendorFulfillments'] is List) {
      final fulfillments = List<dynamic>.from(
        updatedOrder['vendorFulfillments'] as List,
      );
      for (int i = 0; i < fulfillments.length; i++) {
        final f = fulfillments[i];
        if (f is Map && f['id']?.toString() == fulfillmentId) {
          fulfillments[i] = {...f, 'status': newStatus};
          updatedChild = true;
        }
      }
      if (updatedChild) {
        updatedOrder['vendorFulfillments'] = fulfillments;
      }
    }

    final matchesMyFulfillment = fulfillmentId == null ||
        myFulfillmentId == null ||
        myFulfillmentId == fulfillmentId;

    bool changed = updatedChild;
    if (!isFulfillmentDelta) {
      if (isMultiVendorPortion) {
        updatedOrder['orderStatus'] = newStatus;
      } else {
        updatedOrder['status'] = newStatus;
      }
      changed = true;
    } else if (matchesMyFulfillment) {
      updatedOrder['status'] = newStatus;
      if (isMultiVendorPortion) {
        updatedOrder['myFulfillmentStatus'] = newStatus;
      }
      changed = true;
    }

    if (changed) {
      final updatedStatus = updatedOrder['status']?.toString();
      int nextCompletedTotal = currentData.completedTotal;
      if (previousStatus != 'DELIVERED' && updatedStatus == 'DELIVERED') {
        nextCompletedTotal++;
      } else if (previousStatus == 'DELIVERED' &&
          updatedStatus != 'DELIVERED' &&
          nextCompletedTotal > 0) {
        nextCompletedTotal--;
      }
      newOrders[index] = updatedOrder;
      state = AsyncValue.data(
        OrdersStateData(
          newOrders,
          currentData.total,
          currentData.params,
          completedTotal: nextCompletedTotal,
        ),
      );
    }
  }

  Future<void> updateOrderStatus(
    String orderId,
    String nextStatus, {
    int? estimatedPrepTime,
    String? fulfillmentId,
  }) async {
    Map<String, dynamic> currentParams = const {};
    if (state.hasValue) {
      currentParams = state.value!.params;
    }

    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    if (role == 'VENDOR_MEMBER') {
       await ref.read(vendorOrdersRepositoryProvider).ordersUpdate(
         orderId: orderId,
         updateOrderStatusDto: UpdateOrderStatusDto((b) => b
          ..status = UpdateOrderStatusDtoStatusEnum.valueOf(nextStatus)
          ..estimatedPrepTime = estimatedPrepTime?.toDouble()
          ..fulfillmentId = fulfillmentId
         ),
       );
    } else {
       await ref.read(adminOrdersRepositoryProvider).ordersUpdate(
         orderId: orderId,
         updateOrderStatusDto: UpdateOrderStatusDto((b) => b
          ..status = UpdateOrderStatusDtoStatusEnum.valueOf(nextStatus)
          ..estimatedPrepTime = estimatedPrepTime?.toDouble()
          ..fulfillmentId = fulfillmentId
         ),
       );
    }

    await fetchOrders(params: currentParams);
  }

  Future<void> cancelOrder(
    String orderId,
    String reason, {
    String? fulfillmentId,
    DeliveryIncidentResponsibility? responsibility,
    String? responsibleDriverId,
  }) async {
    Map<String, dynamic> currentParams = const {};
    if (state.hasValue) {
      currentParams = state.value!.params;
    }

    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    if (fulfillmentId != null && fulfillmentId.isNotEmpty) {
      if (role == 'VENDOR_MEMBER') {
        await ref.read(vendorOrdersRepositoryProvider).ordersUpdate(
          orderId: orderId,
          updateOrderStatusDto: UpdateOrderStatusDto((b) => b
            ..status = UpdateOrderStatusDtoStatusEnum.CANCELLED
            ..note = reason
            ..fulfillmentId = fulfillmentId),
        );
      } else {
        await ref.read(adminOrdersRepositoryProvider).ordersUpdate(
          orderId: orderId,
          updateOrderStatusDto: UpdateOrderStatusDto((b) => b
            ..status = UpdateOrderStatusDtoStatusEnum.CANCELLED
            ..note = reason
            ..fulfillmentId = fulfillmentId),
        );
      }
    } else if (role == 'VENDOR_MEMBER') {
      await ref
          .read(vendorOrdersRepositoryProvider)
          .cancelOrder(orderId, reason: reason);
    } else {
      await ref
          .read(adminOrdersRepositoryProvider)
          .cancelOrder(
            orderId,
            reason: reason,
            responsibility: responsibility,
            responsibleDriverId: responsibleDriverId,
          );
    }

    await fetchOrders(params: currentParams);
  }

  Future<void> acceptFulfillment(String fulfillmentId) async {
    Map<String, dynamic> currentParams = const {};
    if (state.hasValue) {
      currentParams = state.value!.params;
    }

    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    if (role == 'VENDOR_MEMBER') {
      await ref.read(vendorOrdersRepositoryProvider).acceptFulfillment(fulfillmentId);
    } else {
      await ref.read(adminOrdersRepositoryProvider).acceptFulfillment(fulfillmentId);
    }

    await fetchOrders(params: currentParams);
  }

  Future<void> rejectFulfillment(String fulfillmentId, String reason, {String code = 'OTHER'}) async {
    Map<String, dynamic> currentParams = const {};
    if (state.hasValue) {
      currentParams = state.value!.params;
    }

    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    if (role == 'VENDOR_MEMBER') {
      await ref.read(vendorOrdersRepositoryProvider).rejectFulfillment(fulfillmentId, reason: reason, code: code);
    } else {
      await ref.read(adminOrdersRepositoryProvider).rejectFulfillment(fulfillmentId, reason: reason, code: code);
    }

    await fetchOrders(params: currentParams);
  }

  Future<dynamic> editFulfillmentItems(
    String fulfillmentId,
    EditVendorOrderItemsDto dto,
  ) async {
    Map<String, dynamic> currentParams = const {};
    if (state.hasValue) {
      currentParams = state.value!.params;
    }

    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    final updated = role == 'VENDOR_MEMBER'
        ? await ref
            .read(vendorOrdersRepositoryProvider)
            .editFulfillmentItems(fulfillmentId, dto)
        : await ref
            .read(adminOrdersRepositoryProvider)
            .editFulfillmentItems(fulfillmentId, dto);

    await fetchOrders(params: currentParams);
    return updated;
  }
}



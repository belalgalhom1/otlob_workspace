import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';

/// Fetches all orders for the active date range from the backend and exports
/// a comprehensive, bilingual (Arabic RTL / English LTR) detailed PDF report.
class DailyOrdersPdfExportHelper {
  static DateTime _startOfLocalDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 0, 0, 0);

  static DateTime _endOfLocalDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  static String _formatPeriodLabel(DateTimeRange range) {
    final s = AppDateRangePicker.formatIso(range.start);
    final e = AppDateRangePicker.formatIso(range.end);
    return s == e ? s : '$s - $e';
  }

  static bool _isTodayOnly(DateTimeRange range) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final s = DateTime(range.start.year, range.start.month, range.start.day);
    final e = DateTime(range.end.year, range.end.month, range.end.day);
    return s == today && e == today;
  }

  static Future<void> exportPlatformOrdersPdf({
    required BuildContext context,
    required WidgetRef ref,
    required DateTimeRange range,
  }) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final repo = ref.read(adminOrdersRepositoryProvider);
    final rawOrders = await repo.fetchAllOrdersInRange(
      from: _startOfLocalDay(range.start),
      to: _endOfLocalDay(range.end),
    );
    if (!context.mounted) return;

    final mapped = rawOrders
        .map((o) => mapOrder(o, isArabic: isArabic, isVendorScoped: false))
        .toList();

    final periodLabel = _formatPeriodLabel(range);
    final isToday = _isTodayOnly(range);

    await DataExportService.exportDetailedOrdersPdfReport(
      context: context,
      reportTitle: isToday
          ? (isArabic ? 'تقرير تفاصيل طلبات اليوم' : "Today's Detailed Orders Report")
          : (isArabic ? 'تقرير تفاصيل الطلبات' : 'Detailed Orders Report'),
      periodLabel: periodLabel,
      entityName: isArabic ? 'منصة اطلب - جميع الطلبات' : 'Otlob Platform - All Orders',
      orders: mapped,
      isVendorScoped: false,
      isRtl: isArabic,
      filenamePrefix: isToday ? 'platform_orders_today' : 'platform_orders_report',
    );
  }

  static Future<void> exportVendorOrdersPdf({
    required BuildContext context,
    required WidgetRef ref,
    required DateTimeRange range,
    String? vendorId,
  }) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final resolvedVendorId = vendorId ?? ref.read(activeVendorProvider);
    if (resolvedVendorId == null || resolvedVendorId.isEmpty) return;

    final repo = ref.read(vendorOrdersRepositoryProvider);
    final rawOrders = await repo.fetchAllOrdersInRange(
      vendorId: resolvedVendorId,
      from: _startOfLocalDay(range.start),
      to: _endOfLocalDay(range.end),
    );
    if (!context.mounted) return;

    final mapped = rawOrders
        .map((o) => mapOrder(o, isArabic: isArabic, isVendorScoped: true))
        .toList();

    String? entityName;
    if (mapped.isNotEmpty && mapped.first.storeNames.isNotEmpty) {
      entityName = mapped.first.storeNames;
    }

    final periodLabel = _formatPeriodLabel(range);
    final isToday = _isTodayOnly(range);

    await DataExportService.exportDetailedOrdersPdfReport(
      context: context,
      reportTitle: isToday
          ? (isArabic ? 'تقرير تفاصيل طلبات اليوم' : "Today's Detailed Orders Report")
          : (isArabic ? 'تقرير تفاصيل الطلبات' : 'Detailed Orders Report'),
      periodLabel: periodLabel,
      entityName: entityName,
      orders: mapped,
      isVendorScoped: true,
      isRtl: isArabic,
      filenamePrefix: isToday ? 'vendor_orders_today' : 'vendor_orders_report',
    );
  }

  static DetailedOrderExportData mapOrder(
    Map<String, dynamic> order, {
    required bool isArabic,
    required bool isVendorScoped,
  }) {
    final financials =
        order['financials'] is Map ? order['financials'] as Map : null;
    final orderType = OrderTypeHelper.resolve(order);
    final statusCode = (order['status']?.toString() ?? 'PENDING').toUpperCase();

    final customer = order['customer'] is Map ? order['customer'] as Map : null;
    final customerUser =
        customer?['user'] is Map ? customer!['user'] as Map : null;
    final customerName = (customerUser?['name'] ??
                customer?['name'] ??
                order['customerName'] ??
                (isArabic ? 'عميل' : 'Customer'))
            .toString()
            .trim();
    final customerPhone =
        (customerUser?['phone'] ?? customer?['phone'] ?? order['customerPhone'])
            ?.toString()
            .trim();

    // Stores & branches (vendorFulfillments + financials.storePayments)
    final fulfillments = (order['vendorFulfillments'] is List)
        ? (order['vendorFulfillments'] as List).whereType<Map>().toList()
        : const <Map>[];
    final storePayments = (financials?['storePayments'] is List)
        ? (financials!['storePayments'] as List).whereType<Map>().toList()
        : const <Map>[];

    final storePaymentByFulfillmentId = <String, Map>{};
    final storePaymentByVendorId = <String, Map>{};
    for (final sp in storePayments) {
      final fid = sp['fulfillmentId']?.toString();
      if (fid != null && fid.isNotEmpty) storePaymentByFulfillmentId[fid] = sp;
      final vid = sp['vendorId']?.toString();
      if (vid != null && vid.isNotEmpty) storePaymentByVendorId[vid] = sp;
    }

    final storeNameByFulfillmentId = <String, String>{};
    final storeNamesList = <String>[];
    final portions = <DetailedOrderVendorPortionExportData>[];

    for (final f in fulfillments) {
      final vendor = f['vendor'] is Map ? f['vendor'] as Map : null;
      final branch = f['vendorBranch'] is Map ? f['vendorBranch'] as Map : null;
      final storeName = _pickLocalized(
        vendor?['storeName'],
        vendor?['storeNameAr'],
        isArabic: isArabic,
      );
      final branchName = _pickLocalized(
        branch?['name'],
        branch?['nameAr'],
        isArabic: isArabic,
      );
      if (storeName.isNotEmpty && !storeNamesList.contains(storeName)) {
        storeNamesList.add(storeName);
      }
      final fid = f['id']?.toString();
      if (fid != null && fid.isNotEmpty && storeName.isNotEmpty) {
        storeNameByFulfillmentId[fid] = storeName;
      }

      final sp = (fid != null ? storePaymentByFulfillmentId[fid] : null) ??
          (f['vendorId'] != null
              ? storePaymentByVendorId[f['vendorId'].toString()]
              : null);
      final pStatus = (f['status']?.toString() ?? statusCode).toUpperCase();
      final pSub = _num(sp?['subtotal'] ?? f['subtotal']);
      final pContracted = (sp?['isContracted'] ??
              f['isContracted'] ??
              branch?['isContracted'] ??
              vendor?['isContracted']) ==
          true;
      final pRate = _num(
        sp?['commissionRate'] ??
            f['commissionRate'] ??
            branch?['commissionRate'] ??
            vendor?['commissionRate'],
      );
      final pComm = _num(
        sp?['commissionAmount'] ??
            (pContracted ? pSub * (pRate / 100.0) : 0.0),
      );
      final pNet = _nullableNum(sp?['cashToPay'] ?? sp?['netPayout']) ??
          (pSub - pComm).clamp(0.0, double.infinity);

      portions.add(
        DetailedOrderVendorPortionExportData(
          storeName: storeName.isNotEmpty
              ? storeName
              : (isArabic ? 'متجر' : 'Store'),
          branchName: branchName.isNotEmpty ? branchName : null,
          status: _statusLabel(pStatus, isArabic: isArabic),
          subtotal: pSub,
          commissionRate: pRate,
          commissionAmount: pComm,
          netPayout: pNet,
          isContracted: pContracted,
        ),
      );
    }

    if (storeNamesList.isEmpty && order['vendor'] is Map) {
      final v = order['vendor'] as Map;
      final name = _pickLocalized(
        v['storeName'],
        v['storeNameAr'],
        isArabic: isArabic,
      );
      if (name.isNotEmpty) storeNamesList.add(name);
    }

    // Drivers (deliveryGroups + top-level driver fallback)
    final driverNamesList = <String>[];
    String? driverPhone;
    final groups = (order['deliveryGroups'] is List)
        ? (order['deliveryGroups'] as List).whereType<Map>().toList()
        : const <Map>[];
    for (final g in groups) {
      for (final key in const ['primaryDriver', 'assistDriver']) {
        final d = g[key] is Map ? g[key] as Map : null;
        if (d == null) continue;
        final u = d['user'] is Map ? d['user'] as Map : null;
        final name = (u?['name'] ?? d['name'] ?? '').toString().trim();
        if (name.isNotEmpty && !driverNamesList.contains(name)) {
          driverNamesList.add(name);
        }
        driverPhone ??= (u?['phone'] ?? d['phone'])?.toString().trim();
      }
    }
    if (driverNamesList.isEmpty && order['driver'] is Map) {
      final d = order['driver'] as Map;
      final u = d['user'] is Map ? d['user'] as Map : null;
      final name = (u?['name'] ?? d['name'] ?? '').toString().trim();
      if (name.isNotEmpty) driverNamesList.add(name);
      driverPhone ??= (u?['phone'] ?? d['phone'])?.toString().trim();
    }

    // Order Items
    final rawItems = (order['items'] is List)
        ? (order['items'] as List).whereType<Map>().toList()
        : const <Map>[];
    final items = <DetailedOrderItemExportData>[];
    for (final it in rawItems) {
      final product = it['product'] is Map ? it['product'] as Map : null;
      final variant = it['variant'] is Map ? it['variant'] as Map : null;
      final itemName = _pickLocalized(
        it['productName'] ?? product?['name'],
        product?['nameAr'] ?? it['productNameAr'],
        isArabic: isArabic,
      );
      final variantName = _pickLocalized(
        it['variantName'] ?? variant?['name'],
        variant?['nameAr'],
        isArabic: isArabic,
      );
      final opts = <String>[];
      if (it['selectedOptions'] is List) {
        for (final opt in (it['selectedOptions'] as List).whereType<Map>()) {
          final optObj = opt['option'] is Map ? opt['option'] as Map : null;
          final label = _pickLocalized(
            opt['optionName'] ?? optObj?['name'],
            optObj?['nameAr'],
            isArabic: isArabic,
          );
          if (label.isNotEmpty) opts.add(label);
        }
      }
      final fid = it['fulfillmentId']?.toString();
      items.add(
        DetailedOrderItemExportData(
          name: itemName.isNotEmpty ? itemName : (isArabic ? 'منتج' : 'Item'),
          variantName: variantName.isNotEmpty ? variantName : null,
          options: opts,
          quantity: _num(it['quantity']).round().clamp(1, 99999),
          unitPrice: _num(it['unitPrice']),
          totalPrice: _num(it['totalPrice']),
          isRejected: it['rejectedAt'] != null,
          specialRequest: it['specialRequest']?.toString().trim(),
          storeName: fid != null ? storeNameByFulfillmentId[fid] : null,
        ),
      );
    }

    // Financials (exact backend-projected values)
    final subtotal = _num(
      isVendorScoped
          ? (financials?['subtotal'] ?? order['subtotal'])
          : order['subtotal'],
    );
    final deliveryFee = _num(order['deliveryFee'] ?? financials?['deliveryFee']);
    final mvDiscountPercent = _num(
      order['multiVendorDeliveryDiscountPercent'] ??
          financials?['multiVendorDeliveryDiscountPercent'],
    );
    final mvDiscountAmount = _num(
      order['multiVendorDeliveryDiscountAmount'] ??
          financials?['multiVendorDeliveryDiscountAmount'],
    );
    final deliveryFeeBeforeDiscount = mvDiscountAmount > 0
        ? deliveryFee + mvDiscountAmount
        : deliveryFee;
    final serviceFee = _num(order['serviceFee']);
    final tax = _num(order['tax']);
    final driverBonusFee = _num(order['driverBonusFee']);
    final discount = _num(order['discount']);
    final coinsUsed = _num(order['coinsUsed']).round();
    final upfrontAmount = _num(order['upfrontAmount']);
    final grandTotal = _nullableNum(order['grandTotal'] ?? order['total']) ??
        (subtotal + deliveryFee + serviceFee + tax + driverBonusFee - discount);

    double platformCommission = 0;
    if (isVendorScoped) {
      platformCommission = _num(financials?['commissionAmount']);
    } else if (storePayments.isNotEmpty) {
      for (final sp in storePayments) {
        final st = sp['status']?.toString().toUpperCase() ?? '';
        if (st == 'REJECTED' || st == 'CANCELLED') continue;
        platformCommission += _num(sp['commissionAmount']);
      }
    } else {
      platformCommission = _num(financials?['commissionAmount']);
    }

    final netVendorPayout = _nullableNum(
          isVendorScoped
              ? (financials?['netPayout'] ?? financials?['cashToPayStore'])
              : (financials?['cashToPayStore'] ?? financials?['netPayout']),
        ) ??
        (subtotal - platformCommission).clamp(0.0, double.infinity);

    final driverEarnings = _num(
      financials?['driverEarnings'] ?? order['driverEarnings'],
    );
    final driverManagerCommission = _num(
      financials?['driverManagerCommission'] ??
          order['driverManagerCommission'],
    );
    final platformDeliveryProfit = _num(
      financials?['platformDeliveryProfit'] ?? order['platformDeliveryProfit'],
    );

    final rawVehicle = order['requestedVehicleType']?.toString();
    final vehicleLabel = (rawVehicle != null && rawVehicle.trim().isNotEmpty)
        ? VehicleTypeHelper.label(rawVehicle, isArabic: isArabic)
        : null;

    return DetailedOrderExportData(
      orderNumber: (order['orderNumber'] ?? order['id'] ?? '-').toString(),
      orderTypeLabel: orderType.isRide
          ? (isArabic ? 'رحلة' : 'Ride')
          : orderType.isCustomDelivery
              ? (isArabic ? 'توصيل خاص' : 'Custom Delivery')
              : (isArabic ? 'طلب متجر' : 'Standard'),
      statusCode: statusCode,
      statusLabel: _statusLabel(statusCode, isArabic: isArabic),
      createdAt: _parseDate(order['createdAt']),
      deliveredAt: _parseDate(order['actualDeliveryTime']),
      customerName: customerName.isNotEmpty
          ? customerName
          : (isArabic ? 'عميل' : 'Customer'),
      customerPhone: customerPhone,
      deliveryAddress: order['deliveryAddress']?.toString().trim(),
      pickupAddress: order['pickupAddress']?.toString().trim(),
      itemDetails: order['itemDetails']?.toString().trim(),
      vehicleTypeLabel: vehicleLabel,
      storeNames: storeNamesList.join(' + '),
      driverNames: driverNamesList.isNotEmpty ? driverNamesList.join(' + ') : null,
      driverPhone: driverPhone,
      paymentMethodLabel: _paymentMethodLabel(
        order['paymentMethod']?.toString(),
        isArabic: isArabic,
      ),
      paymentStatusLabel: _paymentStatusLabel(
        order['paymentStatus']?.toString(),
        isArabic: isArabic,
      ),
      distanceKm: _nullableNum(order['distanceKm']),
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      deliveryFeeBeforeDiscount: deliveryFeeBeforeDiscount,
      multiVendorDiscountPercent: mvDiscountPercent,
      multiVendorDiscountAmount: mvDiscountAmount,
      serviceFee: serviceFee,
      tax: tax,
      driverBonusFee: driverBonusFee,
      discount: discount,
      coinsUsed: coinsUsed,
      upfrontAmount: upfrontAmount,
      grandTotal: grandTotal,
      platformCommission: platformCommission,
      netVendorPayout: netVendorPayout,
      driverEarnings: driverEarnings,
      driverManagerCommission: driverManagerCommission,
      platformDeliveryProfit: platformDeliveryProfit,
      specialRequest: order['specialRequest']?.toString().trim(),
      cancelReason: order['cancelReason']?.toString().trim(),
      vendorPortions: portions,
      items: items,
    );
  }

  static double _num(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  static double? _nullableNum(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString());
  }

  static DateTime? _parseDate(dynamic v) {
    if (v == null) return null;
    return DateTime.tryParse(v.toString());
  }

  static String _pickLocalized(
    dynamic en,
    dynamic ar, {
    required bool isArabic,
  }) {
    final arStr = ar?.toString().trim() ?? '';
    final enStr = en?.toString().trim() ?? '';
    if (isArabic) {
      return arStr.isNotEmpty ? arStr : enStr;
    }
    return enStr.isNotEmpty ? enStr : arStr;
  }

  static String _statusLabel(String raw, {required bool isArabic}) {
    switch (raw.toUpperCase()) {
      case 'PENDING':
        return isArabic ? 'قيد الانتظار' : 'Pending';
      case 'ACCEPTED':
        return isArabic ? 'مقبول' : 'Accepted';
      case 'LOOKING_FOR_DRIVER':
        return isArabic ? 'جاري البحث عن سائق' : 'Looking for Driver';
      case 'DRIVER_ASSIGNED':
        return isArabic ? 'تم تعيين سائق' : 'Driver Assigned';
      case 'PENDING_PAYMENT':
        return isArabic ? 'بانتظار الدفع' : 'Pending Payment';
      case 'PREPARING':
        return isArabic ? 'قيد التحضير' : 'Preparing';
      case 'READY_FOR_PICKUP':
        return isArabic ? 'جاهز للاستلام' : 'Ready for Pickup';
      case 'PARTIALLY_PICKED_UP':
        return isArabic ? 'تم استلام جزء' : 'Partially Picked Up';
      case 'PICKED_UP':
        return isArabic ? 'في الطريق للتوصيل' : 'Picked Up';
      case 'DELIVERED':
        return isArabic ? 'تم التوصيل' : 'Delivered';
      case 'CANCELLED':
        return isArabic ? 'ملغي' : 'Cancelled';
      case 'REJECTED':
        return isArabic ? 'مرفوض' : 'Rejected';
      default:
        return raw;
    }
  }

  static String _paymentMethodLabel(String? raw, {required bool isArabic}) {
    switch ((raw ?? '').toUpperCase()) {
      case 'CASH_ON_DELIVERY':
        return isArabic ? 'نقداً عند الاستلام' : 'Cash on Delivery';
      case 'MOBILE_WALLET':
        return isArabic ? 'محفظة إلكترونية' : 'Mobile Wallet';
      case 'INSTAPAY':
        return isArabic ? 'إنستا باي' : 'InstaPay';
      case 'CARD':
        return isArabic ? 'بطاقة بنكية' : 'Card';
      case 'WALLET':
        return isArabic ? 'رصيد المحفظة' : 'Wallet';
      default:
        return (raw == null || raw.isEmpty) ? '-' : raw;
    }
  }

  static String _paymentStatusLabel(String? raw, {required bool isArabic}) {
    switch ((raw ?? '').toUpperCase()) {
      case 'COMPLETED':
        return isArabic ? 'مدفوع' : 'Paid';
      case 'PAID':
        return isArabic ? 'بانتظار التأكيد' : 'Awaiting Confirm';
      case 'PENDING':
        return isArabic ? 'قيد الانتظار' : 'Pending';
      case 'FAILED':
        return isArabic ? 'فشل' : 'Failed';
      case 'REFUNDED':
        return isArabic ? 'مسترد' : 'Refunded';
      default:
        return (raw == null || raw.isEmpty) ? '-' : raw;
    }
  }
}

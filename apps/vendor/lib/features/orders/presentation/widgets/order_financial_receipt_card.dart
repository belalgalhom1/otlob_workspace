import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';

/// Renders the role-aware order financial receipt card inside Vendor Admin App.
///
/// - **Admin / Super Admin / Driver Manager** (`userRole != 'VENDOR_MEMBER'` and
///   `financials.viewRole != 'VENDOR'`): displays the full customer receipt
///   (items subtotal, delivery fee, priority bonus, service fee, tax, discount &
///   coins redeemed, upfront deposit, grand total, prepaid/cash-to-collect) AND
///   the settlement breakdown (platform commission rate & amount, net store
///   payout, driver earnings, settlement method) for BOTH single-vendor and
///   multi-vendor standard orders.
/// - **Vendor Member**: preserves the vendor-scoped financial summary only
///   (store subtotal, platform commission, net store payout, settlement method).
/// - **Non-Standard Orders (Ride / Custom Delivery)**: displays the fare
///   breakdown, discount, driver earnings, and collection method.
class OrderFinancialReceiptCard extends StatelessWidget {
  final dynamic order;
  final bool isArabic;
  final String userRole;

  const OrderFinancialReceiptCard({
    super.key,
    required this.order,
    required this.isArabic,
    required this.userRole,
  });

  static double _parseNum(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static double? _parseNullableNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static String _formatPercent(double rate) {
    if (rate == rate.roundToDouble()) {
      return rate.round().toString();
    }
    return rate.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    final orderType = OrderTypeHelper.resolve(order);
    final financials =
        order['financials'] is Map ? order['financials'] as Map : null;

    if (orderType.isNonStandard) {
      return _buildNonStandardBreakdown(
        context,
        isRide: orderType.isRide,
        financials: financials,
      );
    }

    final viewRole = financials?['viewRole']?.toString().toUpperCase() ?? '';
    final isVendorOnlyView =
        userRole.toUpperCase() == 'VENDOR_MEMBER' || viewRole == 'VENDOR';

    if (!isVendorOnlyView) {
      return _buildAdminStandardBreakdown(context, financials);
    }

    return _buildVendorOnlyBreakdown(context, financials);
  }

  Widget _buildNonStandardBreakdown(
    BuildContext context, {
    required bool isRide,
    required Map? financials,
  }) {
    final deliveryFee = _parseNum(order['deliveryFee']);
    final serviceFee = _parseNum(order['serviceFee']);
    final tax = _parseNum(order['tax']);
    final driverBonusFee = _parseNum(order['driverBonusFee']);
    final discount = _parseNum(order['discount']);
    final coinsUsed = _parseNum(order['coinsUsed']).round();
    final upfrontAmount = _parseNum(order['upfrontAmount']);
    final distanceKm = _parseNum(order['distanceKm']);
    final grandTotal = _parseNullableNum(
          order['grandTotal'] ?? order['totalFee'] ?? order['total'],
        ) ??
        deliveryFee;
    final driverEarnings = _parseNum(
      financials?['driverEarnings'] ?? order['driverEarnings'],
    );
    final isSuperAdmin = userRole.toUpperCase() == 'SUPER_ADMIN';
    final driverManagerCommission = _parseNullableNum(
      financials?['driverManagerCommission'] ?? order['driverManagerCommission'],
    );
    final platformDeliveryProfit = _parseNullableNum(
      financials?['platformDeliveryProfit'] ?? order['platformDeliveryProfit'],
    );
    final paymentMethod =
        (order['paymentMethod']?.toString() ?? '').toUpperCase();
    final isPrepaid = financials?['isPrepaid'] == true ||
        paymentMethod.contains('WALLET') ||
        paymentMethod.contains('INSTAPAY') ||
        paymentMethod == 'CARD';
    final currency = isArabic ? 'ج.م' : 'EGP';
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.015),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                VehicleTypeHelper.icon(
                  order['requestedVehicleType']?.toString(),
                ),
                size: 14,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isRide
                      ? (isArabic ? 'تفاصيل أجرة الرحلة' : 'Ride Fare Breakdown')
                      : (isArabic
                          ? 'تفاصيل أجرة التوصيل الخاص'
                          : 'Custom Delivery Fare Breakdown'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              if (distanceKm > 0)
                Text(
                  '${distanceKm.toStringAsFixed(1)} ${isArabic ? 'كم' : 'km'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          _buildPriceRow(
            context,
            isRide
                ? (isArabic ? 'أجرة الرحلة' : 'Ride Fare')
                : (isArabic ? 'رسوم التوصيل' : 'Delivery Fee'),
            deliveryFee,
          ),
          if (driverBonusFee > 0) ...[
            const SizedBox(height: 4),
            _buildPriceRow(
              context,
              isArabic ? 'إكرامية / أولوية التوصيل' : 'Driver Priority Bonus',
              driverBonusFee,
            ),
          ],
          if (serviceFee > 0) ...[
            const SizedBox(height: 4),
            _buildPriceRow(
              context,
              isArabic ? 'رسوم الخدمة' : 'Service Fee',
              serviceFee,
            ),
          ],
          if (tax > 0) ...[
            const SizedBox(height: 4),
            _buildPriceRow(context, isArabic ? 'الضريبة' : 'Tax', tax),
          ],
          if (discount > 0) ...[
            const SizedBox(height: 4),
            _buildPriceRow(
              context,
              _discountLabel(coinsUsed),
              -discount,
              isDiscount: true,
            ),
          ],
          if (upfrontAmount > 0) ...[
            const SizedBox(height: 4),
            _buildPriceRow(
              context,
              isArabic ? 'المبلغ المدفوع مقدماً' : 'Upfront Deposit',
              upfrontAmount,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  isRide
                      ? (isArabic ? 'إجمالي أجرة الرحلة' : 'Total Ride Fare')
                      : (isArabic ? 'إجمالي التوصيل' : 'Total Delivery Fare'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${grandTotal.toStringAsFixed(2)} $currency',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: AppColors.primary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (driverEarnings > 0) ...[
            const SizedBox(height: 6),
            _buildHighlightRow(
              label: isArabic ? 'أرباح السائق' : 'Driver Earnings',
              value: '${driverEarnings.toStringAsFixed(2)} $currency',
              valueColor: AppColors.success,
              labelFontSize: 12,
              valueFontSize: 13,
            ),
          ],
          if (isSuperAdmin &&
              driverManagerCommission != null &&
              driverManagerCommission > 0) ...[
            const SizedBox(height: 5),
            _buildHighlightRow(
              label: isArabic
                  ? 'عمولة مسؤول السائقين'
                  : 'Driver Manager Commission',
              value: '${driverManagerCommission.toStringAsFixed(2)} $currency',
              valueColor: AppColors.warning,
              labelFontSize: 12,
              valueFontSize: 13,
            ),
          ],
          if (isSuperAdmin && platformDeliveryProfit != null) ...[
            const SizedBox(height: 5),
            _buildHighlightRow(
              label: isArabic
                  ? 'إجمالي ربح المنصة من التوصيل'
                  : 'Platform Delivery Profit',
              value: '${platformDeliveryProfit.toStringAsFixed(2)} $currency',
              valueColor: AppColors.primary,
              labelFontSize: 12,
              valueFontSize: 13,
              labelWeight: FontWeight.w700,
            ),
          ],
          const SizedBox(height: 8),
          _buildInfoPill(
            icon: isPrepaid ? LucideIcons.wallet : LucideIcons.banknote,
            color: isPrepaid ? AppColors.primary : AppColors.success,
            text: isPrepaid
                ? (isArabic
                    ? 'الدفع عبر المحفظة الإلكترونية'
                    : 'Paid via Mobile Wallet')
                : (isRide
                    ? (isArabic
                        ? 'تحصيل الأجرة نقداً من الراكب'
                        : 'Driver collects fare from passenger')
                    : (isArabic
                        ? 'تحصيل رسوم التوصيل نقداً من العميل'
                        : 'Driver collects fee from customer')),
          ),
        ],
      ),
    );
  }

  Widget _buildAdminStandardBreakdown(BuildContext context, Map? financials) {
    final theme = Theme.of(context);
    final currency = isArabic ? 'ج.م' : 'EGP';
    final fulfillments = (order['vendorFulfillments'] as List<dynamic>?) ?? [];
    final storePayments =
        (financials?['storePayments'] as List<dynamic>?) ?? [];
    final isMultiVendor = order['isMultiVendor'] == true ||
        fulfillments.length > 1 ||
        storePayments.length > 1;

    final subtotal = _parseNum(order['subtotal']);
    final deliveryFee = _parseNum(
      order['deliveryFee'] ?? financials?['deliveryFee'],
    );
    final mvDeliveryDiscountPercent = _parseNum(
      order['multiVendorDeliveryDiscountPercent'] ??
          financials?['multiVendorDeliveryDiscountPercent'],
    );
    final mvDeliveryDiscountAmount = _parseNum(
      order['multiVendorDeliveryDiscountAmount'] ??
          financials?['multiVendorDeliveryDiscountAmount'],
    );
    final displayedDeliveryFee =
        mvDeliveryDiscountPercent > 0 && mvDeliveryDiscountAmount > 0
            ? deliveryFee + mvDeliveryDiscountAmount
            : deliveryFee;
    final serviceFee = _parseNum(order['serviceFee']);
    final tax = _parseNum(order['tax']);
    final driverBonusFee = _parseNum(order['driverBonusFee']);
    final discount = _parseNum(order['discount']);
    final coinsUsed = _parseNum(order['coinsUsed']).round();
    final upfrontAmount = _parseNum(order['upfrontAmount']);
    final grandTotal = _parseNullableNum(
          order['grandTotal'] ?? order['total'],
        ) ??
        (subtotal + deliveryFee + serviceFee + tax + driverBonusFee - discount);
    final driverEarnings = _parseNum(
      financials?['driverEarnings'] ?? order['driverEarnings'],
    );
    final isSuperAdmin = userRole.toUpperCase() == 'SUPER_ADMIN';
    final driverManagerCommission = _parseNullableNum(
      financials?['driverManagerCommission'] ?? order['driverManagerCommission'],
    );
    final platformDeliveryProfit = _parseNullableNum(
      financials?['platformDeliveryProfit'] ?? order['platformDeliveryProfit'],
    );
    final isPrepaid = financials?['isPrepaid'] == true;
    final cashToCollect = _parseNullableNum(financials?['cashToCollect']);

    // Resolve active store payments & commission directly from backend financials
    final activeStorePayments = storePayments
        .whereType<Map>()
        .where((sp) {
          final st = sp['status']?.toString().toUpperCase() ?? '';
          return st != 'REJECTED' && st != 'CANCELLED';
        })
        .toList();

    final Map? singleStorePayment =
        !isMultiVendor && activeStorePayments.isNotEmpty
            ? activeStorePayments.first
            : (!isMultiVendor &&
                    storePayments.isNotEmpty &&
                    storePayments.first is Map
                ? storePayments.first as Map
                : null);

    double totalCommissionAmount = 0.0;
    bool hasAnyContracted = false;
    final Set<String> distinctRates = {};

    if (activeStorePayments.isNotEmpty) {
      for (final sp in activeStorePayments) {
        final spContracted = sp['isContracted'] == true;
        if (spContracted) {
          hasAnyContracted = true;
          final r = _parseNullableNum(sp['commissionRate']);
          if (r != null) {
            distinctRates.add(_formatPercent(r));
          }
        }
        totalCommissionAmount += _parseNum(sp['commissionAmount']);
      }
    } else if (singleStorePayment != null) {
      hasAnyContracted = singleStorePayment['isContracted'] == true;
      final r = _parseNullableNum(singleStorePayment['commissionRate']);
      if (hasAnyContracted && r != null) {
        distinctRates.add(_formatPercent(r));
      }
      totalCommissionAmount = _parseNum(singleStorePayment['commissionAmount']);
    } else {
      final topContracted = financials?['isContracted'] ??
          order['vendorBranch']?['isContracted'] ??
          order['vendor']?['isContracted'] ??
          false;
      hasAnyContracted = topContracted == true;
      final topRate = _parseNullableNum(financials?['commissionRate']);
      if (hasAnyContracted && topRate != null) {
        distinctRates.add(_formatPercent(topRate));
      }
      totalCommissionAmount = _parseNum(financials?['commissionAmount']);
    }

    final double totalNetStorePayout =
        _parseNullableNum(financials?['cashToPayStore']) ??
            _parseNullableNum(singleStorePayment?['cashToPay']) ??
            _parseNullableNum(financials?['netPayout']) ??
            (subtotal - totalCommissionAmount).clamp(0.0, double.infinity);

    final bool isSingleContracted = singleStorePayment != null
        ? singleStorePayment['isContracted'] == true
        : (financials?['isStorePrepaid'] == true ||
            financials?['isContracted'] == true ||
            order['vendorBranch']?['isContracted'] == true ||
            order['vendor']?['isContracted'] == true);

    final String commissionLabel = () {
      final rateSuffix = distinctRates.length == 1
          ? ' (${distinctRates.first}${isArabic ? '٪' : '%'})'
          : '';
      if (isMultiVendor) {
        return isArabic
            ? 'إجمالي عمولة المنصة$rateSuffix'
            : 'Total Platform Commission$rateSuffix';
      }
      return isArabic
          ? 'عمولة المنصة$rateSuffix'
          : 'Platform Commission$rateSuffix';
    }();

    return Container(
      key: const ValueKey('admin_order_financial_receipt'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.015),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              const Icon(
                LucideIcons.receipt,
                size: 14,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isMultiVendor
                      ? (isArabic
                          ? 'تفاصيل مستحقات المتاجر والماليات'
                          : 'Stores & Financials Breakdown')
                      : (isArabic
                          ? 'ملخص الفاتورة والماليات'
                          : 'Order Receipt & Financials'),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
              ),
            ],
          ),

          // Multi-vendor per-store breakdown rows
          if (isMultiVendor &&
              (storePayments.isNotEmpty || fulfillments.isNotEmpty)) ...[
            const SizedBox(height: 8),
            if (storePayments.isNotEmpty)
              for (final sp in storePayments)
                _buildMultiStorePaymentRow(context, sp, currency)
            else
              for (final f in fulfillments)
                _buildMultiFulfillmentRow(context, f, currency),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1),
            ),
          ] else
            const SizedBox(height: 8),

          // Customer Receipt Breakdown
          _buildPriceRow(
            context,
            isMultiVendor
                ? (isArabic ? 'إجمالي أصناف المتاجر' : 'Stores Food Subtotal')
                : (isArabic ? 'إجمالي منتجات المتجر' : 'Store Food Subtotal'),
            subtotal,
          ),
          const SizedBox(height: 5),
          _buildPriceRow(
            context,
            isArabic ? 'رسوم التوصيل' : 'Delivery Fee',
            displayedDeliveryFee,
          ),
          if (mvDeliveryDiscountPercent > 0) ...[
            const SizedBox(height: 5),
            if (mvDeliveryDiscountAmount > 0)
              _buildPriceRow(
                context,
                isArabic
                    ? 'خصم توصيل المتاجر المتعددة (${_formatPercent(mvDeliveryDiscountPercent)}٪)'
                    : 'Multi-Vendor Delivery Discount (${_formatPercent(mvDeliveryDiscountPercent)}%)',
                -mvDeliveryDiscountAmount,
                isDiscount: true,
              )
            else
              _buildTextBadgeRow(
                context,
                label: isArabic
                    ? 'خصم توصيل المتاجر المتعددة (${_formatPercent(mvDeliveryDiscountPercent)}٪)'
                    : 'Multi-Vendor Delivery Discount (${_formatPercent(mvDeliveryDiscountPercent)}%)',
                badgeText: isArabic ? 'مُطبّق' : 'Applied',
                color: AppColors.success,
              ),
          ],
          if (driverBonusFee > 0) ...[
            const SizedBox(height: 5),
            _buildPriceRow(
              context,
              isArabic ? 'إكرامية / أولوية التوصيل' : 'Delivery Priority Tip',
              driverBonusFee,
            ),
          ],
          if (serviceFee > 0) ...[
            const SizedBox(height: 5),
            _buildPriceRow(
              context,
              isArabic ? 'رسوم الخدمة' : 'Service Fee',
              serviceFee,
            ),
          ],
          if (tax > 0) ...[
            const SizedBox(height: 5),
            _buildPriceRow(context, isArabic ? 'الضريبة' : 'Tax', tax),
          ],
          if (discount > 0) ...[
            const SizedBox(height: 5),
            _buildPriceRow(
              context,
              _discountLabel(coinsUsed),
              -discount,
              isDiscount: true,
            ),
          ],
          if (upfrontAmount > 0) ...[
            const SizedBox(height: 5),
            _buildPriceRow(
              context,
              isArabic ? 'المبلغ المدفوع مقدماً' : 'Upfront Deposit',
              upfrontAmount,
            ),
          ],

          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),

          // Customer Grand Total
          _buildHighlightRow(
            label: isArabic ? 'إجمالي الطلب' : 'Grand Total',
            value: '${grandTotal.toStringAsFixed(2)} $currency',
            valueColor: AppColors.primary,
            labelFontSize: 13,
            valueFontSize: 15,
            labelWeight: FontWeight.bold,
          ),

          if (!isPrepaid &&
              upfrontAmount > 0 &&
              cashToCollect != null &&
              cashToCollect != grandTotal) ...[
            const SizedBox(height: 5),
            _buildPriceRow(
              context,
              isArabic ? 'المطلوب تحصيله من العميل' : 'Cash to Collect',
              cashToCollect,
            ),
          ],

          // Settlement & Payouts Section (Commission, Net Store Payout, Driver Earnings)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          Text(
            isArabic ? 'التسوية والمستحقات' : 'Settlement & Payouts',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 6),

          if (totalCommissionAmount > 0 || hasAnyContracted) ...[
            _buildPriceRow(
              context,
              commissionLabel,
              totalCommissionAmount > 0 ? -totalCommissionAmount : 0.0,
              isDiscount: totalCommissionAmount > 0,
            ),
            const SizedBox(height: 5),
          ],

          _buildHighlightRow(
            label: isMultiVendor
                ? (isArabic ? 'إجمالي مستحقات المتاجر' : 'Total Stores Payout')
                : (isArabic ? 'صافي مستحقات المتجر' : 'Net Store Payout'),
            value: '${totalNetStorePayout.toStringAsFixed(2)} $currency',
            valueColor: AppColors.success,
            labelFontSize: 12.5,
            valueFontSize: 14,
            labelWeight: FontWeight.w700,
          ),

          if (driverEarnings > 0) ...[
            const SizedBox(height: 5),
            _buildHighlightRow(
              label: isArabic ? 'أرباح السائق' : 'Driver Earnings',
              value: '${driverEarnings.toStringAsFixed(2)} $currency',
              valueColor: AppColors.success,
              labelFontSize: 12,
              valueFontSize: 13,
            ),
          ],
          if (isSuperAdmin &&
              driverManagerCommission != null &&
              driverManagerCommission > 0) ...[
            const SizedBox(height: 5),
            _buildHighlightRow(
              label: isArabic
                  ? 'عمولة مسؤول السائقين'
                  : 'Driver Manager Commission',
              value: '${driverManagerCommission.toStringAsFixed(2)} $currency',
              valueColor: AppColors.warning,
              labelFontSize: 12,
              valueFontSize: 13,
            ),
          ],
          if (isSuperAdmin && platformDeliveryProfit != null) ...[
            const SizedBox(height: 5),
            _buildHighlightRow(
              label: isArabic
                  ? 'إجمالي ربح المنصة من التوصيل'
                  : 'Platform Delivery Profit',
              value: '${platformDeliveryProfit.toStringAsFixed(2)} $currency',
              valueColor: AppColors.primary,
              labelFontSize: 12,
              valueFontSize: 13,
              labelWeight: FontWeight.w700,
            ),
          ],

          if (!isMultiVendor) ...[
            const SizedBox(height: 8),
            _buildInfoPill(
              icon: isSingleContracted
                  ? LucideIcons.wallet
                  : LucideIcons.banknote,
              color: isSingleContracted ? AppColors.primary : AppColors.warning,
              text: isSingleContracted
                  ? (isArabic
                      ? 'تتم التسوية في محفظة المتجر الرقمية'
                      : 'Settled to store digital wallet')
                  : (isArabic
                      ? 'تحصيل نقدي من الكابتن عند الاستلام'
                      : 'Collect cash from driver upon pickup'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMultiStorePaymentRow(
    BuildContext context,
    dynamic sp,
    String currency,
  ) {
    final sMap = sp is Map ? sp : const {};
    final sName = isArabic
        ? (sMap['vendorName'] ?? 'متجر')
        : (sMap['vendorNameEn'] ?? sMap['vendorName'] ?? 'Store');
    final bName = sMap['branchName']?.toString() ?? '';
    final sSub = _parseNum(sMap['subtotal']);
    final sPay = _parseNum(sMap['cashToPay']);
    final sCommRate = _parseNullableNum(sMap['commissionRate']);
    final sCommAmount = _parseNum(sMap['commissionAmount']);
    final isCont = sMap['isContracted'] == true;
    final label = bName.isNotEmpty ? '$sName ($bName)' : sName.toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${sSub.toStringAsFixed(2)} $currency',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (isCont && sCommAmount > 0)
                Text(
                  isArabic
                      ? 'عمولة${sCommRate != null ? ' ${_formatPercent(sCommRate)}٪' : ''}: -${sCommAmount.toStringAsFixed(2)} $currency'
                      : 'Comm.${sCommRate != null ? ' ${_formatPercent(sCommRate)}%' : ''}: -${sCommAmount.toStringAsFixed(2)} $currency',
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.error,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              if (isCont)
                Text(
                  isArabic
                      ? 'صافي: ${sPay.toStringAsFixed(2)} $currency'
                      : 'Net: ${sPay.toStringAsFixed(2)} $currency',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.success,
                    fontWeight: FontWeight.bold,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMultiFulfillmentRow(
    BuildContext context,
    dynamic f,
    String currency,
  ) {
    final fMap = f is Map ? f : const {};
    final vMap = fMap['vendor'] is Map ? fMap['vendor'] as Map : const {};
    final bMap =
        fMap['vendorBranch'] is Map ? fMap['vendorBranch'] as Map : const {};
    final sName = isArabic
        ? (vMap['storeNameAr'] ?? vMap['storeName'] ?? 'متجر')
        : (vMap['storeName'] ?? vMap['storeNameAr'] ?? 'Store');
    final bName = isArabic
        ? (bMap['nameAr'] ?? bMap['name'] ?? '')
        : (bMap['name'] ?? bMap['nameAr'] ?? '');
    final sSub = _parseNum(fMap['subtotal']);
    final label =
        bName.toString().isNotEmpty ? '$sName ($bName)' : sName.toString();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: 0.85),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${sSub.toStringAsFixed(2)} $currency',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVendorOnlyBreakdown(BuildContext context, Map? financials) {
    final theme = Theme.of(context);
    final currency = isArabic ? 'ج.م' : 'EGP';
    final subtotal = financials?['storeSubtotal'] != null
        ? _parseNum(financials!['storeSubtotal'])
        : _parseNum(order['subtotal']);
    final commissionRate = _parseNullableNum(financials?['commissionRate']);
    final commissionAmount = _parseNullableNum(financials?['commissionAmount']);
    final netPayout = financials?['netPayout'] != null
        ? _parseNum(financials!['netPayout'])
        : subtotal;
    final isContracted = financials?['isContracted'] ??
        (order['vendorBranch']?['isContracted'] ??
            order['vendor']?['isContracted'] ??
            false);

    final rawItems = (order['items'] as List<dynamic>?) ?? const [];
    final isUnlistedCustomOrder = rawItems.isNotEmpty &&
        rawItems.every((it) =>
            it is Map &&
            it['productId'] == null &&
            (it['productName']?.toString().trim() == 'إجمالي الطلب'));

    return Container(
      key: const ValueKey('vendor_order_financial_receipt'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.01),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
        ),
      ),
      child: Column(
        children: [
          _buildPriceRow(
            context,
            isUnlistedCustomOrder
                ? (isArabic ? 'إجمالي الطلب' : 'Order Total')
                : (isArabic ? 'إجمالي منتجات المتجر' : 'Store Food Subtotal'),
            subtotal,
          ),
          if (commissionAmount != null && commissionAmount > 0) ...[
            const SizedBox(height: 6),
            _buildPriceRow(
              context,
              isArabic
                  ? 'عمولة المنصة (${_formatPercent(commissionRate ?? 10)}٪)'
                  : 'Platform Commission (${_formatPercent(commissionRate ?? 10)}%)',
              -commissionAmount,
              isDiscount: true,
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1),
          ),
          _buildHighlightRow(
            label: isArabic ? 'صافي مستحقات المتجر' : 'Net Store Payout',
            value: '${netPayout.toStringAsFixed(2)} $currency',
            valueColor: AppColors.success,
            labelFontSize: 13,
            valueFontSize: 15,
            labelWeight: FontWeight.bold,
          ),
          const SizedBox(height: 8),
          _buildInfoPill(
            icon: isContracted == true
                ? LucideIcons.wallet
                : LucideIcons.banknote,
            color:
                isContracted == true ? AppColors.primary : AppColors.warning,
            text: isContracted == true
                ? (isArabic
                    ? 'تتم التسوية في محفظة المتجر الرقمية'
                    : 'Settled to store digital wallet')
                : (isArabic
                    ? 'تحصيل نقدي من الكابتن عند الاستلام'
                    : 'Collect cash from driver upon pickup'),
          ),
        ],
      ),
    );
  }

  String _discountLabel(int coinsUsed) {
    if (coinsUsed > 0) {
      return isArabic
          ? 'الخصم ($coinsUsed نقطة)'
          : 'Discount ($coinsUsed coins)';
    }
    return isArabic ? 'الخصم' : 'Discount';
  }

  Widget _buildPriceRow(
    BuildContext context,
    String label,
    double? value, {
    bool isDiscount = false,
  }) {
    final currency = isArabic ? 'ج.م' : 'EGP';
    final bool showMinus =
        value != null && value != 0 && (value < 0 || isDiscount);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value == null
              ? '---'
              : '${showMinus ? '-' : ''}${value.abs().toStringAsFixed(2)} $currency',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: isDiscount
                ? AppColors.error
                : Theme.of(context).colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildTextBadgeRow(
    BuildContext context, {
    required String label,
    required String badgeText,
    required Color color,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            badgeText,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHighlightRow({
    required String label,
    required String value,
    required Color valueColor,
    required double labelFontSize,
    required double valueFontSize,
    FontWeight labelWeight = FontWeight.w600,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: labelWeight,
              fontSize: labelFontSize,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: valueFontSize,
            color: valueColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoPill({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:driver/features/order_execution/presentation/order_execution_provider.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:core/core.dart';
import 'package:driver/core/utils/error_utils.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:driver/core/providers/configuration_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final _driverAssistRequestsProvider = FutureProvider.autoDispose<List<dynamic>>(
  (ref) async {
    try {
      final res =
          await ref.read(driverOrdersRepositoryProvider).getMyAssistRequests();
      if (res is List) return res;
      if (res is Map && res['data'] is List) {
        return res['data'] as List<dynamic>;
      }
      if (res is Map && res['items'] is List) {
        return res['items'] as List<dynamic>;
      }
    } catch (_) {}
    return const <dynamic>[];
  },
);

class OrderDetailsBottomSheet extends ConsumerWidget {
  final Map<String, dynamic> order;

  const OrderDetailsBottomSheet({super.key, required this.order});

  String? _resolveActiveGroupId(Map<String, dynamic> order) {
    final direct = order['activeDeliveryGroupId']?.toString();
    if (direct != null && direct.isNotEmpty) return direct;
    final groups = order['deliveryGroups'];
    final driverId = order['driverId']?.toString();
    if (groups is List && groups.isNotEmpty) {
      for (final g in groups) {
        if (g is Map &&
            g['status'] != 'DELIVERED' &&
            g['status'] != 'CANCELLED' &&
            (driverId == null ||
                g['primaryDriverId']?.toString() == driverId ||
                g['assistDriverId']?.toString() == driverId)) {
          return g['id']?.toString();
        }
      }
    }
    return null;
  }

  static Future<void> show(BuildContext context, Map<String, dynamic> order) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => OrderDetailsBottomSheet(order: order),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final currency =
        ref.watch(configurationProvider).value?['currency']?.toString() ?? 'EGP';

    final orderType = OrderTypeHelper.resolve(order);
    final isAr = l10n.localeName == 'ar';
    final customer = order['customer'] is Map ? order['customer'] : {};
    final vendor = order['vendor'] is Map ? order['vendor'] : {};
    
    final addressRaw = order['deliveryAddress'];
    final String addressString = addressRaw is String ? addressRaw : (addressRaw is Map ? (addressRaw['address'] ?? '') : '');
    final Map addressMap = addressRaw is Map ? addressRaw : {};

    final items = (order['items'] as List?) ?? [];

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 10,
            offset: const Offset(0, -5),
          ),
        ],
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 48,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      orderType.isRide
                          ? (isAr ? 'تفاصيل الرحلة' : 'Ride Details')
                          : (orderType.isCustomDelivery
                              ? (isAr ? 'تفاصيل التوصيل' : 'Delivery Details')
                              : (isAr ? 'تفاصيل الطلب' : 'Order Details')),
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          () {
                            final numStr = order['orderNumber']?.toString();
                            if (numStr != null && numStr.isNotEmpty) return numStr;
                            final idStr = (order['id'] ?? '').toString();
                            return '#${idStr.length > 8 ? idStr.substring(0, 8) : idStr}';
                          }(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context).brightness == Brightness.dark
                                ? AppColors.primary
                                : const Color(0xFF92400E),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              
              // Customer Details
              Text(
                orderType.isRide
                    ? (isAr ? 'العميل والوجهة' : 'Customer (Passenger)')
                    : (isAr ? 'العميل والتوصيل' : 'Customer (Dropoff)'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              _buildInfoRow(
                context,
                LucideIcons.user,
                customer['name'] ?? customer['user']?['name'] ?? l10n.customerFallback,
                leading: AppNetworkAvatar(
                  imageUrl: ImageUtils.formatImageUrl(
                    (customer['avatar'] ?? customer['user']?['avatar'])?.toString(),
                  ),
                  size: 30,
                  fallbackIcon: LucideIcons.user,
                  fallbackIconSize: 15,
                ),
              ),
              if (customer['phone'] != null || customer['user']?['phone'] != null) ...[
                const SizedBox(height: 12),
                _buildInfoRow(
                  context,
                  LucideIcons.phone,
                  customer['phone'] ?? customer['user']?['phone'] ?? '',
                  onTap: () => _callPhone(context, (customer['phone'] ?? customer['user']?['phone'])?.toString()),
                ),
              ],
              
              const SizedBox(height: 12),
              _buildInfoRow(context, LucideIcons.mapPin, addressString.isNotEmpty ? addressString : 'No address provided'),
              
              if (addressMap.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(LucideIcons.home, size: 20, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        [
                          if (addressMap['building'] != null) '${l10n.localeName == 'ar' ? 'مبنى' : 'Building'} ${addressMap['building']}',
                          if (addressMap['floor'] != null) '${l10n.localeName == 'ar' ? 'طابق' : 'Floor'} ${addressMap['floor']}',
                          if (addressMap['apartment'] != null) '${l10n.localeName == 'ar' ? 'شقة' : 'Apt'} ${addressMap['apartment']}',
                        ].where((e) => e.isNotEmpty).join(' • '),
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ],
              
              if (addressMap['instructions'] != null && addressMap['instructions'].toString().isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(LucideIcons.info, size: 16, color: Colors.amber),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          addressMap['instructions'],
                          style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 32),
              
              // Vendor Details / Pickup Details
              () {
                final isCustomOrRide = order['type'] == 'CUSTOM_DELIVERY' || order['type'] == 'RIDE';
                final orderedStops = !isCustomOrRide
                    ? OrderTypeHelper.orderedVendorStops(
                        order,
                        isArabic: isAr,
                      )
                    : const <OrderVendorStop>[];
                final List<dynamic> fulfillments = orderedStops.isNotEmpty
                    ? orderedStops.map((s) => s.rawFulfillment).toList()
                    : ((order['vendorFulfillments'] as List?) ?? []);
                final bool isMultiVendor = !isCustomOrRide && fulfillments.length > 1;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      orderType.isRide
                          ? (isAr ? 'موقع ركوب العميل' : 'Pickup Location (Customer)')
                          : (isCustomOrRide
                              ? (isAr ? 'موقع الاستلام' : 'Pickup Location')
                              : (isMultiVendor
                                  ? (isAr ? 'محطات استلام المتاجر (${fulfillments.length} متاجر)' : 'Store Pickup Stops (${fulfillments.length} Stores)')
                                  : (isAr ? 'المتجر (الاستلام)' : 'Store (Pickup)'))),
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    if (isMultiVendor) ...[
                      const SizedBox(height: 6),
                      Text(
                        isAr
                            ? 'ترتيب الاستلام: من المتجر الأبعد إلى الأقرب للعميل قبل التوجه للتسليم'
                            : 'Pickup sequence: farthest store to nearest before heading to the customer',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    if (isCustomOrRide) ...[
                      _buildInfoRow(
                        context,
                        LucideIcons.mapPin,
                        (order['pickupAddress'] != null && order['pickupAddress'].toString().isNotEmpty)
                            ? order['pickupAddress'].toString()
                            : (l10n.localeName == 'ar' ? 'موقع الاستلام' : 'Pickup Location'),
                      ),
                    ] else if (isMultiVendor) ...[
                      for (var i = 0; i < fulfillments.length; i++) ...[
                        () {
                          final f = fulfillments[i] is Map ? fulfillments[i] as Map : {};
                          final stopMeta = i < orderedStops.length ? orderedStops[i] : null;
                          final roleBadge = stopMeta?.stopRoleBadge(
                                totalStops: orderedStops.length,
                                isArabic: isAr,
                              ) ??
                              '';
                          final fVendor = f['vendor'] is Map ? f['vendor'] as Map : {};
                          final fBranch = f['vendorBranch'] is Map ? f['vendorBranch'] as Map : {};
                          final vName = (fVendor['storeName'] ?? fVendor['name'] ?? 'Store ${i + 1}').toString();
                          final bName = l10n.localeName == 'ar'
                              ? (fBranch['nameAr'] ?? fBranch['name'] ?? '').toString()
                              : (fBranch['name'] ?? fBranch['nameAr'] ?? '').toString();
                          final address = (fBranch['address'] ?? f['pickupAddress'] ?? '').toString();
                          final phone = (fBranch['phone'] ?? fVendor['phone'] ?? '').toString();
                          final isContracted = (f['isContracted'] as bool?) ??
                              (fBranch['isContracted'] as bool?) ??
                              (fVendor['isContracted'] as bool?) ??
                              false;
                          final double sub = double.tryParse(f['subtotal']?.toString() ?? '0') ?? 0.0;
                          final double commRate = double.tryParse(f['commissionRate']?.toString() ?? '10') ?? 10.0;
                          final double netContracted = sub - (sub * (commRate / 100)).roundToDouble();
                          final double cashToPay = f['cashToPay'] != null
                              ? (double.tryParse(f['cashToPay'].toString()) ?? 0.0)
                              : (isContracted
                                  ? (netContracted < 0 ? 0.0 : netContracted)
                                  : sub);
                          final isPickedUp = f['status'] == 'PICKED_UP' || f['pickedUpAt'] != null;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Theme.of(context).colorScheme.surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: isPickedUp
                                    ? AppColors.success.withValues(alpha: 0.5)
                                    : Theme.of(context).dividerColor.withValues(alpha: 0.2),
                                width: isPickedUp ? 1.5 : 1.0,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: isPickedUp
                                            ? AppColors.success.withValues(alpha: 0.15)
                                            : AppColors.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        l10n.localeName == 'ar'
                                            ? 'المحطة ${i + 1} من ${fulfillments.length}${roleBadge.isNotEmpty ? ' • $roleBadge' : ''}${isPickedUp ? ' (تم الاستلام ✓)' : ''}'
                                            : 'Stop ${i + 1} of ${fulfillments.length}${roleBadge.isNotEmpty ? ' • $roleBadge' : ''}${isPickedUp ? ' (Picked Up ✓)' : ''}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: isPickedUp ? AppColors.success : AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: cashToPay <= 0
                                            ? AppColors.success.withValues(alpha: 0.1)
                                            : AppColors.warning.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        cashToPay <= 0
                                            ? (l10n.localeName == 'ar' ? 'لا تدفع كاش: 0' : 'Pay: 0')
                                            : (isContracted
                                                ? (l10n.localeName == 'ar'
                                                    ? 'صافي الشريك: ${cashToPay.toStringAsFixed(0)} $currency'
                                                    : 'Partner Net: ${cashToPay.toStringAsFixed(0)} $currency')
                                                : (l10n.localeName == 'ar'
                                                    ? 'ادفع: ${cashToPay.toStringAsFixed(0)} $currency'
                                                    : 'Pay: ${cashToPay.toStringAsFixed(0)} $currency')),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: cashToPay <= 0 ? AppColors.success : AppColors.warning,
                                          fontFeatures: const [FontFeature.tabularFigures()],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _buildVendorLogoRow(
                                  context,
                                  ref,
                                  logoUrl:
                                      (fVendor['logo'] ?? fVendor['logoUrl'])
                                          ?.toString(),
                                  storeLabel: bName.isNotEmpty
                                      ? '$vName ($bName)'
                                      : vName,
                                ),
                                if (address.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  _buildInfoRow(context, LucideIcons.mapPin, address),
                                ],
                                if (phone.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  _buildInfoRow(
                                    context,
                                    LucideIcons.phone,
                                    phone,
                                    onTap: () => _callPhone(context, phone),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }(),
                      ],
                    ] else ...[
                      _buildVendorLogoRow(
                        context,
                        ref,
                        logoUrl:
                            (vendor['logo'] ?? vendor['logoUrl'])?.toString(),
                        storeLabel: (vendor['storeName'] ??
                                vendor['name'] ??
                                l10n.vendorFallback)
                            .toString(),
                      ),
                      () {
                        final Map? branch = order['vendorBranch'] is Map ? (order['vendorBranch'] as Map) : null;
                        final String? branchName = branch == null
                            ? null
                            : (l10n.localeName == 'ar'
                                ? (branch['nameAr']?.toString() ?? branch['name']?.toString())
                                : (branch['name']?.toString() ?? branch['nameAr']?.toString()));
                        final dynamic branchAddress = branch != null ? branch['address'] : order['pickupAddress'];
                        return Column(
                          children: [
                            if (branchName != null && branchName.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildInfoRow(context, LucideIcons.mapPin, branchName),
                            ],
                            if (branchAddress != null && branchAddress.toString().isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _buildInfoRow(context, LucideIcons.map, branchAddress.toString()),
                            ],
                          ],
                        );
                      }(),
                    ],
                  ],
                );
              }(),

              const SizedBox(height: 24),

              // Pickup proof photos (per-fulfillment or order-level)
              ...() {
                final pickupUrls = <String>[];
                final rawFulfillments = (order['vendorFulfillments'] as List?) ?? [];
                for (final f in rawFulfillments) {
                  if (f is Map &&
                      f['pickupImageUrl'] != null &&
                      f['pickupImageUrl'].toString().isNotEmpty) {
                    final u = f['pickupImageUrl'].toString();
                    if (!pickupUrls.contains(u)) pickupUrls.add(u);
                  }
                }
                final topUrl = order['pickupImageUrl']?.toString() ?? '';
                if (topUrl.isNotEmpty && !pickupUrls.contains(topUrl)) {
                  pickupUrls.add(topUrl);
                }
                if (pickupUrls.isEmpty) return <Widget>[];
                return <Widget>[
                  Text(
                    l10n.pickupPhoto,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (var idx = 0; idx < pickupUrls.length; idx++) ...[
                    if (idx > 0) const SizedBox(height: 8),
                    InkWell(
                      onTap: () => _viewPhoto(context, ref, pickupUrls[idx]),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.network(
                                _resolveMediaUrl(ref, pickupUrls[idx]),
                                width: 56,
                                height: 56,
                                cacheWidth: 168,
                                cacheHeight: 168,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 56,
                                  height: 56,
                                  color: Theme.of(context).dividerColor,
                                  child: const Icon(
                                    LucideIcons.imageOff,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                pickupUrls.length > 1
                                    ? (l10n.localeName == 'ar'
                                        ? 'صورة الاستلام (${idx + 1}/${pickupUrls.length})'
                                        : 'Pickup photo (${idx + 1}/${pickupUrls.length})')
                                    : (l10n.localeName == 'ar'
                                        ? 'اضغط لعرض صورة الاستلام'
                                        : 'Tap to view pickup photo'),
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ),
                            const AppAdaptiveChevron(
                              size: 18,
                              color: AppColors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ];
              }(),

              const SizedBox(height: 32),
              
              // Order Items or Package Details
              Text(
                (order['type'] == 'CUSTOM_DELIVERY' || order['type'] == 'RIDE')
                    ? (order['type'] == 'RIDE' 
                        ? (l10n.localeName == 'ar' ? 'تفاصيل الرحلة' : 'Ride Details')
                        : (l10n.localeName == 'ar' ? 'تفاصيل الشحنة' : 'Package Details'))
                    : (l10n.localeName == 'ar' ? 'عناصر الطلب' : 'Order Items'),
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              () {
                final List<dynamic> fulfillments = (order['vendorFulfillments'] as List?) ?? [];
                final bool isMultiVendor = fulfillments.length > 1;

                Widget buildSingleItem(dynamic item) {
                  final isAr = l10n.localeName == 'ar';
                  final product =
                      item['product'] is Map ? item['product'] as Map : null;
                  final variant =
                      item['variant'] is Map ? item['variant'] as Map : null;
                  final menuItem =
                      item['menuItem'] is Map ? item['menuItem'] as Map : null;
                  final rawImg = [
                    variant?['imageUrl'],
                    variant?['image'],
                    product?['imageUrl'],
                    product?['image'],
                    item['imageUrl'],
                    item['image'],
                    menuItem?['imageUrl'],
                  ]
                      .map((e) => e?.toString().trim() ?? '')
                      .firstWhere((e) => e.isNotEmpty, orElse: () => '');
                  final itemName = (isAr
                          ? (product?['nameAr'] ??
                              item['productNameAr'] ??
                              menuItem?['nameAr'] ??
                              item['productName'] ??
                              product?['name'] ??
                              menuItem?['name'])
                          : (item['productName'] ??
                              product?['name'] ??
                              menuItem?['name']))
                      ?.toString() ??
                      'Item';
                  final variantName =
                      (isAr &&
                              variant?['nameAr']
                                      ?.toString()
                                      .trim()
                                      .isNotEmpty ==
                                  true
                          ? variant!['nameAr']
                          : (item['variantName'] ?? variant?['name']))
                      ?.toString()
                      .trim();
                  final rawUnit = item['selectedUnit']?.toString().trim();
                  final unitLabel = rawUnit == 'strip'
                      ? (isAr ? 'شريط' : 'Strip')
                      : null;

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12.0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppNetworkAvatar(
                          imageUrl: rawImg.isNotEmpty
                              ? _resolveMediaUrl(ref, rawImg)
                              : null,
                          size: 42,
                          borderRadius: 9,
                          fallbackIcon: LucideIcons.package,
                          fallbackIconSize: 18,
                          backgroundColor: Theme.of(context)
                              .dividerColor
                              .withValues(alpha: 0.1),
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .onSurface
                              .withValues(alpha: 0.55),
                          border: Border.all(
                            color: Theme.of(context)
                                .dividerColor
                                .withValues(alpha: 0.18),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .dividerColor
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            '${item['quantity'] ?? 1}x',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                itemName,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              if ((variantName != null &&
                                      variantName.isNotEmpty) ||
                                  (unitLabel != null &&
                                      unitLabel.isNotEmpty))
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    [
                                      if (variantName != null &&
                                          variantName.isNotEmpty)
                                        variantName,
                                      if (unitLabel != null &&
                                          unitLabel.isNotEmpty)
                                        unitLabel,
                                    ].join(' • '),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.65),
                                    ),
                                  ),
                                ),
                              if (item['customizations'] != null)
                                Text(
                                  item['customizations'].toString(),
                                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                                ),
                              for (final opt in ((item['selectedOptions'] as List?) ?? []))
                                if ((opt['optionName']?.toString().isNotEmpty ?? false))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      '+ ${opt['optionName']}${(double.tryParse(opt['priceAdded']?.toString() ?? '0') ?? 0) > 0 ? ' (+${opt['priceAdded']} $currency)' : ''}',
                                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6)),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }

                if (items.isEmpty) {
                  if (!orderType.isRide &&
                      order['itemDetails'] != null &&
                      order['itemDetails'].toString().isNotEmpty) {
                    return _buildInfoRow(context, LucideIcons.package, order['itemDetails'].toString());
                  } else if (order['specialRequest'] != null && order['specialRequest'].toString().isNotEmpty) {
                    return _buildInfoRow(context, LucideIcons.fileText, order['specialRequest'].toString());
                  } else {
                    return Text(l10n.localeName == 'ar' ? 'لا توجد تفاصيل إضافية' : 'No additional details');
                  }
                }

                if (isMultiVendor) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < fulfillments.length; i++) ...[
                        () {
                          final f = fulfillments[i] is Map ? fulfillments[i] as Map : {};
                          final fId = f['id']?.toString() ?? '';
                          final fVendor = f['vendor'] is Map ? f['vendor'] as Map : {};
                          final vName = (l10n.localeName == 'ar'
                                  ? (fVendor['storeNameAr'] ?? fVendor['storeName'] ?? fVendor['name'])
                                  : (fVendor['storeName'] ?? fVendor['storeNameAr'] ?? fVendor['name']) ??
                                      'Store ${i + 1}')
                              .toString();
                          final rawFItems = f['items'];
                          final List<dynamic> fItems =
                              (rawFItems is List && rawFItems.isNotEmpty)
                                  ? rawFItems
                                  : items
                                      .where((it) =>
                                          it is Map &&
                                          it['fulfillmentId']?.toString() == fId)
                                      .toList();
                          if (fItems.isEmpty) return const SizedBox.shrink();

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Theme.of(context).dividerColor.withValues(alpha: 0.04),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: Theme.of(context).dividerColor.withValues(alpha: 0.15),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    _buildVendorAvatar(
                                      context,
                                      ref,
                                      (fVendor['logo'] ?? fVendor['logoUrl'])
                                          ?.toString(),
                                      size: 26,
                                      iconSize: 14,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l10n.localeName == 'ar'
                                            ? 'منتجات المحطة ${i + 1} ($vName)'
                                            : 'Stop ${i + 1} Items ($vName)',
                                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ...fItems.map(buildSingleItem),
                              ],
                            ),
                          );
                        }(),
                      ],
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: items.map(buildSingleItem).toList(),
                );
              }(),
                
              const SizedBox(height: 24),
              const Divider(),
              const SizedBox(height: 16),
              
              // Operational Financial Cards for Driver
              Builder(builder: (context) {
                final financials = order['financials'] is Map ? order['financials'] as Map : null;

                final rawPayMethod =
                    (order['paymentMethod']?.toString() ?? '').toUpperCase();
                final isCashMethod =
                    rawPayMethod == 'CASH_ON_DELIVERY' ||
                    rawPayMethod == 'CASH';
                final isPrepaid = financials?['isPrepaid'] == true ||
                    (!isCashMethod && rawPayMethod.isNotEmpty);
                final double cashToCollect = financials?['cashToCollect'] != null
                    ? (double.tryParse(financials!['cashToCollect'].toString()) ?? 0.0)
                    : (isPrepaid
                        ? 0.0
                        : ((double.tryParse((order['grandTotal'] ?? order['totalFee'] ?? order['total']).toString()) ?? 0.0) -
                            (double.tryParse(order['upfrontAmount']?.toString() ?? '0') ?? 0.0)));

                final bool isStorePrepaid = orderType.hasStoreFulfillment &&
                    (financials?['isStorePrepaid'] ??
                        (order['vendorBranch']?['isContracted'] ?? order['vendor']?['isContracted'] ?? false));
                final double cashToPayStore = !orderType.hasStoreFulfillment
                    ? 0.0
                    : (financials?['cashToPayStore'] != null
                        ? (double.tryParse(financials!['cashToPayStore'].toString()) ?? 0.0)
                        : (isStorePrepaid ? 0.0 : (double.tryParse(order['subtotal']?.toString() ?? '0') ?? 0.0)));

                final double deliveryFee = financials?['deliveryFee'] != null
                    ? (double.tryParse(financials!['deliveryFee'].toString()) ?? 0.0)
                    : (double.tryParse(order['deliveryFee']?.toString() ?? '0') ?? 0.0);
                final double mvDiscountPercent = double.tryParse(
                      (order['multiVendorDeliveryDiscountPercent'] ??
                              financials?['multiVendorDeliveryDiscountPercent'] ??
                              '0')
                          .toString(),
                    ) ??
                    0.0;
                final double mvDiscountAmount = double.tryParse(
                      (order['multiVendorDeliveryDiscountAmount'] ??
                              financials?['multiVendorDeliveryDiscountAmount'] ??
                              '0')
                          .toString(),
                    ) ??
                    0.0;
                final double deliveryFeeBeforeDiscount =
                    mvDiscountPercent > 0 && mvDiscountAmount > 0
                        ? deliveryFee + mvDiscountAmount
                        : deliveryFee;
                final String mvPctText = mvDiscountPercent ==
                        mvDiscountPercent.roundToDouble()
                    ? mvDiscountPercent.round().toString()
                    : mvDiscountPercent.toStringAsFixed(1);

                final double driverEarnings = financials?['driverEarnings'] != null
                    ? (double.tryParse(financials!['driverEarnings'].toString()) ?? 0.0)
                    : (order['driverEarnings'] != null
                        ? (double.tryParse(order['driverEarnings'].toString()) ?? 0.0)
                        : 0.0);

                final isAr = l10n.localeName == 'ar';

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Customer Cash Collection Card
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: (isPrepaid || cashToCollect <= 0)
                            ? AppColors.primary.withValues(alpha: 0.08)
                            : AppColors.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: (isPrepaid || cashToCollect <= 0)
                              ? AppColors.primary.withValues(alpha: 0.3)
                              : AppColors.success.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            (isPrepaid || cashToCollect <= 0) ? LucideIcons.creditCard : LucideIcons.banknote,
                            color: (isPrepaid || cashToCollect <= 0) ? AppColors.primary : AppColors.success,
                            size: 24,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (isPrepaid || cashToCollect <= 0)
                                      ? (orderType.isRide
                                            ? (isAr ? 'الرحلة مدفوعة إلكترونياً' : 'Ride Paid Online')
                                            : (isAr ? 'الطلب مدفوع إلكترونياً' : 'Order Paid Online'))
                                      : (orderType.isRide
                                            ? (isAr ? 'الأجرة المطلوب تحصيلها من الراكب' : 'Fare to Collect from Passenger')
                                            : (isAr ? 'المطلوب تحصيله كاش من العميل' : 'Cash to Collect from Customer')),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (isPrepaid || cashToCollect <= 0)
                                      ? (isAr ? 'لا تحصل كاش (0 $currency)' : 'Do Not Collect Cash (0 $currency)')
                                      : '${cashToCollect.toStringAsFixed(2)} $currency',
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: (isPrepaid || cashToCollect <= 0) ? AppColors.primary : AppColors.success,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // 2. Store Pickup Payment Instruction Card (STANDARD store orders only)
                    if (orderType.hasStoreFulfillment) ...[
                    () {
                      final storePayments = (financials?['storePayments'] as List?) ?? [];
                      if (storePayments.length > 1) {
                        return Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cashToPayStore <= 0
                                ? Colors.grey.withValues(alpha: 0.08)
                                : AppColors.warning.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: cashToPayStore <= 0
                                  ? Colors.grey.withValues(alpha: 0.2)
                                  : AppColors.warning.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    cashToPayStore <= 0 ? LucideIcons.store : LucideIcons.badgeDollarSign,
                                    color: cashToPayStore <= 0 ? Colors.grey : AppColors.warning,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      isAr ? 'محطات دفع المتاجر (${storePayments.length} متاجر)' : 'Store Payments (${storePayments.length} Stores)',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: cashToPayStore <= 0
                                            ? Theme.of(context).colorScheme.onSurface
                                            : AppColors.warning,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              for (var i = 0; i < storePayments.length; i++) ...[
                                () {
                                  final sp = storePayments[i] is Map ? storePayments[i] as Map : {};
                                  final vName = (sp['vendorName'] ?? 'Store ${i + 1}').toString();
                                  final isContracted = sp['isContracted'] == true;
                                  final payAmt = double.tryParse(sp['cashToPay']?.toString() ?? '0') ?? 0.0;

                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '• $vName (${isContracted ? (isAr ? 'شريك معتمد' : 'Partner') : (isAr ? 'غير متعاقد' : 'Uncontracted')}):',
                                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            payAmt <= 0
                                                ? (isAr ? '0 $currency (لا تدفع كاش)' : '0 $currency (No Cash)')
                                                : '${payAmt.toStringAsFixed(2)} $currency',
                                            textAlign: TextAlign.end,
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: payAmt <= 0 ? AppColors.success : AppColors.warning,
                                              fontFeatures: const [FontFeature.tabularFigures()],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }(),
                              ],
                              const Divider(),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      isAr ? 'إجمالي المطلوب دفعه للمتاجر:' : 'Total Cash to Stores:',
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      cashToPayStore <= 0
                                          ? (isAr ? '0 $currency (لا تدفع كاش)' : '0 $currency')
                                          : '${cashToPayStore.toStringAsFixed(2)} $currency',
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: cashToPayStore <= 0 ? AppColors.success : AppColors.warning,
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      }

                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cashToPayStore <= 0
                              ? Colors.grey.withValues(alpha: 0.08)
                              : AppColors.warning.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: cashToPayStore <= 0
                                ? Colors.grey.withValues(alpha: 0.2)
                                : AppColors.warning.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              cashToPayStore <= 0 ? LucideIcons.store : LucideIcons.badgeDollarSign,
                              color: cashToPayStore <= 0
                                  ? Colors.grey
                                  : (Theme.of(context).brightness == Brightness.dark
                                      ? AppColors.warning
                                      : const Color(0xFF92400E)),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cashToPayStore <= 0
                                        ? (isAr ? 'لا تدفع كاش في المتجر (0 $currency)' : 'Do not pay cash at store (0 $currency)')
                                        : isStorePrepaid
                                            ? (isAr ? 'متجر شريك: ادفع صافي الفاتورة كاش: ${cashToPayStore.toStringAsFixed(2)} $currency' : 'Partner Store: Pay net cash: ${cashToPayStore.toStringAsFixed(2)} $currency')
                                            : (isAr ? 'متجر غير متعاقد: ادفع للمتجر كاش: ${cashToPayStore.toStringAsFixed(2)} $currency' : 'Uncontracted: Pay store in cash: ${cashToPayStore.toStringAsFixed(2)} $currency'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: cashToPayStore <= 0
                                          ? Theme.of(context).colorScheme.onSurface
                                          : (Theme.of(context).brightness == Brightness.dark
                                              ? AppColors.warning
                                              : const Color(0xFF92400E)),
                                    ),
                                  ),
                                  if (cashToPayStore > 0 && isPrepaid) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      isAr
                                          ? 'الطلب مدفوع إلكترونياً — سيتم استرداد المبلغ لمحفظتك فور التسليم'
                                          : 'Paid online — Cash will be reimbursed to your wallet upon delivery',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w500,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }(),
                    const SizedBox(height: 10),
                    ],

                    // 3. Driver Delivery / Ride Earnings Card
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Icon(
                                      orderType.isRide ? LucideIcons.car : LucideIcons.bike,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        orderType.isRide
                                            ? (isAr ? 'أرباحك الصافية من هذه الرحلة' : 'Your Net Ride Earnings')
                                            : (isAr ? 'أرباحك الصافية من هذا التوصيل' : 'Your Net Delivery Earnings'),
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '${driverEarnings.toStringAsFixed(2)} $currency',
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.success,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (deliveryFee > 0 && (deliveryFee - driverEarnings).abs() > 0.01) ...[
                            if (mvDiscountPercent > 0 && mvDiscountAmount > 0) ...[
                              const SizedBox(height: 6),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      isAr
                                          ? 'رسوم التوصيل (قبل الخصم)'
                                          : 'Delivery Fee (Before Discount)',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      '${deliveryFeeBeforeDiscount.toStringAsFixed(2)} $currency',
                                      textAlign: TextAlign.end,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                        fontFeatures: const [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (mvDiscountPercent > 0) ...[
                              const SizedBox(height: 5),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      isAr
                                          ? 'خصم توصيل المتاجر المتعددة ($mvPctText٪)'
                                          : 'Multi-Vendor Delivery Discount ($mvPctText%)',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.success,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      mvDiscountAmount > 0
                                          ? '-${mvDiscountAmount.toStringAsFixed(2)} $currency'
                                          : (isAr ? 'مُطبّق' : 'Applied'),
                                      textAlign: TextAlign.end,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.success,
                                        fontFeatures: [FontFeature.tabularFigures()],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    orderType.isRide
                                        ? (isAr ? 'إجمالي أجرة الرحلة (العميل)' : 'Total Ride Fare (Customer)')
                                        : (isAr ? 'إجمالي رسوم التوصيل (العميل)' : 'Total Delivery Fee (Customer)'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '${deliveryFee.toStringAsFixed(2)} $currency',
                                    textAlign: TextAlign.end,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                                      fontFeatures: const [FontFeature.tabularFigures()],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Payment Method Detail
                    _buildInfoRow(
                      context,
                      LucideIcons.wallet,
                      OrderTypeHelper.paymentMethodLabel(
                        orderType,
                        order['paymentMethod']?.toString() ?? '',
                        isArabic: isAr,
                      ),
                    ),
                  ],
                );
              }),
              
              // Multi-Store Pickups Section (for Multi-Vendor orders)
              if (orderType.hasStoreFulfillment &&
                  order['vendorFulfillments'] is List &&
                  (order['vendorFulfillments'] as List).isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.store, size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l10n.localeName == 'ar' ? 'محطات الاستلام من المتاجر' : 'Store Pickup Stops',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ...((order['vendorFulfillments'] as List).map((f) {
                        if (f is! Map) return const SizedBox.shrink();
                        final v = f['vendor'] is Map ? f['vendor'] as Map : {};
                        final b = f['vendorBranch'] is Map ? f['vendorBranch'] as Map : null;
                        final name = (l10n.localeName == 'ar' ? (v['storeNameAr'] ?? v['storeName']) : (v['storeName'] ?? v['name']))?.toString() ?? 'Store';
                        final branchName = b != null ? (l10n.localeName == 'ar' ? (b['nameAr'] ?? b['name']) : (b['name'] ?? b['nameAr']))?.toString() : null;
                        final displayName = (branchName != null && branchName.isNotEmpty) ? '$name ($branchName)' : name;
                        final fStatus = f['status']?.toString() ?? '';
                        final vLogo = (v['logo'] ?? v['logoUrl'])?.toString();
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _buildVendorAvatar(
                                context,
                                ref,
                                vLogo,
                                size: 28,
                                iconSize: 14,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(displayName, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500)),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(fStatus, style: TextStyle(fontSize: 11, color: fStatus == 'READY_FOR_PICKUP' ? AppColors.success : Colors.orange, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      })),
                    ],
                  ),
                ),
              ],

              // Assistant Driver Section
              Builder(builder: (context) {
                final activeGroupId = _resolveActiveGroupId(order);
                final deliveryGroups = (order['deliveryGroups'] as List?) ?? [];
                final matchingGroup = activeGroupId != null
                    ? deliveryGroups
                        .whereType<Map>()
                        .where((g) => g['id']?.toString() == activeGroupId)
                        .firstOrNull
                    : null;
                final directAssistDriver = matchingGroup != null
                    ? (matchingGroup['assistDriver'] as Map?)
                    : (order['assistDriver'] is Map
                        ? order['assistDriver'] as Map
                        : null);
                final embeddedRequests =
                    (order['assistRequests'] as List?) ?? const [];

                final isAr = l10n.localeName == 'ar';
                final isFinished =
                    order['status'] == 'DELIVERED' || order['status'] == 'CANCELLED';

                final fetchedRequests =
                    ref.watch(_driverAssistRequestsProvider).value ??
                        const <dynamic>[];
                return Builder(
                  builder: (context) {
                    final allRequests = [
                      ...fetchedRequests,
                      ...embeddedRequests,
                    ];
                    final orderIdStr = order['id']?.toString();
                    final activeAssist = allRequests.whereType<Map>().where((a) {
                      if (a['orderId'] != null &&
                          a['orderId']?.toString() != orderIdStr) {
                        return false;
                      }
                      if (activeGroupId != null &&
                          a['deliveryGroupId'] != null &&
                          a['deliveryGroupId']?.toString() != activeGroupId) {
                        return false;
                      }
                      final st = a['status']?.toString() ?? '';
                      return st != 'CANCELLED' &&
                          st != 'REJECTED' &&
                          st != 'TIMED_OUT';
                    }).firstOrNull;

                    if (directAssistDriver != null || activeAssist != null) {
                      final bool isAssigned = directAssistDriver != null ||
                          activeAssist?['status'] == 'ASSIGNED' ||
                          activeAssist?['status'] == 'FULFILLED';
                      final aDriver = directAssistDriver ??
                          (activeAssist?['assistDriver'] is Map
                              ? activeAssist!['assistDriver'] as Map
                              : (activeAssist?['assignedDriver'] is Map
                                  ? activeAssist!['assignedDriver'] as Map
                                  : null));
                      final aName = aDriver?['name']?.toString() ??
                          (isAr ? 'مندوب مساعد' : 'Assistant Driver');
                      final aAvatar = (aDriver?['avatar'] ??
                              (aDriver?['user'] is Map
                                  ? aDriver!['user']['avatar']
                                  : null))
                          ?.toString();
                      final aStatus = isAssigned
                          ? 'ASSIGNED'
                          : (activeAssist?['status']?.toString() ?? 'PENDING');
                      final waitingLabel = aStatus == 'APPROVED'
                          ? (isAr
                              ? 'طلب المساعدة: بانتظار تعيين سائق / العميل'
                              : 'Assist: Waiting for Driver / Customer')
                          : (isAr
                              ? 'طلب المساعدة: بانتظار مراجعة الإدارة'
                              : 'Assist: Waiting for Admin');
                      return Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: aStatus == 'ASSIGNED'
                              ? AppColors.success.withValues(alpha: 0.1)
                              : AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: aStatus == 'ASSIGNED'
                                ? AppColors.success.withValues(alpha: 0.4)
                                : AppColors.primary.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (aStatus == 'ASSIGNED')
                                  AppNetworkAvatar(
                                    imageUrl: ImageUtils.formatImageUrl(aAvatar),
                                    size: 28,
                                    fallbackIcon: LucideIcons.userCheck,
                                    fallbackIconSize: 15,
                                    backgroundColor:
                                        AppColors.success.withValues(alpha: 0.14),
                                    foregroundColor: AppColors.success,
                                  )
                                else
                                  Icon(
                                    LucideIcons.userPlus,
                                    size: 18,
                                    color: AppColors.primary,
                                  ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    aStatus == 'ASSIGNED'
                                        ? (isAr
                                            ? 'تم تعيين المندوب المساعد: $aName'
                                            : 'Assistant Assigned: $aName')
                                        : waitingLabel,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: aStatus == 'ASSIGNED'
                                          ? AppColors.success
                                          : AppColors.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (aStatus != 'ASSIGNED' &&
                                !isFinished &&
                                activeAssist?['id'] != null) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton.icon(
                                  onPressed: () async {
                                    final reqId = activeAssist!['id'].toString();
                                    final errKey = await ref
                                        .read(orderExecutionProvider.notifier)
                                        .cancelAssist(reqId);
                                    if (!context.mounted) return;
                                    if (errKey != null) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            ErrorUtils.translate(context, errKey),
                                          ),
                                          backgroundColor: AppColors.error,
                                        ),
                                      );
                                      return;
                                    }
                                    Navigator.pop(context);
                                  },
                                  icon: const Icon(
                                    LucideIcons.xCircle,
                                    size: 16,
                                    color: AppColors.error,
                                  ),
                                  label: Text(
                                    isAr ? 'إلغاء الطلب' : 'Cancel Request',
                                    style: const TextStyle(
                                      color: AppColors.error,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      );
                    }

                    if (!isFinished && !orderType.isRide) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: OutlinedButton.icon(
                          onPressed: () => _showRequestAssistDialog(
                            context,
                            ref,
                            order['id']?.toString() ?? '',
                            deliveryGroupId: activeGroupId,
                          ),
                          icon: const Icon(LucideIcons.userPlus, size: 18),
                          label: Text(
                            isAr
                                ? 'طلب كابتن إضافي للمساعدة (حمولات ثقيلة)'
                                : 'Request Assistant Driver (Heavy Cargo)',
                            style: const TextStyle(fontSize: 13),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(color: AppColors.primary),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      );
                    }

                    return const SizedBox.shrink();
                  },
                );
              }),

              const SizedBox(height: 24),
              PrimaryButton(
                text: l10n.localeName == 'ar' ? 'إغلاق' : 'Close',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVendorAvatar(
    BuildContext context,
    WidgetRef ref,
    String? rawLogo, {
    double size = 34,
    double iconSize = 17,
  }) {
    final resolved =
        rawLogo != null && rawLogo.trim().isNotEmpty
            ? _resolveMediaUrl(ref, rawLogo)
            : '';

    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: 0.14),
        shape: BoxShape.circle,
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Icon(
        LucideIcons.store,
        size: iconSize,
        color: AppColors.primary,
      ),
    );

    if (resolved.isEmpty) return fallback;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.primary.withValues(alpha: 0.1),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.4),
          width: 1.2,
        ),
      ),
      child: ClipOval(
        child: Image.network(
          resolved,
          width: size,
          height: size,
          cacheWidth: (size * 3).round(),
          cacheHeight: (size * 3).round(),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => Icon(
            LucideIcons.store,
            size: iconSize,
            color: AppColors.primary,
          ),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Center(
              child: Icon(
                LucideIcons.store,
                size: iconSize,
                color: AppColors.primary.withValues(alpha: 0.6),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildVendorLogoRow(
    BuildContext context,
    WidgetRef ref, {
    required String? logoUrl,
    required String storeLabel,
  }) {
    final theme = Theme.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildVendorAvatar(context, ref, logoUrl),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            storeLabel,
            softWrap: true,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }

  String _resolveMediaUrl(WidgetRef ref, String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    final baseUrl = ref.read(dioProvider).options.baseUrl;
    final cleanBaseUrl = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final cleanPath = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return '$cleanBaseUrl$cleanPath';
  }

  void _viewPhoto(BuildContext context, WidgetRef ref, String url) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    showDialog<void>(
      context: context,
      builder: (ctx) => AppDialog(
        maxWidth: 680,
        scrollableBody: false,
        bodyPadding: const EdgeInsets.all(16),
        header: AppDialogHeader(
          icon: LucideIcons.image,
          title: isAr ? 'عرض الصورة' : 'Photo Preview',
          onClose: () => Navigator.pop(ctx),
        ),
        body: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 500),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 5.0,
              child: Image.network(
                _resolveMediaUrl(ref, url),
                cacheWidth: 1440,
                fit: BoxFit.contain,
                loadingBuilder: (c, child, progress) {
                  if (progress == null) return child;
                  return const SizedBox(
                    height: 220,
                    child: Center(child: CircularProgressIndicator()),
                  );
                },
                errorBuilder: (_, _, _) => const SizedBox(
                  height: 180,
                  child: Center(
                    child: Icon(
                      LucideIcons.imageOff,
                      color: AppColors.textMuted,
                      size: 44,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        footer: AppDialogFooter(
          cancelLabel: isAr ? 'إغلاق' : 'Close',
          onCancel: () => Navigator.pop(ctx),
        ),
      ),
    );
  }

  Widget _buildInfoRow(BuildContext context, IconData icon, String text, {VoidCallback? onTap, Widget? leading}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accentColor = isDark ? AppColors.primary : const Color(0xFF92400E);
    final hasAr = RegExp(r'[\u0600-\u06FF]').hasMatch(text);
    final hasLatOrPhone =
        text.trim().startsWith('+') || RegExp(r'[A-Za-z]').hasMatch(text);
    final detectedDir = hasAr
        ? TextDirection.rtl
        : (hasLatOrPhone ? TextDirection.ltr : null);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: onTap != null ? const EdgeInsets.symmetric(vertical: 4) : EdgeInsets.zero,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            leading ?? Icon(icon, size: 20, color: accentColor),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                textDirection: detectedDir,
                style: TextStyle(
                  color: onTap != null ? accentColor : Theme.of(context).colorScheme.onSurface,
                  fontSize: 16,
                  fontWeight: onTap != null ? FontWeight.w600 : null,
                  decoration: onTap != null ? TextDecoration.underline : null,
                  decorationColor: accentColor,
                ),
              ),
            ),
            if (onTap != null) ...[
              const SizedBox(width: 8),
              Icon(LucideIcons.phoneCall, size: 20, color: accentColor),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _callPhone(BuildContext context, String? phone) async {
    final digits = (phone ?? '').replaceAll(RegExp(r'[^0-9+]'), '');
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    if (digits.isEmpty) {
      _showSnack(
        context,
        isArabic ? 'رقم الهاتف غير متاح' : 'Phone number not available',
      );
      return;
    }
    await ExternalActionLauncher.callPhone(digits, context: context);
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }


  void _showRequestAssistDialog(
    BuildContext context,
    WidgetRef ref,
    String orderId, {
    String? deliveryGroupId,
  }) {
    String selectedReason = 'TOO_HEAVY';
    final noteController = TextEditingController();
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    final reasons = [
      {'code': 'TOO_HEAVY', 'label': isAr ? 'حمولة ثقيلة جداً' : 'Too Heavy'},
      {'code': 'TOO_LARGE', 'label': isAr ? 'حجم كبير جداً' : 'Too Large / Bulky'},
      {'code': 'MULTI_STOP_COMPLEXITY', 'label': isAr ? 'تعدد نقاط الاستلام والشحن' : 'Multi-stop Complexity'},
      {'code': 'ACCESS_RESTRICTED', 'label': isAr ? 'صعوبة الوصول أو الأدوار العليا' : 'Access Restricted / High Floor'},
      {'code': 'LONG_DISTANCE', 'label': isAr ? 'مسافة طويلة جداً' : 'Long Distance'},
      {'code': 'OTHER', 'label': isAr ? 'سبب آخر' : 'Other'},
    ];

    bool isSubmitting = false;
    String? errorText;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          Future<void> submit() async {
            if (isSubmitting) return;
            setDialogState(() {
              isSubmitting = true;
              errorText = null;
            });
            final errKey = await ref.read(orderExecutionProvider.notifier).requestAssist(
                  reason: selectedReason,
                  note: noteController.text.trim().isNotEmpty
                      ? noteController.text.trim()
                      : null,
                  deliveryGroupId: deliveryGroupId,
                );
            final ok = errKey == null;
            if (!ctx.mounted) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      ok
                          ? (isAr
                              ? 'تم إرسال طلب المساعدة بنجاح'
                              : 'Assist request sent successfully')
                          : ErrorUtils.translate(context, errKey),
                    ),
                    backgroundColor: ok ? AppColors.success : AppColors.error,
                  ),
                );
                if (ok) Navigator.pop(context);
              }
              return;
            }
            if (ok) {
              Navigator.pop(ctx);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isAr
                          ? 'تم إرسال طلب المساعدة بنجاح'
                          : 'Assist request sent successfully',
                    ),
                    backgroundColor: AppColors.success,
                  ),
                );
                Navigator.pop(context); // Close bottom sheet to refresh
              }
            } else {
              setDialogState(() {
                isSubmitting = false;
                errorText = ErrorUtils.translate(ctx, errKey);
              });
            }
          }

          return AppDialog(
            maxWidth: 480,
            canPop: !isSubmitting,
            header: AppDialogHeader(
              icon: LucideIcons.userPlus,
              title: isAr
                  ? 'طلب كابتن إضافي للمساعدة'
                  : 'Request Assistant Driver',
              subtitle: isAr
                  ? 'حدد سبب طلب كابتن مساعد لمشاركتك في تنفيذ هذا التوصيل'
                  : 'Select why you need a second driver for this delivery',
              isCloseDisabled: isSubmitting,
              onClose: () => Navigator.pop(ctx),
            ),
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppFieldLabel(
                  label: isAr ? 'سبب المساعدة' : 'Reason',
                  isRequired: true,
                ),
                DropdownButtonFormField<String>(
                  initialValue: selectedReason,
                  isExpanded: true,
                  dropdownColor: AppDialogStyles.dropdownColor(ctx),
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    icon: LucideIcons.helpCircle,
                  ),
                  items: reasons
                      .map(
                        (r) => DropdownMenuItem(
                          value: r['code'],
                          child: Text(r['label']!),
                        ),
                      )
                      .toList(),
                  onChanged: isSubmitting
                      ? null
                      : (val) {
                          if (val != null) {
                            setDialogState(() => selectedReason = val);
                          }
                        },
                ),
                const SizedBox(height: 16),
                AppFieldLabel(
                  label: isAr
                      ? 'ملاحظات إضافية (اختياري)'
                      : 'Additional Notes (Optional)',
                ),
                TextField(
                  controller: noteController,
                  enabled: !isSubmitting,
                  maxLines: 3,
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    hintText: isAr
                        ? 'مثال: يوجد 4 كراتين كبيرة...'
                        : 'e.g., 4 large boxes...',
                    icon: LucideIcons.messageSquare,
                    isMultiline: true,
                  ),
                ),
                if (errorText != null)
                  AppDialogErrorBanner(
                    message: errorText!,
                    margin: const EdgeInsets.only(top: 14),
                  ),
              ],
            ),
            footer: AppDialogFooter(
              cancelLabel: isAr ? 'إلغاء' : 'Cancel',
              onCancel: () => Navigator.pop(ctx),
              confirmLabel: isAr ? 'إرسال الطلب' : 'Submit Request',
              confirmIcon: LucideIcons.send,
              isLoading: isSubmitting,
              onConfirm: submit,
            ),
          );
        },
      ),
    ).whenComplete(
      () => Future<void>.delayed(
        const Duration(milliseconds: 350),
        noteController.dispose,
      ),
    );
  }

}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart' show AppConfirmDialog;
import '../../../../core/utils/image_utils.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/providers/platform_settings_provider.dart';
import '../providers/cart_controller.dart';
import '../../../home/presentation/providers/vendor_detail_controller.dart';
import '../../../home/presentation/widgets/category_icon_image.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../../profile/presentation/providers/delivery_address_provider.dart';

class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  /// Server estimates per vendor basket (same source as checkout).
  final Map<String, Map<String, dynamic>?> _estimates = {};
  final Map<String, String> _estimateKeys = {};
  final Map<String, bool> _estimating = {};
  bool _isCheckingOut = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(cartProvider.notifier).loadCarts(force: true);
      }
    });
  }

  String _basketFingerprint(
    Map<String, dynamic>? address,
    List<CartItem> items,
  ) {
    final addrId = address?['id']?.toString() ?? '';
    final itemSig = items
        .map((i) {
          final pid = i.backendId ?? i.product.id;
          final vid = i.selectedVariant?.id ?? '';
          final opts = i.selectedOptions
              .map((o) => o.id)
              .where((id) => id.isNotEmpty)
              .toList()
            ..sort();
          return '$pid|$vid|${i.quantity}|${i.selectedUnit}|${opts.join(',')}';
        })
        .join(';');
    return '$addrId::$itemSig';
  }

  Future<void> _fetchBasketEstimate(
    String vendorId,
    List<CartItem> items,
  ) async {
    if (_estimating[vendorId] == true) return;
    final address = ref.read(activeDeliveryAddressProvider);
    if (address == null) {
      if (mounted) {
        setState(() {
          _estimates[vendorId] = null;
          _estimateKeys.remove(vendorId);
        });
      }
      return;
    }
    final loc = address['location'];
    List<double> coords = [];
    if (loc is List) {
      coords = loc.map((e) => (e as num).toDouble()).toList();
    } else if (loc is Map && loc['coordinates'] is List) {
      coords = (loc['coordinates'] as List)
          .map((e) => (e as num).toDouble())
          .toList();
    }
    if (coords.length != 2) {
      if (mounted) {
        setState(() {
          _estimates[vendorId] = null;
          _estimateKeys.remove(vendorId);
        });
      }
      return;
    }
    final requestKey = _basketFingerprint(address, items);
    if (mounted) {
      setState(() {
        _estimating[vendorId] = true;
      });
    } else {
      _estimating[vendorId] = true;
    }
    try {
      final result = await ref
          .read(ordersProvider.notifier)
          .estimateOrder(
            vendorId: vendorId,
            paymentMethod: 'CASH_ON_DELIVERY',
            address: address['address']?.toString() ?? '',
            location: coords,
          );
      if (mounted) {
        setState(() {
          _estimates[vendorId] = result;
          _estimateKeys[vendorId] = requestKey;
          _estimating[vendorId] = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _estimates[vendorId] = null;
          _estimateKeys[vendorId] = requestKey;
          _estimating[vendorId] = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final cartState = ref.watch(cartProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeBaskets = Map<String, List<CartItem>>.fromEntries(
      cartState.vendorBaskets.entries.where((e) => e.value.isNotEmpty),
    );
    final isMultiVendor = activeBaskets.length > 1;

    ref.listen<Map<String, dynamic>?>(activeDeliveryAddressProvider, (
      prev,
      next,
    ) {
      final prevId = prev?['id']?.toString();
      final nextId = next?['id']?.toString();
      if (prevId != nextId) {
        setState(() {
          _estimates.clear();
          _estimateKeys.clear();
          _estimating.clear();
        });
      }
    });

    return Scaffold(
      backgroundColor: isDark
          ? AppColors.backgroundDark
          : const Color(0xFFFBFBFB),
      appBar: AppBar(
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          s.cart,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 22,
            color: isDark ? Colors.white : Colors.black,
          ),
        ),
        actions: [
          if (activeBaskets.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: IconButton(
                onPressed: () => _showClearConfirmation(context, ref, s),
                icon: const Icon(
                  Icons.delete_sweep_rounded,
                  color: Colors.redAccent,
                ),
                tooltip: s.clearAll,
              ),
            ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: () async {
          _estimates.clear();
          _estimateKeys.clear();
          _estimating.clear();
          await ref.read(cartProvider.notifier).loadCarts(force: true);
        },
        child: cartState.isLoading && activeBaskets.isEmpty
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary),
              )
            : activeBaskets.isEmpty
            ? _buildEmptyCart(context, s, isDark)
            : ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                physics: const AlwaysScrollableScrollPhysics(),
                itemCount: activeBaskets.length,
                itemBuilder: (context, index) {
                  final vendorId = activeBaskets.keys.elementAt(index);
                  final vendorItems = activeBaskets[vendorId] ?? [];
                  return _buildVendorBasket(
                    context,
                    ref,
                    vendorId,
                    vendorItems,
                    s,
                    isDark,
                    isMultiVendor,
                  );
                },
              ),
      ),
      bottomNavigationBar: isMultiVendor
          ? _buildMultiVendorBottomBar(
              context,
              s,
              isDark,
              activeBaskets,
              cartState.totalItems,
            )
          : null,
    );
  }

  /// True when the screen is too narrow (or the user's font scale is too
  /// large) to keep a label and an action button side by side. Stacking them
  /// avoids squeezing the label into a one-character-per-line column.
  bool _useStackedActions(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final scaledBodyText = MediaQuery.textScalerOf(context).scale(14);
    return width < 360 || scaledBodyText > 20;
  }

  Widget _buildMultiVendorBottomBar(
    BuildContext context,
    AppStrings s,
    bool isDark,
    Map<String, List<CartItem>> activeBaskets,
    int totalItems,
  ) {
    final maxVendors =
        ref.watch(platformSettingsProvider).value?.maxMultiVendorVendors ?? 5;
    final vendorCount = activeBaskets.length;
    final isOverLimit = vendorCount > maxVendors;
    final extraVendors = vendorCount - maxVendors;
    final countSubtitle = maxVendors > 1
        ? (s.isArabic
              ? '$vendorCount/$maxVendors متاجر • $totalItems منتجات'
              : '$vendorCount/$maxVendors stores • $totalItems items')
        : (s.isArabic
              ? '$vendorCount متاجر • $totalItems منتجات'
              : '$vendorCount stores • $totalItems items');

    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          s.isArabic ? 'طلب متعدد المتاجر' : 'Combined Multi-Vendor Order',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          countSubtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            color: isOverLimit
                ? Colors.orangeAccent
                : (isDark ? Colors.white60 : Colors.black54),
            fontWeight: isOverLimit ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ],
    );

    final action = ElevatedButton(
      onPressed: (_isCheckingOut || isOverLimit)
          ? null
          : () => _proceedToCheckout(context, s),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        disabledBackgroundColor: isOverLimit
            ? (isDark ? Colors.white12 : Colors.grey.shade300)
            : AppColors.primary.withValues(alpha: 0.7),
        disabledForegroundColor: isOverLimit
            ? (isDark ? Colors.white38 : Colors.black45)
            : Colors.black,
        foregroundColor: Colors.black,
        // The global ElevatedButton theme uses an infinite minimum width,
        // which squeezes this button's Row siblings to zero width.
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: _isCheckingOut
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: Colors.black,
              ),
            )
          : Text(
              s.isArabic ? 'إتمام طلب الكل' : 'Checkout All',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
    );

    final limitBanner = isOverLimit
        ? Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.orange.withValues(alpha: isDark ? 0.16 : 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.orange.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Colors.orange,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    maxVendors <= 1
                        ? (s.isArabic
                              ? 'الطلب متعدد المتاجر غير متاح حالياً. يمكنك إتمام طلب كل متجر على حدة.'
                              : 'Multi-vendor checkout is currently unavailable. Please check out each store separately.')
                        : (s.isArabic
                              ? 'الحد الأقصى للطلب المجمع $maxVendors متاجر (لديك $vendorCount). احذف $extraVendors ${extraVendors == 1 ? 'متجر' : 'متاجر'} أو اطلب كل متجر على حدة.'
                              : 'Max $maxVendors stores per combined order (you have $vendorCount). Remove $extraVendors ${extraVendors == 1 ? 'store' : 'stores'} or order separately.'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? Colors.orange.shade200
                          : Colors.orange.shade900,
                    ),
                  ),
                ),
              ],
            ),
          )
        : null;

    final stacked = _useStackedActions(context);
    final actionRow = stacked
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [info, const SizedBox(height: 10), action],
          )
        : Row(
            children: [
              Expanded(child: info),
              const SizedBox(width: 12),
              action,
            ],
          );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: limitBanner == null
            ? actionRow
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [limitBanner, actionRow],
              ),
      ),
    );
  }

  Future<void> _proceedToCheckout(
    BuildContext context,
    AppStrings s, {
    String? singleVendorId,
  }) async {
    if (_isCheckingOut) return;
    setState(() => _isCheckingOut = true);
    try {
      await ref.read(cartProvider.notifier).loadCarts(force: true);
      if (!mounted || !context.mounted) return;

      final syncedBaskets = <String, List<CartItem>>{};
      for (final entry in ref.read(cartProvider).vendorBaskets.entries) {
        if (entry.value.isNotEmpty) {
          syncedBaskets[entry.key] = entry.value;
        }
      }

      final Map<String, List<CartItem>> targetBaskets;
      if (singleVendorId != null) {
        final vendorItems = syncedBaskets[singleVendorId];
        if (vendorItems == null || vendorItems.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.emptyCart)),
          );
          return;
        }
        targetBaskets = {singleVendorId: vendorItems};
      } else {
        if (syncedBaskets.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(s.emptyCart)),
          );
          return;
        }
        final maxVendors =
            ref.read(platformSettingsProvider).value?.maxMultiVendorVendors ??
            5;
        if (syncedBaskets.length > 1 && syncedBaskets.length > maxVendors) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                maxVendors <= 1
                    ? (s.isArabic
                          ? 'الطلب متعدد المتاجر غير متاح حالياً.'
                          : 'Multi-vendor checkout is currently unavailable.')
                    : (s.isArabic
                          ? 'الحد الأقصى لعدد المتاجر في الطلب المجمع هو $maxVendors متاجر.'
                          : 'Maximum $maxVendors stores allowed in a combined order.'),
              ),
              backgroundColor: Colors.orange.shade800,
            ),
          );
          return;
        }
        targetBaskets = syncedBaskets;
      }

      final anyClosed = targetBaskets.values.any(
        (items) =>
            items.isNotEmpty &&
            (items.first.product.vendorStatus ?? 'OPEN') != 'OPEN',
      );
      if (anyClosed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              singleVendorId != null
                  ? (s.isArabic
                      ? 'المتجر مغلق حالياً ولا يستقبل طلبات'
                      : 'Store is currently closed')
                  : (s.isArabic
                      ? 'أحد المتاجر في سلتك مغلق حالياً. يرجى إزالة منتجاته للمتابعة'
                      : 'One of the stores in your cart is currently closed. Please remove its items to proceed'),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      final anyInactive = targetBaskets.values.any(
        (items) => items.any(
          (it) =>
              !it.product.isActive ||
              (it.selectedVariant != null && !it.selectedVariant!.isActive),
        ),
      );
      if (anyInactive) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              singleVendorId != null
                  ? (s.isArabic
                      ? 'الرجاء إزالة المنتجات غير المتوفرة للمتابعة'
                      : 'Please remove unavailable items to proceed')
                  : (s.isArabic
                      ? 'يحتوي طلبك على منتجات غير متوفرة حالياً. الرجاء حذفها للمتابعة.'
                      : 'Your basket contains unavailable items. Please remove them to proceed.'),
            ),
            backgroundColor: Colors.redAccent,
          ),
        );
        return;
      }

      final targetIds = targetBaskets.keys.toList();
      context.push(
        '/checkout',
        extra: targetIds.length == 1 ? targetIds.first : targetIds,
      );
    } finally {
      if (mounted) {
        setState(() => _isCheckingOut = false);
      }
    }
  }

  Widget _buildEmptyCart(BuildContext context, AppStrings s, bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(40),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.shopping_basket_outlined,
                    size: 120,
                    color: isDark ? Colors.white12 : Colors.grey.shade200,
                  ),
                ),
                const SizedBox(height: 32),
                Text(
                  s.emptyCart,
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : Colors.black,
                  ),
                ),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 48),
                  child: Text(
                    s.emptyCartSub,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: isDark ? Colors.white60 : Colors.grey.shade600,
                      fontSize: 16,
                      height: 1.5,
                    ),
                  ),
                ),
                const SizedBox(height: 40),
                ElevatedButton(
                  onPressed: () => context.go('/home'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.black,
                    minimumSize: const Size(200, 56),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(28),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    s.browseNow,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildVendorBasket(
    BuildContext context,
    WidgetRef ref,
    String vendorId,
    List<CartItem> items,
    AppStrings s,
    bool isDark,
    bool isMultiVendor,
  ) {
    if (items.isEmpty) return const SizedBox.shrink();

    final firstProduct = items.first.product;
    final vendorName = s.isArabic
        ? (firstProduct.vendorNameAr ?? firstProduct.vendorName ?? s.vendor)
        : (firstProduct.vendorName ?? s.vendor);
    final vendorStatus = firstProduct.vendorStatus ?? 'OPEN';
    final isVendorOpen = vendorStatus == 'OPEN';
    final hasInactiveItems = items.any(
      (it) =>
          !it.product.isActive ||
          (it.selectedVariant != null && !it.selectedVariant!.isActive),
    );
    final subtotal = ref.read(cartProvider).getVendorSubtotal(vendorId);
    final canCheckout = isVendorOpen && !hasInactiveItems;

    final activeAddress = ref.watch(activeDeliveryAddressProvider);
    final hasAddress = activeAddress != null;

    // In multi-vendor carts, delivery fee is determined holistically at checkout.
    // In single-vendor carts, server estimate tracks the active address and basket items.
    final currentKey = _basketFingerprint(activeAddress, items);
    final needsEstimate =
        !isMultiVendor &&
        hasAddress &&
        _estimateKeys[vendorId] != currentKey &&
        _estimating[vendorId] != true;
    final est = isMultiVendor ? null : _estimates[vendorId];
    final estimating = isMultiVendor ? false : (_estimating[vendorId] == true);
    if (needsEstimate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _fetchBasketEstimate(vendorId, items);
      });
    }
    final isSplitEstimate =
        est != null &&
        (est['isSplit'] == true ||
            ((est['branchCount'] as num?)?.toInt() ?? 1) > 1 ||
            ((est['deliveryCount'] as num?)?.toInt() ?? 1) > 1);
    final selectedBranch = ref.watch(selectedBranchProvider)[vendorId];
    final branchName = selectedBranch?.localizedName(s.isArabic);
    double toNum(dynamic v) =>
        v is num ? v.toDouble() : double.tryParse(v?.toString() ?? '') ?? 0.0;
    final rawDeliveryFee = est != null ? toNum(est['deliveryFee']) : 0.0;
    final driverBonusFee = est != null ? toNum(est['driverBonusFee']) : 0.0;
    final bonusPaidByCustomer = est?['driverBonusPaidByCustomer'] != false;
    // Fold driverBonusFee into deliveryFee only when paid by customer (matching CheckoutScreen)
    final deliveryFee =
        rawDeliveryFee + (bonusPaidByCustomer ? driverBonusFee : 0.0);
    final serviceFee = est != null ? toNum(est['serviceFee']) : 0.0;
    final tax = est != null ? toNum(est['tax']) : 0.0;
    final total = est != null
        ? toNum(
            est['grandTotal'] ?? (subtotal + deliveryFee + serviceFee + tax),
          )
        : subtotal;

    final vendorLogoRaw = firstProduct.vendorLogo?.trim() ?? '';
    final vendorCoverRaw = firstProduct.vendorCoverImage?.trim() ?? '';
    final vendorAvatarRaw =
        vendorLogoRaw.isNotEmpty ? vendorLogoRaw : vendorCoverRaw;
    final vendorAvatarUrl = ImageUtils.formatImageUrl(vendorAvatarRaw);
    final vendorAvatarFallbackUrl =
        vendorLogoRaw.isNotEmpty && vendorCoverRaw.isNotEmpty
            ? ImageUtils.formatImageUrl(vendorCoverRaw)
            : '';

    Widget buildStorefrontFallback() => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: const Icon(
            Icons.storefront_rounded,
            color: AppColors.primary,
            size: 20,
          ),
        );

    return Container(
      margin: const EdgeInsets.only(bottom: 24),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Vendor Header
          InkWell(
            onTap: () => context.push(
              '/vendor',
              extra: {
                'id': vendorId,
                'storeName': firstProduct.vendorName,
                'storeNameAr': firstProduct.vendorNameAr,
                'logo': firstProduct.vendorLogo,
                'coverImage': firstProduct.vendorCoverImage,
                'image': firstProduct.vendorCoverImage,
              },
            ),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withValues(alpha: 0.12),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.28),
                        width: 1,
                      ),
                    ),
                    child: ClipOval(
                      child: vendorAvatarUrl.isEmpty
                          ? buildStorefrontFallback()
                          : CachedNetworkImage(
                              key: ValueKey('cart_vendor_avatar_$vendorId'),
                              imageUrl: vendorAvatarUrl,
                              height: 40,
                              width: 40,
                              memCacheWidth: 120,
                              memCacheHeight: 120,
                              fit: BoxFit.cover,
                              placeholder: (context, url) => Container(
                                height: 40,
                                width: 40,
                                color: isDark
                                    ? Colors.white12
                                    : Colors.grey.shade100,
                                child: const Center(
                                  child: SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                              ),
                              errorWidget: (context, url, error) =>
                                  vendorAvatarFallbackUrl.isNotEmpty
                                      ? CachedNetworkImage(
                                          imageUrl: vendorAvatarFallbackUrl,
                                          height: 40,
                                          width: 40,
                                          memCacheWidth: 120,
                                          memCacheHeight: 120,
                                          fit: BoxFit.cover,
                                          errorWidget: (_, _, _) =>
                                              buildStorefrontFallback(),
                                        )
                                      : buildStorefrontFallback(),
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          vendorName,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 18,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (isSplitEstimate)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.local_shipping_outlined,
                                  size: 13,
                                  color: Colors.blue,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    s.isArabic
                                        ? '${est['branchCount'] ?? 1} فروع • ${est['deliveryCount'] ?? 1} رحلات توصيل'
                                        : '${est['branchCount'] ?? 1} branches • ${est['deliveryCount'] ?? 1} deliveries',
                                    style: const TextStyle(
                                      color: Colors.blue,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (branchName != null && branchName.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.storefront_rounded,
                                  size: 13,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '${s.isArabic ? "فرع" : "Branch"}: $branchName',
                                    style: TextStyle(
                                      color: isDark
                                          ? Colors.white60
                                          : Colors.black54,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (!isVendorOpen)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.red.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                s.isArabic ? 'مغلق حالياً' : 'Closed Now',
                                style: const TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    s.isArabic
                        ? Icons.arrow_back_ios_rounded
                        : Icons.arrow_forward_ios_rounded,
                    size: 14,
                    color: isDark ? Colors.white24 : Colors.black26,
                  ),
                ],
              ),
            ),
          ),

          const Divider(indent: 20, endIndent: 20, height: 32),

          // Items List
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: items
                  .map((item) => _buildCartItem(context, ref, item, s, isDark))
                  .toList(),
            ),
          ),

          const SizedBox(height: 10),

          // Basket Footer / Summary
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.02)
                  : Colors.grey.withValues(alpha: 0.03),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(28),
              ),
            ),
            child: Column(
              children: [
                if (hasInactiveItems)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Colors.redAccent,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            s.isArabic
                                ? 'يحتوي طلبك على منتجات غير متوفرة حالياً. الرجاء حذفها للمتابعة.'
                                : 'Your basket contains unavailable items. Please remove them to proceed.',
                            style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _buildSummaryRow(
                  s.isArabic ? 'إجمالي المنتجات' : 'Items Subtotal',
                  '${subtotal.toStringAsFixed(0)} ${s.egp}',
                  isDark,
                ),
                const SizedBox(height: 8),
                _buildSummaryRow(
                  s.isArabic ? 'رسوم التوصيل' : 'Delivery Fee',
                  est != null
                      ? '${deliveryFee.toStringAsFixed(0)} ${s.egp}'
                      : (isMultiVendor
                            ? (s.isArabic
                                  ? 'تُحسب عند الدفع'
                                  : 'Calculated at checkout')
                            : (estimating
                                  ? '...'
                                  : (s.isArabic
                                        ? 'تُحسب عند الدفع'
                                        : 'Calculated at checkout'))),
                  isDark,
                  isDelivery: est != null,
                ),
                if (serviceFee > 0) ...[
                  const SizedBox(height: 8),
                  _buildSummaryRow(
                    s.isArabic ? 'رسوم الخدمة' : 'Service Fee',
                    '${serviceFee.toStringAsFixed(0)} ${s.egp}',
                    isDark,
                  ),
                ],
                if (est != null) ...[
                  const SizedBox(height: 8),
                  _buildSummaryRow(
                    s.isArabic ? 'الضرائب' : 'Tax',
                    '${tax.toStringAsFixed(0)} ${s.egp}',
                    isDark,
                  ),
                ],
                const Divider(height: 32),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final totalInfo = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.isArabic ? 'المجموع الإجمالي' : 'Total',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark ? Colors.white70 : Colors.black54,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          est != null
                              ? (s.isArabic
                                    ? '(شامل جميع الرسوم)'
                                    : '(Including all fees)')
                              : (s.isArabic
                                    ? '(غير شامل التوصيل)'
                                    : '(Excl. delivery)'),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade500,
                            fontSize: 11,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${total.toStringAsFixed(0)} ${s.egp}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 24,
                            color: AppColors.primary,
                          ),
                        ),
                      ],
                    );

                    final checkoutButton = ElevatedButton(
                      onPressed: _isCheckingOut
                          ? null
                          : canCheckout
                          ? () => _proceedToCheckout(
                                context,
                                s,
                                singleVendorId: vendorId,
                              )
                          : () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    !isVendorOpen
                                        ? (s.isArabic
                                              ? 'المتجر مغلق حالياً ولا يستقبل طلبات'
                                              : 'Store is currently closed')
                                        : (s.isArabic
                                              ? 'الرجاء إزالة المنتجات غير المتوفرة للمتابعة'
                                              : 'Please remove unavailable items to proceed'),
                                  ),
                                  backgroundColor: Colors.redAccent,
                                ),
                              );
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: canCheckout
                            ? AppColors.primary
                            : Colors.grey,
                        disabledBackgroundColor: canCheckout
                            ? AppColors.primary.withValues(alpha: 0.7)
                            : Colors.grey,
                        foregroundColor: canCheckout
                            ? Colors.black
                            : Colors.white70,
                        minimumSize: const Size(120, 54),
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: _isCheckingOut
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: canCheckout ? Colors.black : Colors.white70,
                              ),
                            )
                          : Text(
                              s.checkout,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 16,
                              ),
                            ),
                    );

                    final stacked =
                        constraints.maxWidth < 260 ||
                        _useStackedActions(context);
                    if (stacked) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          totalInfo,
                          const SizedBox(height: 12),
                          checkoutButton,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: totalInfo),
                        const SizedBox(width: 12),
                        checkoutButton,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value,
    bool isDark, {
    bool isDelivery = false,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: isDark ? Colors.white70 : Colors.black54,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: isDelivery && value.startsWith('0')
                  ? AppColors.success
                  : (isDark ? Colors.white : Colors.black),
              fontSize: 14,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCartItem(
    BuildContext context,
    WidgetRef ref,
    CartItem item,
    AppStrings s,
    bool isDark,
  ) {
    final isInactive =
        !item.product.isActive ||
        (item.selectedVariant != null && !item.selectedVariant!.isActive);
    final optionsTotal = item.selectedOptions.fold<double>(
      0,
      (sum, o) => sum + o.priceAdded,
    );
    // Server populates item.product.comparePrice as post-strip + post-options
    // compareUnitPrice; only fall back to raw selectedVariant.comparePrice if absent.
    final comparePrice =
        item.product.comparePrice ??
        (item.selectedVariant?.comparePrice != null
            ? item.selectedVariant!.comparePrice! + optionsTotal
            : null);
    final itemUnitPrice =
        item.totalPrice / (item.quantity > 0 ? item.quantity : 1);
    final hasDiscount = comparePrice != null && comparePrice > itemUnitPrice;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Product Image
          Stack(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: (item.displayImageUrl?.isEmpty ?? true)
                    ? Container(
                        height: 80,
                        width: 80,
                        color: isDark ? Colors.white12 : Colors.grey.shade100,
                        child: const Icon(Icons.fastfood, color: Colors.grey),
                      )
                    : TransparentBgNetworkImage(
                        imageUrl: ImageUtils.thumbnailUrl(
                          item.displayImageUrl,
                        ),
                        mode: BackgroundRemovalMode.autoUniform,
                        height: 80,
                        width: 80,
                        fit: BoxFit.contain,
                        maxCacheDimension: 220,
                        fallbackBuilder: (_) => const Center(
                          child: Icon(Icons.fastfood, color: Colors.grey),
                        ),
                      ),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: GestureDetector(
                  onTap: () {
                    final vid = item.product.vendorId;
                    if (vid != null) {
                      _estimates.remove(vid);
                      _estimateKeys.remove(vid);
                    }
                    ref.read(cartProvider.notifier).updateQuantity(item, 0);
                  },
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.red,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.close,
                      size: 12,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),

          // Details
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.product.localizedName(s.isArabic),
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: isInactive
                        ? Colors.grey
                        : (isDark ? Colors.white : Colors.black),
                    decoration: isInactive ? TextDecoration.lineThrough : null,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (isInactive)
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      s.isArabic ? 'غير متوفر حالياً' : 'Currently Unavailable',
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (item.selectedUnit == 'strip')
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      s.strip,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                if (item.selectedVariant != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      item.selectedVariant!.localizedName(s.isArabic),
                      style: TextStyle(
                        color: isDark ? Colors.white60 : Colors.grey.shade600,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                if (item.selectedOptions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      item.selectedOptions
                          .map((o) => o.localizedName(s.isArabic))
                          .join(', '),
                      style: TextStyle(
                        color: isDark ? Colors.white38 : Colors.grey.shade500,
                        fontSize: 11,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                const SizedBox(height: 8),
                // Wrap (not Row): the full price always shows — it flows
                // to the next line on narrow screens instead of overflowing
                // into the image or getting cut with "...".
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${item.totalPrice.toStringAsFixed(0)} ${s.egp}',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                    if (hasDiscount)
                      Text(
                        '${(comparePrice * item.quantity).toStringAsFixed(0)} ${s.egp}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.grey,
                          decoration: TextDecoration.lineThrough,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(width: 12),

          // Quantity Pill
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.05)
                  : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _qtyBtn(Icons.remove, isDark, () {
                  final vid = item.product.vendorId;
                  if (vid != null) {
                    _estimates.remove(vid);
                    _estimateKeys.remove(vid);
                  }
                  ref
                      .read(cartProvider.notifier)
                      .updateQuantity(item, item.quantity - 1);
                }),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    '${item.quantity}',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                ),
                _qtyBtn(Icons.add, isDark, () {
                  final allCartItems = ref.read(cartProvider).allItems;
                  final int? poolStock = item.selectedVariant != null
                      ? (item.selectedVariant!.tracksStock
                          ? item.selectedVariant!.stock
                          : null)
                      : (item.product.tracksStock ? item.product.stock : null);
                  if (poolStock != null) {
                    final isStripProduct =
                        item.product.sellByStrip &&
                        (item.product.stripsPerPackage ?? 0) >= 2;
                    final stripsPerPkg = item.product.stripsPerPackage ?? 1;
                    final effectiveStock =
                        isStripProduct ? poolStock * stripsPerPkg : poolStock;
                    final usedUnits = allCartItems
                        .where((ci) => item.selectedVariant != null
                            ? ci.selectedVariant?.id == item.selectedVariant!.id
                            : (ci.product.id == item.product.id &&
                                ci.selectedVariant == null))
                        .fold<int>(
                          0,
                          (sum, ci) =>
                              sum +
                              (isStripProduct
                                  ? (ci.selectedUnit == 'strip'
                                      ? ci.quantity
                                      : ci.quantity * stripsPerPkg)
                                  : ci.quantity),
                        );
                    final deltaUnits =
                        isStripProduct && item.selectedUnit != 'strip'
                            ? stripsPerPkg
                            : 1;
                    if (usedUnits + deltaUnits > effectiveStock) {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(s.outOfStock),
                          backgroundColor: Colors.red,
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                      return;
                    }
                  }
                  final vid = item.product.vendorId;
                  if (vid != null) {
                    _estimates.remove(vid);
                    _estimateKeys.remove(vid);
                  }
                  ref
                      .read(cartProvider.notifier)
                      .updateQuantity(item, item.quantity + 1);
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qtyBtn(IconData icon, bool isDark, VoidCallback onTap) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(8),
        child: Icon(icon, size: 18, color: AppColors.primary),
      ),
    ),
  );

  void _showClearConfirmation(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
  ) {
    bool isClearing = false;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppConfirmDialog(
          title: s.clearAll,
          message: s.isArabic
              ? 'هل أنت متأكد من حذف جميع المنتجات من السلة؟'
              : 'Are you sure you want to remove all items from your cart?',
          confirmLabel: s.yes,
          cancelLabel: s.cancel,
          icon: LucideIcons.trash2,
          confirmIcon: LucideIcons.trash2,
          isDestructive: true,
          isLoading: isClearing,
          loadingLabel: s.processing,
          onCancel: () => Navigator.pop(dialogContext),
          onConfirm: () async {
            if (isClearing) return;
            setDialogState(() => isClearing = true);
            try {
              await ref.read(cartProvider.notifier).clearCart();
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }
            } finally {
              if (dialogContext.mounted) {
                setDialogState(() => isClearing = false);
              }
            }
          },
        ),
      ),
    );
  }
}

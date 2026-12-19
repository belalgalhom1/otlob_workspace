import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:core/core.dart';
import 'package:otlob_customer/core/utils/error_utils.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../cart/presentation/providers/cart_controller.dart';

class OrderOfferBottomSheet extends ConsumerStatefulWidget {
  final Map<String, dynamic> product;
  final List<Map<String, dynamic>>? items;
  final String? notes;
  final String vendorId;
  final String vendorName;

  const OrderOfferBottomSheet({
    super.key,
    required this.product,
    this.items,
    this.notes,
    required this.vendorId,
    required this.vendorName,
  });

  @override
  ConsumerState<OrderOfferBottomSheet> createState() =>
      _OrderOfferBottomSheetState();
}

class _OrderOfferBottomSheetState extends ConsumerState<OrderOfferBottomSheet> {
  bool _isSubmitting = false;

  String _formatPrice(num value) {
    final d = value.toDouble();
    return d == d.roundToDouble() ? d.round().toString() : d.toStringAsFixed(2);
  }

  List<Map<String, dynamic>> _normalizedItems() {
    if (widget.items != null && widget.items!.isNotEmpty) {
      return widget.items!;
    }
    return [widget.product];
  }

  double _computeLineTotal(Map<String, dynamic> item) {
    final basePrice =
        double.tryParse((item['price'] ?? item['basePrice'] ?? 0).toString()) ??
            0.0;
    final qty = int.tryParse((item['quantity'] ?? 1).toString()) ?? 1;
    final rawOptions = item['options'];
    double optionsTotal = 0.0;
    if (rawOptions is List) {
      for (final opt in rawOptions) {
        if (opt is Map) {
          optionsTotal +=
              double.tryParse((opt['priceAdded'] ?? 0).toString()) ?? 0.0;
        }
      }
    }
    return (basePrice + optionsTotal) * (qty < 1 ? 1 : qty);
  }

  bool _hasRichDetails(Map<String, dynamic> item) {
    final vName =
        (item['variantNameAr'] ?? item['variantName'])?.toString().trim() ?? '';
    final opts = item['options'] is List ? (item['options'] as List) : const [];
    final qty = int.tryParse((item['quantity'] ?? 1).toString()) ?? 1;
    final unit = item['selectedUnit']?.toString();
    return vName.isNotEmpty || opts.isNotEmpty || qty > 1 || unit == 'strip';
  }

  String _bundleTitle(int count, bool isAr) {
    if (!isAr) return 'Order Offer ($count items)';
    if (count == 2) return 'عرض طلب (صنفان)';
    if (count >= 3 && count <= 10) return 'عرض طلب ($count أصناف)';
    return 'عرض طلب ($count صنف)';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final product = widget.product;
    final items = _normalizedItems();
    final hasMultipleItems = items.length > 1;
    final showItemsBreakdown =
        hasMultipleItems || (items.length == 1 && _hasRichDetails(items.first));

    final isCustomTotal = !hasMultipleItems &&
        (product['isCustomTotal'] == true ||
            (items.length == 1 && items.first['isCustomTotal'] == true));
    final singleSource = items.length == 1 ? items.first : product;
    final name = hasMultipleItems
        ? _bundleTitle(items.length, isAr)
        : (isCustomTotal &&
                (singleSource['name']?.toString().trim() == 'إجمالي الطلب' ||
                    (singleSource['name']?.toString().trim().isEmpty ?? true))
            ? (isAr ? 'إجمالي الطلب' : 'Order Total')
            : (isAr &&
                    singleSource['nameAr'] != null &&
                    singleSource['nameAr'].toString().trim().isNotEmpty
                ? singleSource['nameAr'].toString().trim()
                : (singleSource['name']?.toString().trim() ?? s.offerTitle)));

    final description = (widget.notes?.trim().isNotEmpty == true)
        ? widget.notes!.trim()
        : (isAr &&
                singleSource['descriptionAr'] != null &&
                singleSource['descriptionAr'].toString().trim().isNotEmpty
            ? singleSource['descriptionAr'].toString().trim()
            : (singleSource['description']?.toString().trim() ?? ''));

    final double totalNum = items.isNotEmpty
        ? items.fold(0.0, (sum, item) => sum + _computeLineTotal(item))
        : (double.tryParse(
              (product['price'] ?? product['basePrice'] ?? 0).toString(),
            ) ??
            0.0);
    final priceLabel = _formatPrice(totalNum);
    final image =
        (singleSource['imageUrl'] ?? singleSource['image'] ?? product['imageUrl'] ?? product['image'])
            ?.toString()
            .trim();
    final hasSingleHeroImage =
        !hasMultipleItems && image != null && image.isNotEmpty;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.84,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (hasSingleHeroImage) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: double.infinity,
                        height: 200,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : Colors.grey.shade50,
                        child: CachedNetworkImage(
                          imageUrl: ImageUtils.formatImageUrl(image),
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                  ] else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              isCustomTotal
                                  ? LucideIcons.receipt
                                  : LucideIcons.shoppingBag,
                              color: AppColors.primary,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isCustomTotal
                                      ? (isAr
                                          ? 'طلب منتج غير موجود بالقائمة'
                                          : 'Unlisted Product Order')
                                      : s.offerTitle,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.vendorName,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.85)
                                        : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Header Row: Title + Grand Total Pill
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Text(
                          name,
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            letterSpacing: isAr ? null : -0.3,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '$priceLabel ${s.egp}',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primary,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Multi-item (or variant/option-rich) breakdown list
                  if (showItemsBreakdown) ...[
                    const SizedBox(height: 14),
                    ...items.map((item) => _buildOfferItemRow(
                          item,
                          isAr: isAr,
                          isDark: isDark,
                          egp: s.egp,
                        )),
                  ],

                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.04)
                            : Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        description,
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? Colors.white70 : Colors.grey.shade800,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),

          // Footer Actions
          Container(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSubmitting ? null : () => Navigator.pop(context),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        side: const BorderSide(color: Colors.grey, width: 1.3),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Text(
                        s.cancelOrder,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: _isSubmitting
                          ? null
                          : () async {
                              setState(() => _isSubmitting = true);
                              try {
                                final offerMsgId =
                                    product['offerMessageId']?.toString().trim();
                                if (offerMsgId != null && offerMsgId.isNotEmpty) {
                                  await ref.read(cartProvider.notifier).addOffer(
                                        widget.vendorId,
                                        offerMessageId: offerMsgId,
                                      );
                                } else {
                                  await ref.read(cartProvider.notifier).addItem(
                                    {
                                      ...product,
                                      'vendorId': widget.vendorId,
                                      'vendorName': widget.vendorName,
                                    },
                                    specialRequest: description.isNotEmpty
                                        ? description
                                        : null,
                                  );
                                }
                                if (!context.mounted) return;
                                final router = GoRouter.maybeOf(context);
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(s.addedToCart)),
                                );
                                router?.push('/cart');
                              } catch (e) {
                                if (!context.mounted) return;
                                setState(() => _isSubmitting = false);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ErrorUtils.translate(context, e),
                                    ),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.black,
                        minimumSize: const Size(double.infinity, 52),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: Colors.black,
                              ),
                            )
                          : Text(
                              s.confirmOrder,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOfferItemRow(
    Map<String, dynamic> item, {
    required bool isAr,
    required bool isDark,
    required String egp,
  }) {
    final itemName = isAr &&
            item['nameAr'] != null &&
            item['nameAr'].toString().trim().isNotEmpty
        ? item['nameAr'].toString().trim()
        : (item['name']?.toString().trim() ?? '');
    final variantName = isAr &&
            item['variantNameAr'] != null &&
            item['variantNameAr'].toString().trim().isNotEmpty
        ? item['variantNameAr'].toString().trim()
        : (item['variantName']?.toString().trim() ?? '');
    final qty = int.tryParse((item['quantity'] ?? 1).toString()) ?? 1;
    final selectedUnit = item['selectedUnit']?.toString();
    final itemImage = (item['imageUrl'] ?? item['image'])?.toString().trim();
    final rawOptions = item['options'] is List
        ? (item['options'] as List)
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : const <Map<String, dynamic>>[];
    final itemDesc = isAr
        ? (item['descriptionAr'] ?? item['description'])?.toString().trim()
        : (item['description'] ?? item['descriptionAr'])?.toString().trim();
    final lineTotal = _computeLineTotal(item);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.grey.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.shade200,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: itemImage != null && itemImage.isNotEmpty
                ? CachedNetworkImage(
                    imageUrl: ImageUtils.thumbnailUrl(itemImage),
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  )
                : Container(
                    width: 48,
                    height: 48,
                    color: AppColors.primary.withValues(alpha: 0.12),
                    child: const Icon(
                      LucideIcons.package,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${qty}x',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        itemName,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ],
                ),
                if (variantName.isNotEmpty || selectedUnit == 'strip') ...[
                  const SizedBox(height: 5),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (variantName.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            variantName,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white70 : Colors.black87,
                            ),
                          ),
                        ),
                      if (selectedUnit == 'strip')
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.blue.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            isAr ? 'شريط' : 'Strip',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.blue,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
                if (rawOptions.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  for (final opt in rawOptions)
                    Text(
                      '+ ${isAr && (opt['nameAr']?.toString().trim().isNotEmpty ?? false) ? opt['nameAr'] : (opt['name'] ?? '')}${(num.tryParse(opt['priceAdded']?.toString() ?? '0') ?? 0) > 0 ? ' (+${opt['priceAdded']} $egp)' : ''}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white60 : Colors.grey.shade700,
                      ),
                    ),
                ],
                if (itemDesc != null && itemDesc.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    itemDesc,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white54 : Colors.grey.shade600,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_formatPrice(lineTotal)} $egp',
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : Colors.black87,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

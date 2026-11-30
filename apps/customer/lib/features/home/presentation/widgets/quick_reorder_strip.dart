import 'package:data/data.dart' show QuickReorderItem;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/utils/image_utils.dart';
import '../../../../core/widgets/auth_prompt_dialog.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../cart/presentation/providers/cart_controller.dart';
import '../providers/quick_reorder_provider.dart';
import 'category_icon_image.dart';
import 'home_design_tokens.dart';

/// Horizontal "اطلب مجدداً" (Quick Reorder) strip for the Customer Home Screen.
///
/// Displays the customer's habitual meals & products returned by the backend
/// (`GET /orders/my/quick-reorder`) with live pricing and a one-tap `+` button
/// (upgrading cleanly to an inline `- qty +` stepper once in the cart).
class QuickReorderStrip extends ConsumerStatefulWidget {
  const QuickReorderStrip({
    super.key,
    required this.palette,
    required this.sectionGap,
    this.verticalList = false,
    this.showHeader = true,
  });

  final HomePalette palette;
  final double sectionGap;
  final bool verticalList;
  final bool showHeader;

  @override
  ConsumerState<QuickReorderStrip> createState() => _QuickReorderStripState();
}

class _QuickReorderStripState extends ConsumerState<QuickReorderStrip> {
  final Set<String> _busyKeys = <String>{};

  CartItem? _findMatchingCartItem(
    CartState cartState,
    QuickReorderItem item,
  ) {
    final basket = cartState.vendorBaskets[item.vendorId];
    if (basket == null || basket.isEmpty) return null;
    final targetVariantId = item.variantId ?? '';
    final targetOptionsKey = item.canonicalOptionsKey;
    for (final ci in basket) {
      if (ci.productId == item.productId &&
          (ci.variantId ?? '') == targetVariantId &&
          ci.selectedUnit == item.selectedUnit &&
          ci.optionsKey == targetOptionsKey) {
        return ci;
      }
    }
    return null;
  }

  String _formatPrice(double value) {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.005) {
      return rounded.toStringAsFixed(0);
    }
    return value.toStringAsFixed(2);
  }

  String _buildSubtitle(QuickReorderItem item, bool isAr, AppStrings s) {
    final parts = <String>[item.localizedVendorName(isAr)];
    final variantLabel = item.localizedVariantName(isAr);
    if (variantLabel != null) {
      parts.add(variantLabel);
    }
    if (item.selectedUnit == 'strip') {
      parts.add(s.strip);
    } else if (item.options.isNotEmpty) {
      parts.add(item.options.first.localizedName(isAr));
    }
    return parts.join(' • ');
  }

  void _openVendorAtProduct(BuildContext context, QuickReorderItem item) {
    context.push(
      '/vendor',
      extra: {
        'id': item.vendorId,
        'name': item.vendorName,
        'nameAr': item.vendorNameAr,
        'productId': item.productId,
        if (item.variantId != null) 'variantId': item.variantId,
      },
    );
  }

  Future<void> _handleQuickAdd(
    QuickReorderItem item,
    CartItem? existingCartItem,
  ) async {
    if (_busyKeys.contains(item.key)) return;

    final authStatus = ref.read(authControllerProvider);
    if (authStatus != AuthStatus.authenticated) {
      if (mounted) AuthPromptDialog.show(context);
      return;
    }

    if (!item.isVendorOpen) {
      if (mounted) {
        final s = AppStrings.of(context);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(s.storeCurrentlyClosed),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
            ),
          );
      }
      return;
    }

    setState(() => _busyKeys.add(item.key));
    HapticFeedback.lightImpact();

    try {
      final cartNotifier = ref.read(cartProvider.notifier);
      if (existingCartItem != null && existingCartItem.backendId != null) {
        await cartNotifier.updateQuantity(
          existingCartItem,
          existingCartItem.quantity + 1,
        );
      } else {
        await cartNotifier.addItem(
          {
            'id': item.productId,
            'vendorId': item.vendorId,
            'name': item.productName,
            if (item.productNameAr != null) 'nameAr': item.productNameAr,
            'price': item.unitPrice,
          },
          unit: item.selectedUnit,
          variant: item.variantId != null
              ? {
                  'id': item.variantId,
                  if (item.variantName != null) 'name': item.variantName,
                  if (item.variantNameAr != null) 'nameAr': item.variantNameAr,
                }
              : null,
          options: item.options
              .map((o) => o.toCartOptionPayload())
              .toList(growable: false),
        );
      }

      if (mounted) {
        final s = AppStrings.of(context);
        final isAr = s.isArabic;
        final productTitle = item.localizedProductName(isAr);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('${s.addedToCart}: $productTitle'),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(milliseconds: 1600),
            ),
          );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(ErrorUtils.translate(context, e)),
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busyKeys.remove(item.key));
      }
    }
  }

  Future<void> _handleDecrement(
    QuickReorderItem item,
    CartItem existingCartItem,
  ) async {
    if (_busyKeys.contains(item.key)) return;
    setState(() => _busyKeys.add(item.key));
    HapticFeedback.selectionClick();
    try {
      await ref
          .read(cartProvider.notifier)
          .updateQuantity(existingCartItem, existingCartItem.quantity - 1);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(ErrorUtils.translate(context, e)),
              behavior: SnackBarBehavior.floating,
              backgroundColor: const Color(0xFFDC2626),
            ),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busyKeys.remove(item.key));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final itemsAsync = ref.watch(quickReorderProvider);
    final items = itemsAsync.value;
    if (items == null || items.isEmpty) {
      return const SizedBox.shrink();
    }

    final palette = widget.palette;
    final s = AppStrings.of(context);
    final isAr = s.isArabic;
    final cartState = ref.watch(cartProvider);

    final cards = widget.verticalList
        ? ListView.separated(
            key: const ValueKey('home_quick_reorder_list'),
            shrinkWrap: true,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final item = items[index];
              return _buildReorderCard(
                context,
                item: item,
                existingCartItem: _findMatchingCartItem(cartState, item),
                palette: palette,
                s: s,
                isAr: isAr,
                fullWidth: true,
              );
            },
          )
        : SizedBox(
            height: 102,
            child: ListView.separated(
              key: const ValueKey('home_quick_reorder_list'),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              clipBehavior: Clip.none,
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final item = items[index];
                final existingCartItem = _findMatchingCartItem(cartState, item);
                return _buildReorderCard(
                  context,
                  item: item,
                  existingCartItem: existingCartItem,
                  palette: palette,
                  s: s,
                  isAr: isAr,
                );
              },
            ),
          );

    if (!widget.showHeader) {
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.12,
        child: cards,
      );
    }

    return Padding(
      key: const ValueKey('home_quick_reorder_section'),
      padding: EdgeInsets.only(top: widget.sectionGap + 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Section Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: HomeDesignTokens.gold.withValues(
                    alpha: palette.isDark ? 0.16 : 0.14,
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: HomeDesignTokens.gold.withValues(alpha: 0.35),
                    width: 0.9,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.replay_rounded,
                  size: 15,
                  color: palette.goldText,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      s.quickReorder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HomeDesignTokens.text(
                        size: 15.5,
                        weight: FontWeight.w900,
                        color: palette.textPrimary,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      s.quickReorderSub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: HomeDesignTokens.text(
                        size: 11.0,
                        weight: FontWeight.w600,
                        color: palette.textMuted,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),

          // Quick Reorder Cards
          cards,
        ],
      ),
    );
  }

  Widget _buildReorderCard(
    BuildContext context, {
    required QuickReorderItem item,
    required CartItem? existingCartItem,
    required HomePalette palette,
    required AppStrings s,
    required bool isAr,
    bool fullWidth = false,
  }) {
    final isBusy = _busyKeys.contains(item.key);
    final isClosed = !item.isVendorOpen;
    final productName = item.localizedProductName(isAr);
    final subtitle = _buildSubtitle(item, isAr, s);
    final rawImg = item.imageUrl?.trim() ?? '';
    final imageUrl = rawImg.isNotEmpty ? ImageUtils.formatImageUrl(rawImg) : '';
    final priceText = '${_formatPrice(item.unitPrice)} ${s.egp.trim()}';
    final originalPriceText = item.hasDiscount
        ? _formatPrice(item.originalPrice!)
        : null;
    final qtyInCart = existingCartItem?.quantity ?? 0;

    return SizedBox(
      width: fullWidth ? double.infinity : 238,
      height: fullWidth ? 96 : null,
      child: Container(
        key: ValueKey('quick_reorder_card_${item.key}'),
        decoration: BoxDecoration(
          color: palette.cardSurface1,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
            color: qtyInCart > 0
                ? HomeDesignTokens.gold.withValues(alpha: 0.55)
                : palette.borderSubtle,
            width: qtyInCart > 0 ? 1.2 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: palette.cardShadowColor,
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            onTap: () => _openVendorAtProduct(context, item),
            borderRadius: BorderRadius.circular(15),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.12,
              child: Padding(
                padding: const EdgeInsets.all(9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Square Product Thumbnail
                    SizedBox(
                      width: 78,
                      height: 78,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              color: palette.cardSurface2,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: palette.borderSubtle,
                                width: 0.8,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(11),
                              child: imageUrl.isNotEmpty
                                  ? TransparentBgNetworkImage(
                                      imageUrl: imageUrl,
                                      mode: BackgroundRemovalMode.autoUniform,
                                      fit: BoxFit.contain,
                                      maxCacheDimension: 220,
                                      placeholderBuilder: (_) => Center(
                                        child: Icon(
                                          Icons.fastfood_rounded,
                                          size: 24,
                                          color: palette.textMuted.withValues(
                                            alpha: 0.45,
                                          ),
                                        ),
                                      ),
                                      fallbackBuilder: (_) => Center(
                                        child: Icon(
                                          Icons.fastfood_rounded,
                                          size: 26,
                                          color: palette.goldText,
                                        ),
                                      ),
                                    )
                                  : Center(
                                      child: Icon(
                                        Icons.fastfood_rounded,
                                        size: 26,
                                        color: palette.goldText,
                                      ),
                                    ),
                            ),
                          ),
                          if (isClosed)
                            Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.48),
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          if (item.orderCount >= 2)
                            PositionedDirectional(
                              top: 4,
                              start: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.72),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  '×${item.orderCount}',
                                  style: HomeDesignTokens.numeric(
                                    size: 9.5,
                                    weight: FontWeight.w800,
                                    color: HomeDesignTokens.gold,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Details + Price + One-Tap (+) Action
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          // Product Name & Store/Variant Subtitle
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                productName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HomeDesignTokens.text(
                                  size: 13.0,
                                  weight: FontWeight.w800,
                                  color: palette.textPrimary,
                                  height: 1.2,
                                ),
                              ),
                              const SizedBox(height: 2.5),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HomeDesignTokens.text(
                                  size: 11.0,
                                  weight: FontWeight.w600,
                                  color: palette.textMuted,
                                  height: 1.15,
                                ),
                              ),
                            ],
                          ),

                          // Bottom Row: Live Price + Tactile (+) Button / Stepper
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.baseline,
                                    textBaseline: TextBaseline.alphabetic,
                                    children: [
                                      Text(
                                        priceText,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: HomeDesignTokens.numeric(
                                          size: 13.0,
                                          weight: FontWeight.w900,
                                          color: palette.goldText,
                                          height: 1.1,
                                        ),
                                      ),
                                      if (originalPriceText != null) ...[
                                        const SizedBox(width: 4),
                                        Text(
                                          originalPriceText,
                                          maxLines: 1,
                                          softWrap: false,
                                          style: HomeDesignTokens.numeric(
                                            size: 10.5,
                                            weight: FontWeight.w600,
                                            color: palette.textMuted,
                                            height: 1.1,
                                          ).copyWith(
                                            decoration:
                                                TextDecoration.lineThrough,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _buildActionControl(
                                item: item,
                                existingCartItem: existingCartItem,
                                isBusy: isBusy,
                                isClosed: isClosed,
                                palette: palette,
                                isAr: isAr,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionControl({
    required QuickReorderItem item,
    required CartItem? existingCartItem,
    required bool isBusy,
    required bool isClosed,
    required HomePalette palette,
    required bool isAr,
  }) {
    if (isClosed) {
      return Container(
        key: ValueKey('quick_reorder_closed_${item.key}'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: palette.discountBgRed,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: palette.discountBorderRed, width: 0.8),
        ),
        child: Text(
          isAr ? 'مغلق' : 'Closed',
          style: HomeDesignTokens.text(
            size: 10.0,
            weight: FontWeight.w800,
            color: palette.discountTextRed,
            height: 1.1,
          ),
        ),
      );
    }

    if (isBusy) {
      return Container(
        width: 32,
        height: 32,
        decoration: const BoxDecoration(
          color: HomeDesignTokens.gold,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: HomeDesignTokens.darkOnGold,
          ),
        ),
      );
    }

    if (existingCartItem != null && existingCartItem.quantity > 0) {
      return Container(
        key: ValueKey('quick_reorder_stepper_${item.key}'),
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          color: HomeDesignTokens.gold.withValues(
            alpha: palette.isDark ? 0.16 : 0.14,
          ),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: HomeDesignTokens.gold.withValues(alpha: 0.6),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              key: ValueKey('quick_reorder_dec_${item.key}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleDecrement(item, existingCartItem),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                child: Icon(
                  existingCartItem.quantity == 1
                      ? Icons.delete_outline_rounded
                      : Icons.remove_rounded,
                  size: 14,
                  color: palette.goldText,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '${existingCartItem.quantity}',
                style: HomeDesignTokens.numeric(
                  size: 12.0,
                  weight: FontWeight.w900,
                  color: palette.textPrimary,
                  height: 1.1,
                ),
              ),
            ),
            GestureDetector(
              key: ValueKey('quick_reorder_add_${item.key}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _handleQuickAdd(item, existingCartItem),
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: HomeDesignTokens.gold,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.add_rounded,
                  size: 15,
                  color: HomeDesignTokens.darkOnGold,
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Default 1-tap (+) add-to-cart button
    return GestureDetector(
      key: ValueKey('quick_reorder_add_${item.key}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _handleQuickAdd(item, null),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: HomeDesignTokens.gold,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: HomeDesignTokens.gold.withValues(alpha: 0.30),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: const Icon(
          Icons.add_rounded,
          size: 19,
          color: HomeDesignTokens.darkOnGold,
        ),
      ),
    );
  }
}

/// Compact "اطلب مجدداً" / "Order again" pill button that fits inline inside
/// HomeScreen headers with 0px extra vertical height and opens
/// [QuickReorderBottomSheet] on tap. Auto-hides when no past items exist.
class QuickReorderActionPill extends ConsumerWidget {
  const QuickReorderActionPill({
    super.key,
    required this.palette,
    this.trailingSpacing = 0,
  });

  final HomePalette palette;
  final double trailingSpacing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(quickReorderProvider).value;
    if (items == null || items.isEmpty) {
      return const SizedBox.shrink();
    }

    final s = AppStrings.of(context);
    return Padding(
      padding: EdgeInsetsDirectional.only(end: trailingSpacing),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('home_quick_reorder_pill'),
          onTap: () => QuickReorderBottomSheet.show(context, palette: palette),
          borderRadius: BorderRadius.circular(999),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
            decoration: BoxDecoration(
              color: HomeDesignTokens.gold.withValues(
                alpha: palette.isDark ? 0.16 : 0.12,
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: HomeDesignTokens.gold.withValues(alpha: 0.45),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.replay_rounded,
                  size: 13.5,
                  color: palette.goldText,
                ),
                const SizedBox(width: 4),
                Text(
                  s.quickReorder,
                  maxLines: 1,
                  softWrap: false,
                  style: HomeDesignTokens.text(
                    size: 11.5,
                    weight: FontWeight.w800,
                    color: palette.goldText,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Sleek modal bottom sheet displaying the customer's up-to-3 Quick Reorder
/// items with live pricing and 1-tap add-to-cart controls.
class QuickReorderBottomSheet extends StatelessWidget {
  const QuickReorderBottomSheet({
    super.key,
    required this.palette,
  });

  final HomePalette palette;

  static Future<void> show(
    BuildContext context, {
    required HomePalette palette,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickReorderBottomSheet(palette: palette),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final media = MediaQuery.of(context);
    final bottomInset = media.padding.bottom;
    final maxSheetHeight = (media.size.height * 0.78).clamp(320.0, 680.0);
    final sheetBg = palette.isDark ? const Color(0xFF0E1528) : Colors.white;
    final sheetPalette = palette.isDark ? HomePalette.nightSky : HomePalette.light;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxSheetHeight),
      child: Container(
        key: const ValueKey('quick_reorder_bottom_sheet'),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(
              color: HomeDesignTokens.gold.withValues(alpha: 0.35),
              width: 1,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: palette.isDark ? 0.55 : 0.16),
              blurRadius: 24,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 10, 16, bottomInset + 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.textMuted.withValues(alpha: 0.28),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Pinned Header
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: HomeDesignTokens.gold.withValues(
                        alpha: palette.isDark ? 0.16 : 0.14,
                      ),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: HomeDesignTokens.gold.withValues(alpha: 0.40),
                        width: 0.9,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.replay_rounded,
                      size: 18,
                      color: sheetPalette.goldText,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          s.quickReorder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HomeDesignTokens.text(
                            size: 16.5,
                            weight: FontWeight.w900,
                            color: sheetPalette.textPrimary,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          s.quickReorderSub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HomeDesignTokens.text(
                            size: 12.0,
                            weight: FontWeight.w600,
                            color: sheetPalette.textMuted,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: sheetPalette.textMuted,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Scrollable list of up to 12 Quick Reorder items
              Flexible(
                child: QuickReorderStrip(
                  palette: sheetPalette,
                  sectionGap: 0,
                  verticalList: true,
                  showHeader: false,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


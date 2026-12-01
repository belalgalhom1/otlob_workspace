import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ui_kit/ui_kit.dart' hide AppColors;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/providers/platform_settings_provider.dart';
import '../../../../core/utils/image_utils.dart';
import 'package:otlob_customer/core/utils/error_utils.dart';
import '../../../../core/widgets/floating_cart_overlay.dart';
import '../providers/home_controller.dart';
import '../providers/discovery_search_controller.dart';
import '../widgets/category_icon_image.dart';
import '../widgets/vendor_card.dart';
import '../widgets/vendor_card_helpers.dart';
import '../widgets/vertical_offer_banners.dart';

class AllVendorsScreen extends ConsumerStatefulWidget {
  final String type;
  const AllVendorsScreen({super.key, required this.type});

  @override
  ConsumerState<AllVendorsScreen> createState() => _AllVendorsScreenState();
}

class _AllVendorsScreenState extends ConsumerState<AllVendorsScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  Timer? _searchDebounce;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _searchQuery = value);
    });
  }

  String _localizedVendorName(AppStrings s, dynamic v) {
    if (s.isArabic) {
      final ar = v['nameAr']?.toString().trim() ?? '';
      if (ar.isNotEmpty) return ar;
    }
    return (v['name'] ?? v['storeName'] ?? s.stores).toString();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final homeState = ref.watch(homeControllerProvider);

    String title = widget.type == 'all' ? s.allStores : s.stores;

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : Colors.grey.shade50,
      body: Stack(
        children: [
          homeState.when(
            data: (data) {
              final allVendors = data.products;
              final categoryVendors = widget.type == 'all'
                  ? allVendors
                  : allVendors.where((v) => v['type'] == widget.type).toList();

              // Resolve dynamic title and vertical ID from categories data
              String? currentVerticalId;
              if (widget.type != 'all') {
                final cat = data.categories
                    .where((c) => c['type'] == widget.type)
                    .firstOrNull;
                if (cat != null) {
                  currentVerticalId = cat['id']?.toString();
                  title = (s.isArabic && cat['nameAr'] != null)
                      ? cat['nameAr']
                      : cat['name'];
                }
              }

              // Business-type-specific featured offers (same design as Home Hot Deals, banner sized)
              final verticalOffers = data.offers.where((offer) {
                final offerVerticalId =
                    offer['verticalId']?.toString().trim() ?? '';
                final offerVerticalSlug =
                    offer['verticalSlug']?.toString().trim() ?? '';
                if (widget.type == 'all') {
                  return offerVerticalId.isEmpty;
                }
                if (currentVerticalId != null &&
                    currentVerticalId.isNotEmpty &&
                    offerVerticalId == currentVerticalId) {
                  return true;
                }
                if (offerVerticalSlug.isNotEmpty &&
                    offerVerticalSlug == widget.type) {
                  return true;
                }
                return false;
              }).toList();

              // Search results from Discovery Search
              final discoverySearch = _searchQuery.isEmpty
                  ? null
                  : ref.watch(
                      discoverySearchControllerProvider((
                        query: _searchQuery,
                        verticalId:
                            widget.type == 'all' ? null : currentVerticalId,
                      )),
                    );

              final q = _searchQuery.trim().toLowerCase();
              final filtered = categoryVendors.where((v) {
                if (q.isEmpty) return true;
                final name = (v['name'] as String? ?? '').toLowerCase();
                final nameAr = (v['nameAr'] as String? ?? '').toLowerCase();
                return name.contains(q) || nameAr.contains(q);
              }).toList();

              return CustomScrollView(
                slivers: [
                  _buildAppBar(title, isDark),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
                      child: _buildSearchBar(
                        s,
                        isDark,
                        categoryVendors: categoryVendors,
                      ),
                    ),
                  ),
                  if (_searchQuery.isEmpty && verticalOffers.isNotEmpty)
                    SliverToBoxAdapter(
                      child: VerticalOfferBanners(
                        offers: verticalOffers,
                        vendors: allVendors,
                        isDark: isDark,
                        s: s,
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                    sliver: SliverToBoxAdapter(
                      child: Text(
                        _searchQuery.isEmpty ? s.allResults : s.searchResults,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ),
                  ),
                  if (_searchQuery.isNotEmpty)
                    discoverySearch!.when(
                      data: (results) {
                        if (results.isEmpty) {
                          return SliverFillRemaining(
                            child: _buildEmptyState(s),
                          );
                        }
                        return SliverPadding(
                          padding: EdgeInsets.only(
                            bottom: 32 + MediaQuery.paddingOf(context).bottom,
                          ),
                          sliver: SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) => _buildDiscoveryResultCard(
                                s,
                                results[index],
                                isDark,
                              ),
                              childCount: results.length,
                            ),
                          ),
                        );
                      },
                      loading: () => const SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(64),
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      ),
                      error: (e, st) => SliverToBoxAdapter(
                        child: Center(
                          child: Text(
                            '${s.searchErrorPrefix}${ErrorUtils.translate(context, e)}',
                            style: TextStyle(
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (filtered.isEmpty)
                    SliverFillRemaining(
                      child: _buildEmptyState(s),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        0,
                        16,
                        32 + MediaQuery.paddingOf(context).bottom,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: VendorCard(vendor: filtered[index]),
                          ),
                          childCount: filtered.length,
                        ),
                      ),
                    ),
                ],
              );
            },
            loading: () => const SafeArea(child: Center(child: CircularProgressIndicator())),
            error: (e, st) => SafeArea(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    '${s.errorPrefix}${ErrorUtils.translate(context, e)}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                  ),
                ),
              ),
            ),
          ),
          const FloatingCartOverlay(),
        ],
      ),
    );
  }

  Widget _buildEmptyState(AppStrings s) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text(s.noResults, style: TextStyle(color: Colors.grey.shade500, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildDiscoveryResultCard(AppStrings s, Map<String, dynamic> v, bool isDark) {
    final products = v['matchingProducts'] as List<dynamic>? ?? [];
    final isAr = s.isArabic;
    final platformSettings = ref.watch(platformSettingsProvider).value;
    final logoUrl = resolveVendorLogoUrl(v);
    final deliveryFeeAmount = resolveVendorDeliveryFeeAmount(
      v,
      settings: platformSettings,
    );
    final deliveryFeeLabel = formatVendorDeliveryPrice(
      deliveryFeeAmount,
      isAr: isAr,
    );
    final deliveryTimeLabel = (isAr
            ? v['deliveryTime']
            : (v['deliveryTimeEn'] ?? v['deliveryTime']))
        ?.toString()
        .trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 20, left: 16, right: 16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 10, offset: const Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Vendor Header
          Padding(
            padding: const EdgeInsets.all(14),
            child: InkWell(
              onTap: () => context.push('/vendor', extra: v),
              child: Row(
                children: [
                  AppNetworkAvatar(
                    imageUrl: logoUrl.isNotEmpty
                        ? ImageUtils.thumbnailUrl(logoUrl)
                        : null,
                    size: 54,
                    borderRadius: 14,
                    fallbackIcon: Icons.storefront_rounded,
                    fallbackIconSize: 24,
                    backgroundColor: isDark
                        ? AppColors.fieldDark
                        : Colors.grey.shade200,
                    foregroundColor: AppColors.primary,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (v['tag'] == 'Premium' || v['tag'] == 'Top Rated')
                              Padding(
                                padding: const EdgeInsetsDirectional.only(end: 6),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(color: Colors.purple.shade700, borderRadius: BorderRadius.circular(4)),
                                  child: Text(AppStrings.of(context).proLabel, style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                ),
                              ),
                            Expanded(
                              child: Text(_localizedVendorName(s, v),
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 15.5,
                                      color: isDark ? Colors.white : Colors.black87),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.star_rounded, color: Colors.amber, size: 14),
                                const SizedBox(width: 2.5),
                                Text(
                                  (v['rating'] as num? ?? 0).toStringAsFixed(1),
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12.5,
                                    color: isDark ? Colors.white : Colors.black87,
                                  ),
                                ),
                                if (deliveryTimeLabel != null &&
                                    deliveryTimeLabel.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.schedule_rounded,
                                    size: 13,
                                    color: isDark
                                        ? const Color(0xFFB5B0A6)
                                        : const Color(0xFF6B655C),
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    deliveryTimeLabel,
                                    style: TextStyle(
                                      color: isDark
                                          ? const Color(0xFFE5E2DC)
                                          : const Color(0xFF33302B),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                                if (deliveryFeeLabel != null) ...[
                                  const SizedBox(width: 8),
                                  Icon(
                                    Icons.delivery_dining_rounded,
                                    size: 14,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    deliveryFeeLabel,
                                    style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const AppAdaptiveChevron(color: Colors.grey, size: 22),
                ],
              ),
            ),
          ),

          // Horizontal Product List
          if (products.isNotEmpty)
            SizedBox(
              height: 195 * MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3),
              child: ListView.builder(
                padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
                scrollDirection: Axis.horizontal,
                itemCount: products.length,
                itemBuilder: (context, idx) {
                  final p = products[idx];
                  return _buildDiscoveryProductCard(s, v, p, isDark);
                },
              ),
            ),
          
          if (products.isEmpty)
             Padding(
               padding: const EdgeInsets.only(left: 16, right: 16, bottom: 20),
               child: Text(s.clickToViewMenu, style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 13)),
             ),
        ],
      ),
    );
  }

  Widget _buildDiscoveryProductCard(AppStrings s, Map<String, dynamic> vendor, dynamic p, bool isDark) {
    return GestureDetector(
      onTap: () => context.push('/vendor', extra: {
        ...vendor,
        'productId': p['id']?.toString(),
      }),
      child: Container(
        width: 150,
        margin: const EdgeInsets.only(right: 14),
        decoration: BoxDecoration(
          color: isDark ? AppColors.fieldDark : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isDark ? Colors.white10 : Colors.grey.shade100),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                  child: (p['image']?.toString().isNotEmpty ?? false)
                      ? TransparentBgNetworkImage(
                          imageUrl: ImageUtils.formatImageUrl(p['image']?.toString()),
                          mode: BackgroundRemovalMode.autoUniform,
                          height: 120,
                          width: 150,
                          fit: BoxFit.contain,
                          maxCacheDimension: 260,
                          fallbackBuilder: (_) => const SizedBox(
                            height: 120,
                            width: 150,
                            child: Center(
                              child: Icon(Icons.fastfood, size: 28, color: Colors.grey),
                            ),
                          ),
                        )
                      : Container(
                          height: 120,
                          width: 150,
                          color: Colors.transparent,
                          child: const Icon(Icons.fastfood, size: 28, color: Colors.grey),
                        ),
                ),
                Positioned(
                  bottom: 8, right: 8,
                  child: Container(
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 4)]),
                    child: const Icon(Icons.add_rounded, color: AppColors.primary, size: 28),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p['name'] ?? '',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: isDark ? Colors.white : Colors.black87),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text('${s.egp} ${p['price']}', style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900, fontSize: 14)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAppBar(String title, bool isDark) {
    return SliverAppBar(
      pinned: true,
      backgroundColor: isDark ? AppColors.backgroundDark : Colors.white,
      elevation: 0,
      centerTitle: true,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: isDark ? Colors.white : Colors.black, size: 20),
        onPressed: () => context.pop(),
      ),
      title: Text(
        title,
        style: TextStyle(color: isDark ? Colors.white : Colors.black, fontWeight: FontWeight.w900, fontSize: 16),
      ),
    );
  }

  Widget _buildSearchBar(
    AppStrings s,
    bool isDark, {
    List<dynamic> categoryVendors = const [],
  }) {
    final hints = <String>[s.searchInStores];
    for (final v in categoryVendors) {
      if (hints.length >= 4) break;
      final name = _localizedVendorName(s, v).trim();
      if (name.isNotEmpty) {
        hints.add(s.isArabic ? 'ابحث عن $name...' : 'Search for $name...');
      }
    }
    hints.add(
      s.isArabic ? 'ابحث عن متجر أو منتج...' : 'Search by store or product...',
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isDark ? AppColors.fieldDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF11100E),
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
            ),
            decoration: const InputDecoration(
              filled: false,
              fillColor: Colors.transparent,
              prefixIcon: Icon(
                Icons.search_rounded,
                color: AppColors.primary,
                size: 22,
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 15,
              ),
            ),
          ),
          TypewriterAnimatedHint(
            controller: _searchController,
            hints: hints,
            padding: const EdgeInsetsDirectional.only(start: 48, end: 16),
            cursorColor: AppColors.primary,
            style: TextStyle(
              color: isDark ? const Color(0xFFE5E2DC) : const Color(0xFF33302B),
              fontSize: 14.5,
            ),
          ),
        ],
      ),
    );
  }
}

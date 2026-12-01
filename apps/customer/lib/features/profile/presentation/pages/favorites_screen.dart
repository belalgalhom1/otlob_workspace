import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/router/route_paths.dart';
import '../../../../core/utils/error_utils.dart';
import '../../../../core/widgets/floating_cart_overlay.dart';
import '../../../home/presentation/providers/favorites_provider.dart';
import '../../../home/presentation/widgets/home_design_tokens.dart';
import '../../../home/presentation/widgets/vendor_card.dart';

/// Displays all stores the customer has added to their favorites list, with
/// live sync on unfavorite, instant Arabic/English search, pull-to-refresh,
/// and direct navigation into each store's page.
class FavoritesScreen extends ConsumerStatefulWidget {
  const FavoritesScreen({super.key});

  @override
  ConsumerState<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends ConsumerState<FavoritesScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _removedVendorIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    if (mounted && _removedVendorIds.isNotEmpty) {
      setState(() => _removedVendorIds.clear());
    }
    ref.invalidate(favoriteVendorsProvider);
    await Future.wait([
      ref.read(favoriteVendorsProvider.future).catchError((_) => <Map<String, dynamic>>[]),
      ref.read(favoritesProvider.notifier).refresh(),
    ]);
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final palette = HomePalette.of(context);
    final favoritesAsync = ref.watch(favoriteVendorsProvider);

    // React immediately when a vendor is removed or re-added from this screen
    // or from VendorDetailScreen while FavoritesScreen stays in the stack.
    ref.listen<Set<String>>(favoritesProvider, (prev, next) {
      if (prev == null || !mounted) return;
      final removed = prev.difference(next);
      final restored = next.intersection(_removedVendorIds);
      if (removed.isNotEmpty || restored.isNotEmpty) {
        setState(() {
          _removedVendorIds
            ..addAll(removed)
            ..removeAll(restored);
        });
      }
    });

    final loadedVendors = favoritesAsync.value;
    final activeVendors = loadedVendors?.where((v) {
      final id = v['id']?.toString().trim() ?? '';
      return id.isNotEmpty && !_removedVendorIds.contains(id);
    }).toList();
    final totalCount = activeVendors?.length ?? 0;

    return Scaffold(
      backgroundColor: palette.bgMain,
      appBar: AppBar(
        backgroundColor: palette.bgMain,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: palette.textPrimary,
          ),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(RoutePaths.home);
            }
          },
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              s.favorites,
              style: HomeDesignTokens.text(
                size: 19,
                weight: FontWeight.w800,
                color: palette.textPrimary,
              ),
            ),
            if (totalCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                key: const ValueKey('favorites_header_count_pill'),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEF4444).withValues(
                    alpha: palette.isDark ? 0.18 : 0.11,
                  ),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: const Color(0xFFEF4444).withValues(alpha: 0.30),
                    width: 0.9,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.favorite_rounded,
                      size: 12,
                      color: Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$totalCount',
                      style: HomeDesignTokens.numeric(
                        size: 12,
                        weight: FontWeight.w800,
                        color: const Color(0xFFEF4444),
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(
            height: 1,
            color: palette.borderSubtle,
          ),
        ),
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: HomeDesignTokens.gold,
            backgroundColor: palette.cardSurface1,
            onRefresh: _handleRefresh,
            child: favoritesAsync.when(
              loading: () => _buildLoadingState(palette),
              error: (error, _) => _buildErrorState(context, s, palette, error),
              data: (_) {
                final vendors = activeVendors ?? const [];
                if (vendors.isEmpty) {
                  return _buildEmptyState(context, s, palette);
                }

                final q = _searchQuery.trim().toLowerCase();
                final filtered = q.isEmpty
                    ? vendors
                    : vendors.where((v) {
                        final name =
                            (v['name'] ?? v['storeName'] ?? '').toString().toLowerCase();
                        final nameAr =
                            (v['nameAr'] ?? v['storeNameAr'] ?? '').toString().toLowerCase();
                        final vertical = v['vertical'];
                        final verticalName = vertical is Map
                            ? '${vertical['name'] ?? ''} ${vertical['nameAr'] ?? ''}'.toLowerCase()
                            : '';
                        return name.contains(q) ||
                            nameAr.contains(q) ||
                            verticalName.contains(q);
                      }).toList();

                return CustomScrollView(
                  key: const ValueKey('favorites_scroll_view'),
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                        child: _buildSearchField(s, palette),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                        child: Row(
                          children: [
                            Text(
                              q.isEmpty ? s.savedStores : s.searchResults,
                              style: HomeDesignTokens.text(
                                size: 15,
                                weight: FontWeight.w800,
                                color: palette.textPrimary,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${filtered.length}',
                              style: HomeDesignTokens.numeric(
                                size: 13,
                                weight: FontWeight.w700,
                                color: palette.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (filtered.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: _buildNoSearchResultsState(s, palette),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          2,
                          16,
                          24 + MediaQuery.paddingOf(context).bottom,
                        ),
                        sliver: SliverList(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final vendor = filtered[index];
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: VendorCard(
                                  key: ValueKey('favorite_vendor_${vendor['id']}'),
                                  vendor: vendor,
                                ),
                              );
                            },
                            childCount: filtered.length,
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const FloatingCartOverlay(),
        ],
      ),
    );
  }

  Widget _buildSearchField(AppStrings s, HomePalette palette) {
    return Container(
      decoration: BoxDecoration(
        color: palette.inputSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.borderSubtle,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.cardShadowColor,
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: TextField(
        key: const ValueKey('favorites_search_field'),
        controller: _searchController,
        onChanged: (value) => setState(() => _searchQuery = value),
        textInputAction: TextInputAction.search,
        style: HomeDesignTokens.text(
          size: 14.5,
          weight: FontWeight.w600,
          color: palette.textPrimary,
        ),
        decoration: InputDecoration(
          hintText: s.searchFavorites,
          hintStyle: HomeDesignTokens.text(
            size: 14,
            weight: FontWeight.w500,
            color: palette.textMuted,
          ),
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 20,
            color: palette.textMuted,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  tooltip: s.clearSearch,
                  icon: Icon(
                    Icons.close_rounded,
                    size: 18,
                    color: palette.textMuted,
                  ),
                  onPressed: _clearSearch,
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingState(HomePalette palette) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: CircularProgressIndicator(
              color: HomeDesignTokens.gold,
              strokeWidth: 3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorState(
    BuildContext context,
    AppStrings s,
    HomePalette palette,
    Object error,
  ) {
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(
                        alpha: palette.isDark ? 0.16 : 0.10,
                      ),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.wifi_off_rounded,
                      color: Color(0xFFEF4444),
                      size: 32,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    ErrorUtils.translate(context, error),
                    textAlign: TextAlign.center,
                    style: HomeDesignTokens.text(
                      size: 14.5,
                      weight: FontWeight.w600,
                      color: palette.textMuted,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: _handleRefresh,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(
                      s.retry,
                      style: HomeDesignTokens.text(
                        size: 14.5,
                        weight: FontWeight.w800,
                        color: HomeDesignTokens.darkOnGold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HomeDesignTokens.gold,
                      foregroundColor: HomeDesignTokens.darkOnGold,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 12,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AppStrings s,
    HomePalette palette,
  ) {
    return CustomScrollView(
      key: const ValueKey('favorites_empty_state'),
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      slivers: [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFEF4444).withValues(
                        alpha: palette.isDark ? 0.14 : 0.09,
                      ),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.25),
                        width: 1.2,
                      ),
                    ),
                    child: const Icon(
                      Icons.favorite_border_rounded,
                      size: 40,
                      color: Color(0xFFEF4444),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    s.favoritesEmptyTitle,
                    textAlign: TextAlign.center,
                    style: HomeDesignTokens.text(
                      size: 18,
                      weight: FontWeight.w800,
                      color: palette.textPrimary,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.favoritesEmptySubtitle,
                    textAlign: TextAlign.center,
                    style: HomeDesignTokens.text(
                      size: 13.5,
                      weight: FontWeight.w500,
                      color: palette.textMuted,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    key: const ValueKey('favorites_explore_stores_btn'),
                    onPressed: () => context.go(RoutePaths.home),
                    icon: const Icon(Icons.storefront_rounded, size: 19),
                    label: Text(
                      s.exploreStores,
                      style: HomeDesignTokens.text(
                        size: 14.5,
                        weight: FontWeight.w800,
                        color: HomeDesignTokens.darkOnGold,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: HomeDesignTokens.gold,
                      foregroundColor: HomeDesignTokens.darkOnGold,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 26,
                        vertical: 13,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNoSearchResultsState(AppStrings s, HomePalette palette) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.search_off_rounded,
              size: 52,
              color: palette.textMuted.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              s.noResults,
              textAlign: TextAlign.center,
              style: HomeDesignTokens.text(
                size: 16,
                weight: FontWeight.w700,
                color: palette.textPrimary,
              ),
            ),
            const SizedBox(height: 14),
            TextButton.icon(
              onPressed: _clearSearch,
              icon: Icon(
                Icons.close_rounded,
                size: 17,
                color: palette.goldText,
              ),
              label: Text(
                s.clearSearch,
                style: HomeDesignTokens.text(
                  size: 14,
                  weight: FontWeight.w700,
                  color: palette.goldText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

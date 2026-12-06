import 'dart:async';
import 'package:flutter/material.dart';
import 'package:api/api.dart';
import 'package:core/core.dart' show ImageUtils;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/promotions/presentation/promotion_provider.dart';
import 'package:vendor/features/promotions/presentation/widgets/add_promotion_dialog.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/widgets/dashboard_search_bar.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import 'package:vendor/core/utils/error_utils.dart';
import 'widgets/add_offer_dialog.dart';

enum _BannerKindFilter { all, promotions, offers }

/// Presentation metadata for a promotion or offer banner badge, derived strictly
/// from backend `PromotionType` enum values and `Offer` records.
class BannerTypeMeta {
  final String labelAr;
  final String labelEn;
  final Color color;
  final IconData icon;

  const BannerTypeMeta({
    required this.labelAr,
    required this.labelEn,
    required this.color,
    required this.icon,
  });

  String label({required bool isArabic}) => isArabic ? labelAr : labelEn;
}

/// Resolves the localized banner type label, color, and icon for a promotion or
/// offer item returned by the backend.
BannerTypeMeta resolveBannerTypeMeta(dynamic promo) {
  final isOffer = promo is Map && promo['_isOffer'] == true;
  if (isOffer) {
    return const BannerTypeMeta(
      labelAr: 'بانر عرض خصم',
      labelEn: 'Offer Banner',
      color: Color(0xFFEA580C),
      icon: LucideIcons.tag,
    );
  }

  final rawType = ((promo is Map ? promo['type'] : null) ?? 'BANNER')
      .toString()
      .trim()
      .toUpperCase();

  switch (rawType) {
    case 'BANNER':
      return const BannerTypeMeta(
        labelAr: 'بانر ترويجي',
        labelEn: 'Promotion Banner',
        color: AppColors.primary,
        icon: LucideIcons.megaphone,
      );
    case 'VENDOR':
      return const BannerTypeMeta(
        labelAr: 'بانر متجر',
        labelEn: 'Store Banner',
        color: Color(0xFF2563EB),
        icon: LucideIcons.store,
      );
    case 'PRODUCT':
      return const BannerTypeMeta(
        labelAr: 'بانر منتج',
        labelEn: 'Product Banner',
        color: Color(0xFF7C3AED),
        icon: LucideIcons.package,
      );
    case 'EXTERNAL_LINK':
      return const BannerTypeMeta(
        labelAr: 'بانر رابط خارجي',
        labelEn: 'Link Banner',
        color: Color(0xFF0D9488),
        icon: LucideIcons.externalLink,
      );
    case 'POPUP':
      return const BannerTypeMeta(
        labelAr: 'بانر منبثق',
        labelEn: 'Popup Banner',
        color: Color(0xFF4F46E5),
        icon: LucideIcons.sparkles,
      );
    case 'NOTIFICATION':
      return const BannerTypeMeta(
        labelAr: 'إشعار ترويجي',
        labelEn: 'Notification Promo',
        color: Color(0xFFE11D48),
        icon: LucideIcons.bell,
      );
    default:
      return BannerTypeMeta(
        labelAr: rawType,
        labelEn: rawType,
        color: AppColors.primary,
        icon: LucideIcons.megaphone,
      );
  }
}

class PromotionsScreen extends ConsumerStatefulWidget {
  const PromotionsScreen({super.key});

  @override
  ConsumerState<PromotionsScreen> createState() => _PromotionsScreenState();
}

class _PromotionsScreenState extends ConsumerState<PromotionsScreen> {
  Timer? _refreshTimer;
  String? _userRole;
  String? _vendorId;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _BannerKindFilter _kindFilter = _BannerKindFilter.all;

  @override
  void initState() {
    super.initState();
    _loadUserInfo();
    Future.microtask(() {
      if (mounted) {
        ref.read(promotionProvider.notifier).fetchPromotions();
      }
    });
    // Refresh every 30 seconds to catch auto-deactivated promotions
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      if (mounted) {
        ref.read(promotionProvider.notifier).fetchPromotions();
      }
    });
  }

  Future<void> _loadUserInfo() async {
    final role = await ref.read(sharedAuthRepositoryProvider).getUserRole();
    final vId = ref.read(activeVendorProvider);
    if (mounted) {
      setState(() {
        _userRole = role;
        _vendorId = vId;
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    ref.listen<AsyncValue<List<dynamic>>>(promotionProvider, (previous, state) {
      if (state.hasError && !state.isLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, state.error)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    });

    return AppRefreshIndicator(
      onRefresh: () => ref.read(promotionProvider.notifier).fetchPromotions(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.05),
                ),
              ),
              child: Flex(
                direction: isMobile ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment: isMobile
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.center,
                children: [
                  Expanded(
                    flex: isMobile ? 0 : 1,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.promotions,
                          style: TextStyle(
                            fontSize: isMobile ? 24 : 32,
                            fontWeight: FontWeight.w900,
                            color: Theme.of(context).colorScheme.onSurface,
                            letterSpacing: isArabic ? null : -1,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.manageBannersAndOffers,
                          style: TextStyle(
                            fontSize: 14,
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isMobile) const SizedBox(height: 24),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _showAddOfferDialog(context),
                        icon: const Icon(LucideIcons.tag, size: 18),
                        label: Text(l10n.addOffer),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 16 : 24,
                            vertical: isMobile ? 14 : 18,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 8,
                          shadowColor: AppColors.primary.withValues(alpha: 0.4),
                        ),
                      ),
                      ElevatedButton.icon(
                        onPressed: () => _showAddPromotionDialog(context),
                        icon: const Icon(LucideIcons.plus, size: 18),
                        label: Text(l10n.addPromotion),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.onPrimary,
                          padding: EdgeInsets.symmetric(
                            horizontal: isMobile ? 16 : 24,
                            vertical: isMobile ? 14 : 18,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 8,
                          shadowColor: AppColors.primary.withValues(alpha: 0.4),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            DashboardSearchBar(
              controller: _searchController,
              hintText: isArabic
                  ? 'بحث في العروض والبانرات...'
                  : 'Search promotions and banners...',
              onChanged: (val) {
                setState(() {
                  _searchQuery = val.trim().toLowerCase();
                });
              },
              onClear: () {
                setState(() {
                  _searchQuery = '';
                });
              },
            ),
            const SizedBox(height: 16),

            // List Grid
            Consumer(
              builder: (context, ref, child) {
                final state = ref.watch(promotionProvider);
                var allItems = state.value ?? [];
                if ((_userRole == 'VENDOR_MEMBER' || _userRole == 'VENDOR') &&
                    _vendorId != null) {
                  allItems = allItems
                      .where((p) => p['vendorId']?.toString() == _vendorId)
                      .toList();
                }

                final totalCount = allItems.length;
                final promoCount =
                    allItems.where((p) => p['_isOffer'] != true).length;
                final offerCount = totalCount - promoCount;

                var promotions = allItems;
                if (_kindFilter == _BannerKindFilter.promotions) {
                  promotions =
                      promotions.where((p) => p['_isOffer'] != true).toList();
                } else if (_kindFilter == _BannerKindFilter.offers) {
                  promotions =
                      promotions.where((p) => p['_isOffer'] == true).toList();
                }

                if (_searchQuery.isNotEmpty) {
                  promotions = promotions.where((p) {
                    final typeMeta = resolveBannerTypeMeta(p);
                    final title = (p['title'] ?? '').toString().toLowerCase();
                    final titleAr =
                        (p['titleAr'] ?? '').toString().toLowerCase();
                    final desc =
                        (p['description'] ?? '').toString().toLowerCase();
                    final descAr =
                        (p['descriptionAr'] ?? '').toString().toLowerCase();
                    final type = (p['type'] ?? '').toString().toLowerCase();
                    final discount =
                        (p['discountValue'] ?? '').toString().toLowerCase();
                    final product = p['product'] as Map?;
                    final productName =
                        (product?['name'] ?? '').toString().toLowerCase();
                    final productNameAr =
                        (product?['nameAr'] ?? '').toString().toLowerCase();
                    final vendor = p['vendor'] as Map?;
                    final vendorName =
                        (vendor?['storeName'] ?? '').toString().toLowerCase();
                    final vendorNameAr =
                        (vendor?['storeNameAr'] ?? '').toString().toLowerCase();
                    final vertical = p['vertical'] as Map?;
                    final verticalName =
                        (vertical?['name'] ?? '').toString().toLowerCase();
                    final verticalNameAr =
                        (vertical?['nameAr'] ?? '').toString().toLowerCase();
                    final verticalsList = (p['verticals'] is List)
                        ? (p['verticals'] as List).whereType<Map>()
                        : const Iterable<Map>.empty();
                    final matchesAnyVertical = verticalsList.any((v) {
                      final entry = v['vertical'] is Map
                          ? v['vertical'] as Map
                          : v;
                      final nEn = (entry['name'] ?? '').toString().toLowerCase();
                      final nAr =
                          (entry['nameAr'] ?? '').toString().toLowerCase();
                      return nEn.contains(_searchQuery) ||
                          nAr.contains(_searchQuery);
                    });
                    final isHomePlacement = p['showOnHome'] is bool
                        ? p['showOnHome'] == true
                        : (vertical == null && verticalsList.isEmpty);
                    final matchesHome = isHomePlacement &&
                        ('home screen'.contains(_searchQuery) ||
                            'الصفحة الرئيسية'.contains(_searchQuery));
                    return title.contains(_searchQuery) ||
                        titleAr.contains(_searchQuery) ||
                        desc.contains(_searchQuery) ||
                        descAr.contains(_searchQuery) ||
                        type.contains(_searchQuery) ||
                        typeMeta.labelAr.toLowerCase().contains(_searchQuery) ||
                        typeMeta.labelEn.toLowerCase().contains(_searchQuery) ||
                        discount.contains(_searchQuery) ||
                        productName.contains(_searchQuery) ||
                        productNameAr.contains(_searchQuery) ||
                        vendorName.contains(_searchQuery) ||
                        vendorNameAr.contains(_searchQuery) ||
                        verticalName.contains(_searchQuery) ||
                        verticalNameAr.contains(_searchQuery) ||
                        matchesAnyVertical ||
                        matchesHome;
                  }).toList();
                }

                if (state.isLoading && totalCount == 0) {
                  return const SizedBox(
                    height: 400,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }

                if (totalCount == 0) {
                  return _buildEmptyState(context, l10n);
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildKindFilterBar(
                      context,
                      isArabic: isArabic,
                      totalCount: totalCount,
                      promoCount: promoCount,
                      offerCount: offerCount,
                    ),
                    const SizedBox(height: 20),
                    if (promotions.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 48.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.05),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  LucideIcons.searchX,
                                  size: 28,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurface
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                isArabic
                                    ? 'لا توجد عروض أو بانرات تطابق بحثك'
                                    : 'No promotions or banners matching your filter',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 6),
                              TextButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() {
                                    _searchQuery = '';
                                    _kindFilter = _BannerKindFilter.all;
                                  });
                                },
                                child: Text(
                                  isArabic
                                      ? 'إعادة ضبط الفلتر'
                                      : 'Reset filters',
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      _buildResponsiveBannerGrid(context, promotions, l10n),
                  ],
                );
              },
            ),
            const SizedBox(height: 48),
          ],
        ),
      ),
    );
  }

  Widget _buildKindFilterBar(
    BuildContext context, {
    required bool isArabic,
    required int totalCount,
    required int promoCount,
    required int offerCount,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;

    Widget chip({
      required _BannerKindFilter value,
      required String label,
      required int count,
      required IconData icon,
    }) {
      final selected = _kindFilter == value;
      final bg = selected
          ? AppColors.primary
          : (isDark
              ? colorScheme.surfaceContainerHigh
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.6));
      final fg = selected ? AppColors.onPrimary : colorScheme.onSurface;
      return Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () => setState(() => _kindFilter = value),
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected
                    ? AppColors.primary
                    : colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: fg,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.onPrimary.withValues(alpha: 0.14)
                        : colorScheme.onSurface.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: fg,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip(
          value: _BannerKindFilter.all,
          label: isArabic ? 'الكل' : 'All',
          count: totalCount,
          icon: LucideIcons.layoutGrid,
        ),
        chip(
          value: _BannerKindFilter.promotions,
          label: isArabic ? 'بانرات ترويجية' : 'Promotion Banners',
          count: promoCount,
          icon: LucideIcons.megaphone,
        ),
        chip(
          value: _BannerKindFilter.offers,
          label: isArabic ? 'بانرات العروض' : 'Offer Banners',
          count: offerCount,
          icon: LucideIcons.tag,
        ),
      ],
    );
  }

  Widget _buildResponsiveBannerGrid(
    BuildContext context,
    List<dynamic> promotions,
    AppLocalizations l10n,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final columns = maxWidth >= 1240 ? 3 : (maxWidth >= 740 ? 2 : 1);
        final gap = columns == 1 ? 18.0 : 20.0;

        if (columns == 1) {
          return Column(
            children: [
              for (var i = 0; i < promotions.length; i++) ...[
                _buildBannerCardItem(context, promotions[i], l10n),
                if (i < promotions.length - 1) SizedBox(height: gap),
              ],
            ],
          );
        }

        final rowCount = (promotions.length / columns).ceil();
        return Column(
          children: [
            for (var r = 0; r < rowCount; r++) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var c = 0; c < columns; c++) ...[
                    Expanded(
                      child: (r * columns + c) < promotions.length
                          ? _buildBannerCardItem(
                              context,
                              promotions[r * columns + c],
                              l10n,
                            )
                          : const SizedBox.shrink(),
                    ),
                    if (c < columns - 1) SizedBox(width: gap),
                  ],
                ],
              ),
              if (r < rowCount - 1) SizedBox(height: gap),
            ],
          ],
        );
      },
    );
  }

  Widget _buildBannerCardItem(
    BuildContext context,
    dynamic promo,
    AppLocalizations l10n,
  ) {
    final isOffer = promo['_isOffer'] == true;
    final keyId = '${isOffer ? 'offer' : 'promo'}_${promo['id'] ?? promo['_id'] ?? promo.hashCode}';
    return _PromotionBannerCard(
      key: ValueKey(keyId),
      promo: promo,
      l10n: l10n,
      formatImageUrl: _formatImageUrl,
      onEdit: () => isOffer
          ? _showAddOfferDialog(context, offer: promo)
          : _showAddPromotionDialog(context, promotion: promo),
      onDelete: () => _confirmDelete(context, promo, l10n),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppLocalizations l10n) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 60),
          Container(
            padding: const EdgeInsets.all(40),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.05),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              LucideIcons.megaphone,
              size: 80,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 32),
          Text(
            l10n.noPromotionsFound,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          Text(
            l10n.startCreatingBanners,
            style: TextStyle(
              fontSize: 16,
              color: Theme.of(context).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  void _showAddPromotionDialog(
    BuildContext context, {
    dynamic promotion,
  }) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddPromotionDialog(promotion: promotion),
    );

    if (result != null && context.mounted) {
      bool success = false;
      try {
        String? id;

        if (promotion != null) {
          final dto = UpdatePromotionDto((b) {
            if (result['title'] != null && result['title'].toString().isNotEmpty) b.title = result['title'];
            if (result['titleAr'] != null && result['titleAr'].toString().isNotEmpty) b.titleAr = result['titleAr'];
            if (result['description'] != null) b.description = result['description'];
            if (result['descriptionAr'] != null) b.descriptionAr = result['descriptionAr'];
            if (result['type'] != null) {
               switch (result['type']) {
                 case 'BANNER': b.type = UpdatePromotionDtoTypeEnum.BANNER; break;
                 case 'VENDOR': b.type = UpdatePromotionDtoTypeEnum.VENDOR; break;
                 case 'PRODUCT': b.type = UpdatePromotionDtoTypeEnum.PRODUCT; break;
                 case 'EXTERNAL_LINK': b.type = UpdatePromotionDtoTypeEnum.EXTERNAL_LINK; break;
               }
            }
            if (result['vendorId'] != null) b.vendorId = result['vendorId'];
            if (result['productId'] != null) b.productId = result['productId'];
            if (result['externalUrl'] != null) b.externalUrl = result['externalUrl'];
            if (result['isActive'] != null) b.isActive = result['isActive'];
            if (result['sortOrder'] != null) b.sortOrder = result['sortOrder'];
            if (result['startDate'] != null) b.startDate = DateTime.parse(result['startDate']);
            if (result['endDate'] != null) b.endDate = DateTime.parse(result['endDate']);
          });
          final promoId = (promotion['id'] ?? promotion['_id']).toString();
          final responseData = await ref
              .read(adminVendorsRepositoryProvider)
              .updatePromotion(promoId, dto);
          success = responseData != null;
          id = promoId;
        } else {
          final dataToSubmit = Map<String, dynamic>.from(result);
          dataToSubmit.remove('imageFile');
          dataToSubmit.removeWhere((key, value) => value == null || value == '');
          final responseData = await ref.read(adminVendorsRepositoryProvider).createPromotion(dataToSubmit);
          id = responseData is Map ? (responseData['id'] ?? responseData['_id'] ?? responseData['data']?['id'] ?? responseData['data']?['_id'] ?? responseData['promotion']?['id'] ?? responseData['promotion']?['_id'])?.toString() : responseData?.toString();
          if (id == null || id.isEmpty) {
            throw Exception('promotion.error.banner_upload_failed');
          }
          success = true;
        }

        if (success && id.isNotEmpty && result['imageFile'] != null) {
          final imageFile = result['imageFile'] as XFile;
          final bytes = await imageFile.readAsBytes();
          final multipartFile = dio.MultipartFile.fromBytes(
            bytes,
            filename: imageFile.name,
          );
          await ref
              .read(adminVendorsRepositoryProvider)
              .uploadPromotionImage(id, multipartFile);
        }

        if (success && context.mounted) {
          final message = promotion != null
              ? ErrorUtils.translate(context, 'common.success.resource_updated')
              : ErrorUtils.translate(
                  context,
                  'common.success.resource_created',
                );

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(message),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          final errorMessage = ErrorUtils.translate(context, e);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(errorMessage),
              backgroundColor: AppColors.error,
            ),
          );
        }
      } finally {
        if (success && mounted) {
          await ref.read(promotionProvider.notifier).fetchPromotions();
        }
      }
    }
  }

  void _showAddOfferDialog(BuildContext context, {dynamic offer}) async {
    final l10n = AppLocalizations.of(context)!;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddOfferDialog(
        offer: offer,
        userRole: _userRole,
        vendorId: _vendorId,
      ),
    );

    if (result != null && context.mounted) {
      bool offerSaved = false;
      try {
        final rawVerticalIds = result['verticalIds'];
        final verticalIds = rawVerticalIds is List
            ? rawVerticalIds
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : <String>[];
        final showOnHome = result['showOnHome'] is bool
            ? result['showOnHome'] as bool
            : verticalIds.isEmpty;

        if (offer != null) {
          final offerId = (offer['id'] ?? offer['_id']).toString();
          await ref.read(adminOffersRepositoryProvider).offersUpdate(
            id: offerId,
            updateOfferDto: UpdateOfferDto((b) {
              b.variantId = result['variantId'];
              b.showOnHome = showOnHome;
              b.verticalIds.replace(verticalIds);
              b.originalPrice = result['originalPrice'];
              b.offerPrice = result['offerPrice'];
              b.sortOrder = result['sortOrder'];
              b.isActive = result['isActive'];
              b.startDate = result['startDate'] != null
                  ? DateTime.parse(result['startDate'])
                  : null;
              b.endDate = result['endDate'] != null
                  ? DateTime.parse(result['endDate'])
                  : null;
            }),
          );
          offerSaved = true;
        } else {
          await ref.read(adminOffersRepositoryProvider).createOffer(
            CreateOfferDto((b) {
              b.productId = result['productId'] ?? '';
              b.variantId = result['variantId'];
              b.vendorId = result['vendorId'] ?? '';
              b.showOnHome = showOnHome;
              b.verticalIds.replace(verticalIds);
              b.originalPrice = result['originalPrice'] ?? 0;
              b.offerPrice = result['offerPrice'] ?? 0;
              b.sortOrder = result['sortOrder'] ?? 0;
              b.startDate = result['startDate'] != null
                  ? DateTime.parse(result['startDate'])
                  : null;
              b.endDate = result['endDate'] != null
                  ? DateTime.parse(result['endDate'])
                  : null;
            }),
          );
          offerSaved = true;
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                offer != null ? l10n.offerUpdated : l10n.offerCreated,
              ),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
                  ).showSnackBar(SnackBar(content: Text(ErrorUtils.translate(context, e))));
        }
      } finally {
        if (offerSaved && mounted) {
          await ref.read(promotionProvider.notifier).fetchPromotions();
        }
      }
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    dynamic item,
    AppLocalizations l10n,
  ) async {
    final isOffer = item['_isOffer'] == true;
    final confirmed = await AppConfirmDialog.show(
      context,
      title: isOffer ? l10n.deleteOffer : l10n.deletePromotion,
      message: isOffer
          ? l10n.deleteOfferConfirm
          : l10n.deletePromotionConfirm(item['title'] ?? ''),
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      icon: LucideIcons.trash2,
      confirmIcon: LucideIcons.trash2,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;
    try {
      if (isOffer) {
        await ref
            .read(adminOffersRepositoryProvider)
            .offersRemove(id: item['id'] ?? item['_id']);
      } else {
        await ref
            .read(adminVendorsRepositoryProvider)
            .deletePromotion(item['id'] ?? item['_id']);
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isOffer ? l10n.offerDeleted : l10n.deletePromotion,
            ),
            backgroundColor: AppColors.success,
          ),
        );
        ref.read(promotionProvider.notifier).fetchPromotions();
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  String _formatImageUrl(String? url) => ImageUtils.formatImageUrl(url);
}

class _PromotionBannerCard extends StatefulWidget {
  final dynamic promo;
  final AppLocalizations l10n;
  final String Function(String?) formatImageUrl;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _PromotionBannerCard({
    super.key,
    required this.promo,
    required this.l10n,
    required this.formatImageUrl,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_PromotionBannerCard> createState() => _PromotionBannerCardState();
}

class _PromotionBannerCardState extends State<_PromotionBannerCard> {
  static const double _defaultAspectRatio = 16 / 9;
  static const double _minAspectRatio = 1.45;
  static const double _maxAspectRatio = 2.8;

  double _aspectRatio = _defaultAspectRatio;

  String? _resolveRawImageUrl() {
    final promo = widget.promo;
    final isOffer = promo['_isOffer'] == true;
    if (isOffer) {
      final variant = promo['variant'] as Map?;
      final product = promo['product'] as Map?;
      final variantImg = variant?['imageUrl']?.toString().trim() ?? '';
      if (variantImg.isNotEmpty) return variantImg;
      final productImg = product?['imageUrl']?.toString().trim() ?? '';
      return productImg.isNotEmpty ? productImg : null;
    }
    final promoImg = promo['imageUrl']?.toString().trim() ?? '';
    return promoImg.isNotEmpty ? promoImg : null;
  }

  @override
  void initState() {
    super.initState();
    _syncCachedAspectRatio();
  }

  @override
  void didUpdateWidget(covariant _PromotionBannerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.promo != widget.promo) {
      _syncCachedAspectRatio();
    }
  }

  void _syncCachedAspectRatio() {
    final raw = _resolveRawImageUrl();
    if (raw == null || raw.isEmpty) {
      _aspectRatio = _defaultAspectRatio;
      return;
    }
    final formatted = widget.formatImageUrl(raw);
    final cached = SmartBannerImage.cachedAspectRatio(
      SmartBannerImage.networkMediaKey(formatted),
    );
    _aspectRatio = (cached ?? _defaultAspectRatio).clamp(
      _minAspectRatio,
      _maxAspectRatio,
    );
  }

  String _formatPrice(dynamic raw) {
    if (raw == null) return '';
    final parsed = num.tryParse(raw.toString());
    if (parsed == null) return raw.toString();
    if (parsed == parsed.truncateToDouble()) {
      return parsed.toInt().toString();
    }
    return parsed.toStringAsFixed(2);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    final promo = widget.promo;
    final bool isOffer = promo['_isOffer'] == true;
    final bool isActive = promo['isActive'] ?? true;
    final typeMeta = resolveBannerTypeMeta(promo);
    final typeLabel = typeMeta.label(isArabic: isArabic);

    final product = promo['product'] as Map?;
    final variant = promo['variant'] as Map?;
    final vendor = promo['vendor'] as Map?;
    final vertical = promo['vertical'] as Map?;
    final List<({String label, bool isHome})> placements = [];
    final seenVerticalIds = <String>{};
    final List<Map> resolvedVerticals = [];

    if (promo['verticals'] is List) {
      for (final item in (promo['verticals'] as List)) {
        if (item is Map) {
          final vMap = item['vertical'] is Map ? item['vertical'] as Map : item;
          final id = vMap['id']?.toString().trim() ?? '';
          if (id.isNotEmpty && seenVerticalIds.add(id)) {
            resolvedVerticals.add(vMap);
          }
        }
      }
    }
    if (resolvedVerticals.isEmpty && vertical != null) {
      resolvedVerticals.add(vertical);
    }

    final bool showOnHome = isOffer
        ? (promo['showOnHome'] is bool
            ? promo['showOnHome'] as bool
            : resolvedVerticals.isEmpty)
        : resolvedVerticals.isEmpty;

    if (showOnHome) {
      placements.add((
        label: isArabic ? 'الصفحة الرئيسية' : 'Home Screen',
        isHome: true,
      ));
    }
    for (final vMap in resolvedVerticals) {
      final vLabel = (isArabic
              ? (vMap['nameAr'] ?? vMap['name'] ?? '')
              : (vMap['name'] ?? vMap['nameAr'] ?? ''))
          .toString()
          .trim();
      if (vLabel.isNotEmpty) {
        placements.add((label: vLabel, isHome: false));
      }
    }
    if (placements.isEmpty) {
      placements.add((
        label: isArabic ? 'الصفحة الرئيسية' : 'Home Screen',
        isHome: true,
      ));
    }

    final variantName = (isArabic
            ? (variant?['nameAr'] ?? variant?['name'])
            : (variant?['name'] ?? variant?['nameAr']))
        ?.toString()
        .trim();

    final rawTitle = isOffer
        ? (isArabic
            ? (product?['nameAr'] ?? product?['name'] ?? '')
            : (product?['name'] ?? product?['nameAr'] ?? ''))
        : (isArabic
            ? ((promo['titleAr']?.toString().trim().isNotEmpty ?? false)
                ? promo['titleAr']
                : (promo['title'] ?? ''))
            : ((promo['title']?.toString().trim().isNotEmpty ?? false)
                ? promo['title']
                : (promo['titleAr'] ?? '')));
    final title = rawTitle.toString().trim();

    final rawDescription = isArabic
        ? ((promo['descriptionAr']?.toString().trim().isNotEmpty ?? false)
            ? promo['descriptionAr']
            : (promo['description'] ?? ''))
        : ((promo['description']?.toString().trim().isNotEmpty ?? false)
            ? promo['description']
            : (promo['descriptionAr'] ?? ''));
    final description = rawDescription.toString().trim();

    final vendorName = (isArabic
            ? (vendor?['storeNameAr'] ?? vendor?['storeName'])
            : (vendor?['storeName'] ?? vendor?['storeNameAr']))
        ?.toString()
        .trim();

    final offerPriceNum = num.tryParse(promo['offerPrice']?.toString() ?? '');
    final originalPriceNum =
        num.tryParse(promo['originalPrice']?.toString() ?? '');
    final int? discountPercent = (offerPriceNum != null &&
            originalPriceNum != null &&
            originalPriceNum > 0 &&
            offerPriceNum < originalPriceNum)
        ? (((originalPriceNum - offerPriceNum) / originalPriceNum) * 100)
            .round()
        : null;

    final rawImageUrl = _resolveRawImageUrl();
    final formattedImageUrl =
        rawImageUrl != null ? widget.formatImageUrl(rawImageUrl) : null;

    final typeForeground =
        ThemeData.estimateBrightnessForColor(typeMeta.color) == Brightness.light
            ? const Color(0xFF111827)
            : Colors.white;

    final cardBackground =
        isDark ? colorScheme.surfaceContainerLow : colorScheme.surface;
    final borderColor = colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.35 : 0.6,
    );
    final hairlineDividerColor = colorScheme.outlineVariant.withValues(
      alpha: isDark ? 0.28 : 0.45,
    );
    final promoKeySuffix = promo['id'] ?? promo['_id'] ?? promo.hashCode;

    final hasPriceRow = (isOffer ||
            (promo['type']?.toString().toUpperCase() == 'PRODUCT')) &&
        (promo['offerPrice'] != null || promo['originalPrice'] != null);

    return Container(
      decoration: BoxDecoration(
        color: cardBackground,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Header Bar: Banner Type + Active/Inactive Status (never covers artwork)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: hairlineDividerColor)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Container(
                    key: ValueKey('banner_type_badge_$promoKeySuffix'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: typeMeta.color,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          typeMeta.icon,
                          size: 13,
                          color: typeForeground,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: typeForeground,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  key: ValueKey('banner_status_badge_$promoKeySuffix'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: (isActive
                            ? const Color(0xFF16A34A)
                            : const Color(0xFFDC2626))
                        .withValues(alpha: isDark ? 0.2 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: (isActive
                              ? const Color(0xFF16A34A)
                              : const Color(0xFFDC2626))
                          .withValues(alpha: isDark ? 0.5 : 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: isActive
                              ? (isDark
                                  ? const Color(0xFF4ADE80)
                                  : const Color(0xFF15803D))
                              : (isDark
                                  ? const Color(0xFFF87171)
                                  : const Color(0xFFB91C1C)),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isActive
                            ? (isArabic ? 'نشط' : 'Active')
                            : (isArabic ? 'غير نشط' : 'Inactive'),
                        style: TextStyle(
                          color: isActive
                              ? (isDark
                                  ? const Color(0xFF4ADE80)
                                  : const Color(0xFF15803D))
                              : (isDark
                                  ? const Color(0xFFF87171)
                                  : const Color(0xFFB91C1C)),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Middle: 100% unobstructed banner artwork (trimmed of any black bars)
          AspectRatio(
            key: ValueKey('banner_image_frame_$promoKeySuffix'),
            aspectRatio: _aspectRatio,
            child: formattedImageUrl != null && formattedImageUrl.isNotEmpty
                ? SmartBannerImage.network(
                    imageUrl: formattedImageUrl,
                    fit: BoxFit.contain,
                    showBlurredBackdrop: true,
                    onAspectRatioResolved: (resolvedRatio) {
                      final clamped = resolvedRatio.clamp(
                        _minAspectRatio,
                        _maxAspectRatio,
                      );
                      if ((clamped - _aspectRatio).abs() > 0.03 && mounted) {
                        setState(() => _aspectRatio = clamped);
                      }
                    },
                    placeholder: _buildImageFallback(
                      context,
                      typeMeta: typeMeta,
                      isDark: isDark,
                      showIcon: false,
                    ),
                    errorWidget: _buildImageFallback(
                      context,
                      typeMeta: typeMeta,
                      isDark: isDark,
                      showIcon: true,
                    ),
                  )
                : _buildImageFallback(
                    context,
                    typeMeta: typeMeta,
                    isDark: isDark,
                    showIcon: true,
                  ),
          ),

          // Bottom: Clean metadata & actions panel
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: hairlineDividerColor),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          ...placements
                              .take(placements.length > 4 ? 3 : placements.length)
                              .map(
                                (p) => _buildMetaChip(
                                  context,
                                  icon: p.isHome
                                      ? LucideIcons.house
                                      : LucideIcons.layoutGrid,
                                  label: p.label,
                                  tint: p.isHome
                                      ? const Color(0xFF0D9488)
                                      : const Color(0xFF4F46E5),
                                  isDark: isDark,
                                ),
                              ),
                          if (placements.length > 4)
                            Tooltip(
                              message: placements
                                  .skip(3)
                                  .map((p) => p.label)
                                  .join(' • '),
                              child: _buildMetaChip(
                                context,
                                icon: LucideIcons.plus,
                                label: '+${placements.length - 3}',
                                tint: const Color(0xFF4F46E5),
                                isDark: isDark,
                              ),
                            ),
                          if (isOffer &&
                              variantName != null &&
                              variantName.isNotEmpty)
                            _buildMetaChip(
                              context,
                              icon: LucideIcons.layers,
                              label: variantName,
                              tint: const Color(0xFF7C3AED),
                              isDark: isDark,
                            ),
                          if (discountPercent != null && discountPercent > 0)
                            _buildMetaChip(
                              context,
                              icon: LucideIcons.percent,
                              label: isArabic
                                  ? 'خصم $discountPercent%'
                                  : '$discountPercent% OFF',
                              tint: const Color(0xFFEA580C),
                              isDark: isDark,
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _buildCardActionButton(
                          context,
                          icon: LucideIcons.pencil,
                          tooltip: isOffer
                              ? widget.l10n.editOffer
                              : widget.l10n.editPromotion,
                          color: colorScheme.onSurface,
                          onTap: widget.onEdit,
                        ),
                        const SizedBox(width: 8),
                        _buildCardActionButton(
                          context,
                          icon: LucideIcons.trash2,
                          tooltip: widget.l10n.delete,
                          color: AppColors.error,
                          onTap: widget.onDelete,
                        ),
                      ],
                    ),
                  ],
                ),
                if (title.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      height: 1.3,
                    ),
                  ),
                ],
                if (vendorName != null && vendorName.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Icon(
                        LucideIcons.store,
                        size: 13.5,
                        color: colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          vendorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (description.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
                if (hasPriceRow) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (promo['offerPrice'] != null)
                        Text(
                          '${_formatPrice(promo['offerPrice'])} ${isArabic ? 'ج.م' : 'EGP'}',
                          style: TextStyle(
                            color: isDark
                                ? AppColors.primary
                                : const Color(0xFFB45309),
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      if (promo['originalPrice'] != null)
                        Text(
                          '${_formatPrice(promo['originalPrice'])} ${isArabic ? 'ج.م' : 'EGP'}',
                          style: TextStyle(
                            color: colorScheme.onSurfaceVariant,
                            decoration: TextDecoration.lineThrough,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageFallback(
    BuildContext context, {
    required BannerTypeMeta typeMeta,
    required bool isDark,
    required bool showIcon,
  }) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            typeMeta.color.withValues(alpha: isDark ? 0.2 : 0.12),
            Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: isDark ? 0.5 : 0.65),
          ],
        ),
      ),
      child: showIcon
          ? Center(
              child: Icon(
                typeMeta.icon,
                color: typeMeta.color,
                size: 40,
              ),
            )
          : const SizedBox.shrink(),
    );
  }

  Widget _buildMetaChip(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color tint,
    required bool isDark,
  }) {
    final bgColor = tint.withValues(alpha: isDark ? 0.18 : 0.1);
    final fgColor = isDark ? Color.lerp(tint, Colors.white, 0.45)! : tint;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: tint.withValues(alpha: isDark ? 0.35 : 0.22),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12.5, color: fgColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: fgColor,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                height: 1.15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardActionButton(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final colorScheme = theme.colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: isDark
            ? colorScheme.surfaceContainerHigh
            : colorScheme.surfaceContainerHighest.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(
                  alpha: isDark ? 0.35 : 0.55,
                ),
              ),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
        ),
      ),
    );
  }
}



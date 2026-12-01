import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/features/vendors/presentation/vendor_menu_products_screen.dart';
import 'package:vendor/features/vendors/presentation/widgets/merchant_design_system.dart';
import 'package:vendor/features/wallet/presentation/vendor_finance_statistics_screen.dart';
import 'package:vendor/features/wallet/presentation/vendor_product_sales_screen.dart';

/// Unified 2-Tab Reports & Analytics screen (`الإحصائيات المالية | المنتجات المباعة`)
/// embedding the real Most Ordered Product highlight card directly inside the
/// Financial Statistics tab.
class VendorReportsScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;
  final String? vendorLogo;
  final String? vendorType;
  final bool isAdmin;
  final int initialTab; // 0 = financial stats, 1 = sold products

  const VendorReportsScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    this.vendorLogo,
    this.vendorType,
    this.isAdmin = false,
    this.initialTab = 0,
  });

  @override
  ConsumerState<VendorReportsScreen> createState() =>
      _VendorReportsScreenState();
}

class _VendorReportsScreenState extends ConsumerState<VendorReportsScreen> {
  late int _selectedTab;
  final ValueNotifier<int> _financeExportTrigger = ValueNotifier<int>(0);
  final ValueNotifier<int> _salesExportTrigger = ValueNotifier<int>(0);
  late Future<dynamic> _mostOrderedFuture;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
    _mostOrderedFuture = ref
        .read(vendorStatisticsRepositoryProvider)
        .getMostOrderedProduct(widget.vendorId);
  }

  Future<void> _refreshMostOrdered() async {
    final next = ref
        .read(vendorStatisticsRepositoryProvider)
        .getMostOrderedProduct(widget.vendorId);
    setState(() => _mostOrderedFuture = next);
    await next.then<void>((_) {}, onError: (_) {});
  }

  @override
  void dispose() {
    _financeExportTrigger.dispose();
    _salesExportTrigger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: MerchantColors.canvas(context),
      appBar: MerchantSubScreenAppBar(
        title: isAr ? 'التقارير والإحصائيات' : 'Reports & Analytics',
        subtitle: widget.vendorName,
        vendorLogo: widget.vendorLogo,
        trailing: Tooltip(
          message: isAr ? 'تصدير PDF / CSV' : 'Export PDF / CSV',
          child: MerchantPressable(
            onTap: () {
              if (_selectedTab == 0) {
                _financeExportTrigger.value++;
              } else {
                _salesExportTrigger.value++;
              }
            },
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: isDark ? MerchantColors.navy800 : MerchantColors.slate100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: MerchantColors.hairlineBorder(context),
                ),
              ),
              child: const Icon(LucideIcons.download, size: 17),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: MerchantSegmentedTabs(
              goldActiveStyle: true,
              selectedIndex: _selectedTab,
              onChanged: (idx) => setState(() => _selectedTab = idx),
              tabs: [
                MerchantSegmentedTabItem(
                  label: isAr ? 'الإحصائيات المالية' : 'Financial Stats',
                  icon: LucideIcons.barChart3,
                ),
                MerchantSegmentedTabItem(
                  label: isAr ? 'المنتجات المباعة' : 'Sold Products',
                  icon: LucideIcons.shoppingBag,
                ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                VendorFinanceStatisticsScreen(
                  vendorId: widget.vendorId,
                  embedded: true,
                  exportTrigger: _financeExportTrigger,
                  onRefresh: _refreshMostOrdered,
                  topBanner: _buildMostOrderedBanner(context, isAr),
                ),
                VendorProductSalesScreen(
                  vendorId: widget.vendorId,
                  vendorName: widget.vendorName,
                  embedded: true,
                  exportTrigger: _salesExportTrigger,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMostOrderedBanner(BuildContext context, bool isAr) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return FutureBuilder<dynamic>(
      future: _mostOrderedFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done ||
            snapshot.hasError) {
          return const SizedBox.shrink();
        }
        final data = snapshot.data;
        if (data is! Map) return const SizedBox.shrink();
        final nameEn = (data['productName'] ?? '').toString().trim();
        final nameAr = (data['productNameAr'] ?? '').toString().trim();
        final displayName = isAr
            ? (nameAr.isNotEmpty ? nameAr : nameEn)
            : (nameEn.isNotEmpty ? nameEn : nameAr);
        if (displayName.isEmpty) return const SizedBox.shrink();

        final totalOrders =
            int.tryParse(data['totalOrders']?.toString() ?? '0') ?? 0;
        final imageUrl = ImageUtils.formatImageUrl(data['image']?.toString());

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                MerchantColors.indigo.withValues(alpha: isDark ? 0.24 : 0.12),
                MerchantColors.brand400.withValues(alpha: isDark ? 0.18 : 0.14),
              ],
            ),
            border: Border.all(
              color: MerchantColors.brand400.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              if (imageUrl.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.network(
                    imageUrl,
                    width: 46,
                    height: 46,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _fallbackTrendIcon(),
                  ),
                )
              else
                _fallbackTrendIcon(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.trendingUp,
                          size: 13,
                          color: MerchantColors.brand400,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          isAr ? 'المنتج الأكثر طلباً' : 'Most Ordered Product',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: MerchantColors.brand500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isAr ? '$totalOrders طلب' : '$totalOrders orders',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: MerchantColors.tabularNums,
                        color: MerchantColors.mutedText(context),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              MerchantPressable(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => VendorMenuProductsScreen(
                        vendorId: widget.vendorId,
                        vendorName: widget.vendorName,
                        vendorLogo: widget.vendorLogo,
                        vendorType: widget.vendorType,
                        isAdmin: widget.isAdmin,
                        initialTab: 0,
                      ),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: MerchantColors.brand400,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Text(
                    isAr ? 'المنتجات' : 'Products',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: MerchantColors.navy950,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _fallbackTrendIcon() {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: MerchantColors.brand400.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(
        LucideIcons.trendingUp,
        size: 20,
        color: MerchantColors.brand400,
      ),
    );
  }
}

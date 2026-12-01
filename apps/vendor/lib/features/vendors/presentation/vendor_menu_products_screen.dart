import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:vendor/features/vendors/presentation/menu_categories_screen.dart';
import 'package:vendor/features/vendors/presentation/products_screen.dart';
import 'package:vendor/features/vendors/presentation/widgets/merchant_design_system.dart';

/// Unified 2-Tab Menu & Products screen (`المنتجات | تصنيفات المنيو`)
/// consolidating the merchant's catalog management under one sleek header.
class VendorMenuProductsScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;
  final String? vendorLogo;
  final String? vendorType;
  final bool isAdmin;
  final int initialTab; // 0 = products, 1 = categories

  const VendorMenuProductsScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    this.vendorLogo,
    this.vendorType,
    this.isAdmin = false,
    this.initialTab = 0,
  });

  @override
  ConsumerState<VendorMenuProductsScreen> createState() =>
      _VendorMenuProductsScreenState();
}

class _VendorMenuProductsScreenState
    extends ConsumerState<VendorMenuProductsScreen> {
  late int _selectedTab;
  final ValueNotifier<int> _addProductTrigger = ValueNotifier<int>(0);
  final ValueNotifier<int> _addCategoryTrigger = ValueNotifier<int>(0);
  final ValueNotifier<int> _categoriesVersion = ValueNotifier<int>(0);
  int? _productsCount;
  int? _categoriesCount;

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab.clamp(0, 1);
  }

  @override
  void dispose() {
    _addProductTrigger.dispose();
    _addCategoryTrigger.dispose();
    _categoriesVersion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isProducts = _selectedTab == 0;

    final subtitleCount = isProducts
        ? (_productsCount != null
            ? (isAr ? '$_productsCount عنصر' : '$_productsCount items')
            : null)
        : (_categoriesCount != null
            ? (isAr ? '$_categoriesCount تصنيف' : '$_categoriesCount categories')
            : null);
    final subtitle = subtitleCount != null
        ? '${widget.vendorName} • $subtitleCount'
        : widget.vendorName;

    return Scaffold(
      backgroundColor: MerchantColors.canvas(context),
      appBar: MerchantSubScreenAppBar(
        title: isProducts
            ? (isAr ? 'المنتجات' : 'Products')
            : (isAr ? 'تصنيفات المنيو' : 'Menu Categories'),
        subtitle: subtitle,
        vendorLogo: widget.vendorLogo,
        trailing: MerchantPrimaryGradientButton(
          fullWidth: false,
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          icon: LucideIcons.plus,
          label: isProducts
              ? (isAr ? 'إضافة منتج' : 'Add Product')
              : (isAr ? 'إضافة تصنيف' : 'Add Category'),
          onPressed: () {
            if (isProducts) {
              _addProductTrigger.value++;
            } else {
              _addCategoryTrigger.value++;
            }
          },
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
                  label: isAr ? 'المنتجات' : 'Products',
                  icon: LucideIcons.package,
                  count: _productsCount,
                ),
                MerchantSegmentedTabItem(
                  label: isAr ? 'تصنيفات المنيو' : 'Menu Categories',
                  icon: LucideIcons.layers,
                  count: _categoriesCount,
                ),
              ],
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _selectedTab,
              children: [
                ProductsScreen(
                  vendorId: widget.vendorId,
                  vendorName: widget.vendorName,
                  vendorType: widget.vendorType,
                  isAdmin: widget.isAdmin,
                  embedded: true,
                  addTrigger: _addProductTrigger,
                  categoriesVersion: _categoriesVersion,
                  onCountChanged: (count) {
                    if (mounted && _productsCount != count) {
                      setState(() => _productsCount = count);
                    }
                  },
                ),
                MenuCategoriesScreen(
                  vendorId: widget.vendorId,
                  vendorName: widget.vendorName,
                  isAdmin: widget.isAdmin,
                  embedded: true,
                  addTrigger: _addCategoryTrigger,
                  onCategoriesMutated: () => _categoriesVersion.value++,
                  onCountChanged: (count) {
                    if (mounted && _categoriesCount != count) {
                      setState(() => _categoriesCount = count);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

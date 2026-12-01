import 'package:flutter/material.dart';
import 'package:api/api.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/features/vendors/presentation/widgets/add_product_dialog.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:image_picker/image_picker.dart';
import 'package:dio/dio.dart' as dio;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:core/core.dart';
import 'package:vendor/core/widgets/dashboard_search_bar.dart';
import 'package:data/data.dart';
import 'package:built_value/json_object.dart';
import 'package:vendor/features/vendors/presentation/vendor_provider.dart';

class ProductsScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;
  final String? vendorType;
  final bool isAdmin;
  final bool embedded;
  final ValueNotifier<int>? addTrigger;
  final ValueNotifier<int>? categoriesVersion;
  final ValueChanged<int>? onCountChanged;

  const ProductsScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    this.vendorType,
    this.isAdmin = false,
    this.embedded = false,
    this.addTrigger,
    this.categoriesVersion,
    this.onCountChanged,
  });

  @override
  ConsumerState<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends ConsumerState<ProductsScreen> {
  List<dynamic> _products = [];
  List<dynamic> _categories = [];
  bool _isLoading = true;
  int _total = 0;
  String? _selectedCategoryId; // null = ALL
  String _stockFilter = 'ALL'; // ALL | IN | OUT
  final Set<String> _togglingProductIds = {};
  final TextEditingController _searchController = TextEditingController();

  String? get _activeSearch {
    final trimmed = _searchController.text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  void _onExternalAdd() {
    if (mounted) {
      _showAddProductDialog();
    }
  }

  void _onCategoriesUpdated() {
    if (mounted) {
      _fetchCategories();
    }
  }

  void _syncParentVendors() {
    if (ref.read(vendorProvider).hasValue) {
      ref.read(vendorProvider.notifier).fetchVendors();
    }
  }

  @override
  void dispose() {
    widget.addTrigger?.removeListener(_onExternalAdd);
    widget.categoriesVersion?.removeListener(_onCategoriesUpdated);
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    widget.addTrigger?.addListener(_onExternalAdd);
    widget.categoriesVersion?.addListener(_onCategoriesUpdated);
    _fetchCategories();
    _fetchProducts();
  }

  @override
  void didUpdateWidget(covariant ProductsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.addTrigger != widget.addTrigger) {
      oldWidget.addTrigger?.removeListener(_onExternalAdd);
      widget.addTrigger?.addListener(_onExternalAdd);
    }
    if (oldWidget.categoriesVersion != widget.categoriesVersion) {
      oldWidget.categoriesVersion?.removeListener(_onCategoriesUpdated);
      widget.categoriesVersion?.addListener(_onCategoriesUpdated);
    }
  }

  Future<void> _fetchCategories() async {
    try {
      final raw = await ref
          .read(adminVendorsRepositoryProvider)
          .getMenuCategories(widget.vendorId);
      final list = raw is List
          ? raw
          : (raw is Map && raw['data'] is List
              ? raw['data'] as List
              : const <dynamic>[]);
      if (mounted) {
        final validIds = list
            .whereType<Map>()
            .map((c) => c['id']?.toString())
            .whereType<String>()
            .toSet();
        setState(() {
          _categories = list;
          if (_selectedCategoryId != null &&
              !validIds.contains(_selectedCategoryId)) {
            _selectedCategoryId = null;
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchProducts({String? search, bool silent = false}) async {
    if (!silent || _products.isEmpty) {
      setState(() => _isLoading = true);
    }
    try {
      final result = await ref
          .read(adminVendorsRepositoryProvider)
          .getProducts(widget.vendorId, search: search);
      if (mounted) {
        final list = result['products'] ?? result['items'] ?? [];
        final total = (result['total'] as num?)?.toInt() ??
            (list is List ? list.length : 0);
        setState(() {
          _products = list is List ? list : [];
          _total = total;
          _isLoading = false;
        });
        widget.onCountChanged?.call(_total);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _toggleProductActive(dynamic product, bool nextActive) async {
    final productId = product['id']?.toString();
    if (productId == null || productId.isEmpty) return;
    if (_togglingProductIds.contains(productId)) return;

    setState(() {
      _togglingProductIds.add(productId);
      product['isActive'] = nextActive;
    });
    try {
      final dto = UpdateProductDto((b) => b..isActive = nextActive);
      if (widget.isAdmin) {
        await ref
            .read(adminVendorsRepositoryProvider)
            .updateProduct(widget.vendorId, productId, dto);
      } else {
        await ref
            .read(vendorCatalogRepositoryProvider)
            .updateProduct(widget.vendorId, productId, dto);
      }
    } catch (e) {
      if (mounted) {
        setState(() => product['isActive'] = !nextActive);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _togglingProductIds.remove(productId));
      }
    }
  }

  List<dynamic> get _visibleProducts {
    return _products.where((p) {
      if (p is! Map) return false;
      if (_selectedCategoryId != null && _selectedCategoryId!.isNotEmpty) {
        final catId = (p['categoryId'] ?? p['category']?['id'])?.toString();
        if (catId != _selectedCategoryId) return false;
      }
      if (_stockFilter != 'ALL') {
        final tracksStock = p['tracksStock'] == true;
        final stock = int.tryParse(p['stock']?.toString() ?? '0') ?? 0;
        final isOut = tracksStock && stock <= 0;
        if (_stockFilter == 'OUT' && !isOut) return false;
        if (_stockFilter == 'IN' && isOut) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visible = _visibleProducts;

    final innerContent = Padding(
      padding: EdgeInsets.fromLTRB(
        isMobile ? 16 : 24,
        widget.embedded ? 10 : (isMobile ? 16 : 24),
        isMobile ? 16 : 24,
        isMobile ? 16 : 24,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embedded) ...[
            // Header
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: Icon(
                    isAr ? LucideIcons.arrowRight : LucideIcons.arrowLeft,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.05),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppLocalizations.of(context)!.products,
                        style: TextStyle(
                          fontSize: isMobile ? 20 : 24,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                          letterSpacing: -0.5,
                        ),
                      ),
                      Text(
                        '${widget.vendorName} • ${AppLocalizations.of(context)!.itemsCount(_total)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton.icon(
                  onPressed: () => _showAddProductDialog(),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: Text(AppLocalizations.of(context)!.addProduct),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(120, 48),
                    padding: EdgeInsets.symmetric(
                      horizontal: isMobile ? 16 : 24,
                      vertical: isMobile ? 14 : 18,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          // Search Bar
          DashboardSearchBar(
            controller: _searchController,
            onChanged: (value) {
              _fetchProducts(search: value);
            },
            onClear: () {
              _fetchProducts();
            },
          ),
          const SizedBox(height: 10),

          // Category & Stock Filter Row
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String?>(
                  initialValue: _selectedCategoryId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark ? const Color(0xFF101726) : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.14),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(isAr ? 'كل التصنيفات' : 'All Categories'),
                    ),
                    ..._categories.whereType<Map>().map((c) {
                      final id = c['id']?.toString();
                      final label = (isAr
                              ? (c['nameAr'] ?? c['name'])
                              : (c['name'] ?? c['nameAr']))
                          ?.toString() ??
                          '';
                      return DropdownMenuItem<String?>(
                        value: id,
                        child: Text(label, overflow: TextOverflow.ellipsis),
                      );
                    }),
                  ],
                  onChanged: (v) => setState(() => _selectedCategoryId = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _stockFilter,
                  isExpanded: true,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: isDark ? const Color(0xFF101726) : Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.14),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Theme.of(context).dividerColor.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'ALL',
                      child: Text(isAr ? 'كل حالات المخزون' : 'All Stock'),
                    ),
                    DropdownMenuItem(
                      value: 'IN',
                      child: Text(isAr ? 'متوفر' : 'In Stock'),
                    ),
                    DropdownMenuItem(
                      value: 'OUT',
                      child: Text(isAr ? 'نفذت الكمية' : 'Out of Stock'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _stockFilter = v);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Products List
          Expanded(
            child: AppRefreshIndicator(
              onRefresh: () => Future.wait([
                _fetchCategories(),
                _fetchProducts(search: _activeSearch, silent: true),
              ]),
              child: _isLoading
                  ? const PullToRefreshStateBox(
                      child: CircularProgressIndicator(),
                    )
                  : visible.isEmpty
                      ? PullToRefreshStateBox(child: _buildEmptyState())
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          itemCount: visible.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final product = visible[index];
                            return _buildProductCard(product);
                          },
                        ),
            ),
          ),
        ],
      ),
    );

    if (widget.embedded) {
      return innerContent;
    }

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      body: Container(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topLeft,
            radius: 1.5,
            colors: [
              AppColors.primary.withValues(alpha: 0.05),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(child: innerContent),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.05),
              ),
            ),
            child: const Icon(
              LucideIcons.package,
              size: 48,
              
            ),
          ),
          const SizedBox(height: 24),
          Text(
            AppLocalizations.of(context)!.noProductsFound,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            AppLocalizations.of(context)!.noProductsDescription,
            style: TextStyle(
              color: Theme.of(
                context,
              ).colorScheme.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(dynamic product) {
    final bool isActive = product['isActive'] ?? true;
    final bool hasVariants = product['hasVariants'] == true;
    final List<Map<dynamic, dynamic>> variants =
        (product['variants'] as List?)?.whereType<Map>().toList() ?? const [];
    final double? rawBasePrice =
        double.tryParse(product['basePrice']?.toString() ?? '');
    double? lowestVariantPrice;
    for (final v in variants) {
      if (v['isActive'] == false) continue;
      final vp = double.tryParse(v['basePrice']?.toString() ?? '');
      if (vp != null && (lowestVariantPrice == null || vp < lowestVariantPrice)) {
        lowestVariantPrice = vp;
      }
    }
    if (lowestVariantPrice == null && variants.isNotEmpty) {
      for (final v in variants) {
        final vp = double.tryParse(v['basePrice']?.toString() ?? '');
        if (vp != null && (lowestVariantPrice == null || vp < lowestVariantPrice)) {
          lowestVariantPrice = vp;
        }
      }
    }
    final double price = (hasVariants || variants.isNotEmpty)
        ? (lowestVariantPrice ?? rawBasePrice ?? 0.0)
        : (rawBasePrice ?? 0.0);
    final bool showStartingFrom =
        (hasVariants || variants.isNotEmpty) && lowestVariantPrice != null;
    final int? stripsCount =
        (product['stripsPerPackage'] as num?)?.toInt();
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final currencyLabel = isAr ? 'ج.م' : 'EGP';
    final imageUrl = product['imageUrl']?.toString().trim() ?? '';
    final branchMode =
        product['branchAvailabilityMode']?.toString() ?? 'ALL';
    final branchCount =
        (product['branchAvailability'] as List?)?.length ?? 0;
    final branchLabel = branchMode == 'ALL'
        ? AppLocalizations.of(context)!.allBranches
        : branchCount == 1
        ? AppLocalizations.of(context)!.oneBranchSelected
        : branchCount == 0
        ? AppLocalizations.of(context)!.noBranchesSelected
        : AppLocalizations.of(context)!.branchesSelected(branchCount);

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Theme.of(
            context,
          ).colorScheme.onSurface.withValues(alpha: 0.05),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: imageUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: ImageUtils.formatImageUrl(
                          imageUrl,
                        ),
                        memCacheWidth: 150,
                        memCacheHeight: 150,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => const Center(
                          child: SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                        errorWidget: (context, url, error) => const Icon(
                          LucideIcons.image,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      )
                    : const Icon(
                        LucideIcons.package,
                        color: AppColors.primary,
                        size: 24,
                      ),
              ),
            ),
            title: Text(
              product['name'] ?? AppLocalizations.of(context)!.unnamedProduct,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      showStartingFrom
                          ? (isAr
                              ? 'يبدأ من ${price.toStringAsFixed(2)} $currencyLabel'
                              : 'From ${price.toStringAsFixed(2)} $currencyLabel')
                          : '${price.toStringAsFixed(2)} $currencyLabel',
                      style: const TextStyle(
                        color: AppColors.success,
                        fontWeight: FontWeight.bold,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (variants.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          isAr
                              ? '${variants.length} أصناف'
                              : '${variants.length} ${variants.length == 1 ? 'variant' : 'variants'}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    if (product['sellByStrip'] == true &&
                        stripsCount != null &&
                        stripsCount > 0 &&
                        price > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '${(price / stripsCount).toStringAsFixed(2)} $currencyLabel / ${AppLocalizations.of(context)!.sellByStrip}',
                          style: const TextStyle(
                            color: AppColors.primary,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isActive
                            ? AppColors.success.withValues(alpha: 0.1)
                            : AppColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isActive
                            ? AppLocalizations.of(context)!.activeStatus
                            : AppLocalizations.of(context)!.inactiveStatus,
                        style: TextStyle(
                          color: isActive ? AppColors.success : AppColors.error,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (product['stock'] != null)
                      Text(
                        product['tracksStock'] == false
                            ? '${AppLocalizations.of(context)!.stock}: ${AppLocalizations.of(context)!.notTracked}'
                            : '${AppLocalizations.of(context)!.stock}: ${product['stock']}',
                        style: TextStyle(
                          fontSize: 11,
                          color: product['tracksStock'] != false &&
                                  (num.tryParse(product['stock'].toString()) ?? 0) <= 0
                              ? AppColors.error
                              : null,
                        ),
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.gitBranch,
                            size: 10,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            branchLabel,
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.scale(
                  scale: 0.78,
                  child: Switch(
                    value: isActive,
                    activeThumbColor: Colors.white,
                    activeTrackColor: const Color(0xFF10B981),
                    onChanged: _togglingProductIds
                            .contains(product['id']?.toString())
                        ? null
                        : (v) => _toggleProductActive(product, v),
                  ),
                ),
                _buildActionItem(
                  context: context,
                  icon: LucideIcons.edit3,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface,
                  label: AppLocalizations.of(context)!.edit,
                  onPressed: () => _showAddProductDialog(product: product),
                ),
                const SizedBox(width: 6),
                _buildActionItem(
                  context: context,
                  icon: LucideIcons.trash2,
                  color: AppColors.error,
                  label: AppLocalizations.of(context)!.delete,
                  onPressed: () => _confirmDelete(product),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActionItem({
    required BuildContext context,
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onPressed,
  }) {
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.w600,
              color: Theme.of(
                context,
              ).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  void _showAddProductDialog({dynamic product}) async {
    bool subResourceMutated = false;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddProductDialog(
        vendorId: widget.vendorId,
        vendorName: widget.vendorName,
        vendorType: widget.vendorType,
        product: product,
        isAdmin: widget.isAdmin,
        onSubResourceMutated: () => subResourceMutated = true,
      ),
    );

    if (result == null) {
      if (subResourceMutated && mounted) {
        await _fetchProducts(search: _activeSearch, silent: true);
        _syncParentVendors();
      }
      return;
    }

    if (mounted) {
      bool success = false;
      String? productId;

      try {
        if (product != null) {
          final hasVariants = result['hasVariants'] == true ||
              (result['variants'] as List?)?.isNotEmpty == true;
          final clearFields = <String>{
            if (result['comparePrice'] == null) 'comparePrice',
            if (result['stock'] == null) 'stock',
            if (result['sku'] == null) 'sku',
            if (result['categoryId'] == null) 'categoryId',
            if (result['stripsPerPackage'] == null) 'stripsPerPackage',
            if (result['basePrice'] == null && hasVariants) 'basePrice',
          };
          final updateResult = await ref
              .read(adminVendorsRepositoryProvider)
              .updateProductWithBranchAvailability(
                widget.vendorId,
                product['id'],
                UpdateProductDto((b) {
                  if (result['name'] != null) b.name = result['name'];
                  if (result['nameAr'] != null) b.nameAr = result['nameAr'];
                  if (result['description'] != null) b.description = result['description'];
                  if (result['descriptionAr'] != null) b.descriptionAr = result['descriptionAr'];
                  if (result['basePrice'] != null) b.basePrice = num.tryParse(result['basePrice'].toString());
                  if (result['comparePrice'] != null) b.comparePrice = num.tryParse(result['comparePrice'].toString());
                  if (result['stock'] != null) b.stock = num.tryParse(result['stock'].toString());
                  if (result['sku'] != null && result['sku'].toString().trim().isNotEmpty) {
                    b.sku = result['sku'].toString().trim();
                  }
                  if (result['isActive'] != null) b.isActive = result['isActive'];
                  if (result['isFeatured'] != null) b.isFeatured = result['isFeatured'];
                  if (result['sellByStrip'] != null) b.sellByStrip = result['sellByStrip'];
                  if (result['tracksStock'] != null) b.tracksStock = result['tracksStock'];
                  if (result['stripsPerPackage'] != null) b.stripsPerPackage = num.tryParse(result['stripsPerPackage'].toString());
                  if (result['categoryId'] != null &&
                      result['categoryId'].toString().isNotEmpty) {
                    b.categoryId = JsonObject(result['categoryId']);
                  }
                }),
                branchAvailabilityMode:
                    result['branchAvailabilityMode']?.toString() ?? 'ALL',
                branchIds: List<String>.from(
                  result['branchIds'] as List? ?? const [],
                ),
                isAdmin: widget.isAdmin,
                clearFields: clearFields,
              );
          success = updateResult != null;
          productId = product['id'];
        } else {
          final variants = (result['variants'] as List? ?? []);
          final parsedBasePrice = result['basePrice'] != null
              ? num.tryParse(result['basePrice'].toString())
              : null;
          final rawCatId = result['categoryId']?.toString().trim();
          final createdProduct = await ref
              .read(adminVendorsRepositoryProvider)
              .createProductWithBranchAvailability(
                widget.vendorId,
                CreateProductDto((b) {
                  b.name = result['name'] ?? '';
                  b.nameAr = result['nameAr'] ?? '';
                  if (parsedBasePrice != null && parsedBasePrice > 0) {
                    b.basePrice = parsedBasePrice;
                  } else if (variants.isEmpty) {
                    b.basePrice = 0;
                  }
                  if (result['comparePrice'] != null) b.comparePrice = num.tryParse(result['comparePrice'].toString());
                  if (result['description'] != null) b.description = result['description'];
                  if (result['descriptionAr'] != null) b.descriptionAr = result['descriptionAr'];
                  if (result['stock'] != null) b.stock = num.tryParse(result['stock'].toString());
                  if (result['sku'] != null && result['sku'].toString().trim().isNotEmpty) {
                    b.sku = result['sku'].toString().trim();
                  }
                  b.isActive = result['isActive'] ?? true;
                  if (result['isFeatured'] != null) b.isFeatured = result['isFeatured'];
                  if (result['sellByStrip'] != null) b.sellByStrip = result['sellByStrip'];
                  if (result['tracksStock'] != null) b.tracksStock = result['tracksStock'];
                  if (result['stripsPerPackage'] != null) b.stripsPerPackage = num.tryParse(result['stripsPerPackage'].toString());
                  if (rawCatId != null && rawCatId.isNotEmpty) {
                    b.categoryId = rawCatId;
                  }
                  b.hasVariants = variants.isNotEmpty;
                  if (variants.isNotEmpty) {
                    b.variants.replace(_buildVariantDtos(variants));
                  }
                  final optionGroups = (result['optionGroups'] as List? ?? []);
                  if (optionGroups.isNotEmpty) {
                    b.optionGroups.replace(_buildOptionGroupDtos(optionGroups));
                  }
                }),
                branchAvailabilityMode:
                    result['branchAvailabilityMode']?.toString() ?? 'ALL',
                branchIds: List<String>.from(
                  result['branchIds'] as List? ?? const [],
                ),
                isAdmin: widget.isAdmin,
              );
          productId = createdProduct?['id'];
          success = productId != null;

          if (success &&
              productId != 'success' &&
              createdProduct is Map &&
              createdProduct['variants'] is List) {
            final createdVariants = List<Map<dynamic, dynamic>>.from(
              (createdProduct['variants'] as List).whereType<Map>(),
            );
            final localVariants =
                (result['variants'] as List? ?? const []).whereType<Map>();
            final usedCreatedIds = <String>{};
            for (final localVar in localVariants) {
              final imgFile = localVar['imageFile'];
              if (imgFile is! XFile) continue;
              final localName = localVar['name']?.toString().trim() ?? '';
              Map<dynamic, dynamic>? matchedCreated;
              for (final cv in createdVariants) {
                final cvId = cv['id']?.toString() ?? '';
                if (cvId.isEmpty || usedCreatedIds.contains(cvId)) continue;
                if (cv['name']?.toString().trim() == localName) {
                  matchedCreated = cv;
                  break;
                }
              }
              final createdVarId = matchedCreated?['id']?.toString();
              if (createdVarId != null && createdVarId.isNotEmpty) {
                usedCreatedIds.add(createdVarId);
                final multipart = await dio.MultipartFile.fromFile(
                  imgFile.path,
                  filename: imgFile.name,
                );
                await ref
                    .read(adminVendorsRepositoryProvider)
                    .uploadVariantImage(
                      widget.vendorId,
                      productId,
                      createdVarId,
                      multipart,
                    );
              }
            }
          }
        }

        if (success &&
            productId != null &&
            productId != 'success' &&
            result['imageFile'] != null) {
          final imageFile = result['imageFile'] as XFile;
          final multipartFile = await dio.MultipartFile.fromFile(
            imageFile.path,
            filename: imageFile.name,
          );
          await ref
              .read(adminVendorsRepositoryProvider)
              .uploadProductImage(widget.vendorId, productId, multipartFile);
        }

        if (success && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ErrorUtils.translate(
                  context,
                  product != null
                      ? 'common.success.resource_updated'
                      : 'common.success.resource_created',
                ),
              ),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorUtils.translate(context, e)),
              backgroundColor: AppColors.error,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } finally {
        if ((success || subResourceMutated) && mounted) {
          await _fetchProducts(search: _activeSearch, silent: true);
          _syncParentVendors();
        }
      }
    }
  }

  List<CreateProductVariantDto> _buildVariantDtos(List<dynamic> variants) {
    return variants.map((v) {
      return CreateProductVariantDto((b) {
        b.name = (v['name'] ?? '').toString();
        if (v['nameAr']?.toString().isNotEmpty == true) {
          b.nameAr = v['nameAr'].toString();
        }
        b.basePrice = num.tryParse(v['basePrice']?.toString() ?? '') ?? 0;
        if (v['comparePrice'] != null) {
          b.comparePrice = num.tryParse(v['comparePrice'].toString());
        }
        if (v['sku']?.toString().isNotEmpty == true) {
          b.sku = v['sku'].toString();
        }
        if (v['stock'] != null) b.stock = num.tryParse(v['stock'].toString());
        if (v['tracksStock'] != null) b.tracksStock = v['tracksStock'] == true;
        if (v['isActive'] != null) b.isActive = v['isActive'] == true;
        final variantGroups = (v['optionGroups'] as List? ?? []);
        if (variantGroups.isNotEmpty) {
          b.optionGroups.replace(_buildOptionGroupDtos(variantGroups));
        }
      });
    }).toList();
  }

  List<CreateOptionGroupDto> _buildOptionGroupDtos(List<dynamic> groups) {
    return groups.map((g) {
      return CreateOptionGroupDto((b) {
        b.name = (g['name'] ?? '').toString();
        if (g['nameAr']?.toString().isNotEmpty == true) {
          b.nameAr = g['nameAr'].toString();
        }
        if (g['minSelect'] != null) {
          b.minSelect = num.tryParse(g['minSelect'].toString());
        }
        if (g['maxSelect'] != null) {
          b.maxSelect = num.tryParse(g['maxSelect'].toString());
        }
        if (g['isRequired'] != null) b.isRequired = g['isRequired'] == true;
        final opts = (g['options'] as List? ?? []);
        if (opts.isNotEmpty) {
          b.options.replace(opts.map((o) {
            return CreateProductOptionDto((b) {
              b.name = (o['name'] ?? '').toString();
              if (o['nameAr']?.toString().isNotEmpty == true) {
                b.nameAr = o['nameAr'].toString();
              }
              if (o['priceAdded'] != null) {
                b.priceAdded = num.tryParse(o['priceAdded'].toString());
              }
              if (o['isActive'] != null) {
                b.isActive = o['isActive'] == true;
              }
            });
          }).toList());
        }
      });
    }).toList();
  }

  Future<void> _confirmDelete(dynamic product) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await AppConfirmDialog.show(
      context,
      title: l10n.deleteProduct,
      message: l10n.deleteProductConfirm(
        product['name'] ?? l10n.unnamedProduct,
      ),
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      icon: LucideIcons.trash2,
      confirmIcon: LucideIcons.trash2,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final success = await ref
          .read(adminVendorsRepositoryProvider)
          .deleteProduct(
            widget.vendorId,
            product['id'],
            isAdmin: widget.isAdmin,
          );
      if (success != null && success != false && mounted) {
        await _fetchProducts(search: _activeSearch, silent: true);
        _syncParentVendors();
        messenger.showSnackBar(
          SnackBar(
            content: Text(l10n.common_success_resource_deleted),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}


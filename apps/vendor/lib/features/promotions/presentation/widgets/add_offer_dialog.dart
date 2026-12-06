import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:vendor/core/utils/date_utils.dart';
import 'package:data/data.dart';

class AddOfferDialog extends ConsumerStatefulWidget {
  final dynamic offer;
  final String? userRole;
  final String? vendorId;

  const AddOfferDialog({super.key, this.offer, this.userRole, this.vendorId});

  @override
  ConsumerState<AddOfferDialog> createState() => _AddOfferDialogState();
}

class _AddOfferDialogState extends ConsumerState<AddOfferDialog> {
  static const String _homePlacementKey = '__HOME__';

  final _formKey = GlobalKey<FormState>();
  late TextEditingController _originalPriceController;
  late TextEditingController _offerPriceController;
  late TextEditingController _sortOrderController;

  late bool _isActive;
  String? _selectedVendorId;
  String? _selectedProductId;
  String? _selectedVariantId;
  List<String> _selectedPlacements = const [_homePlacementKey];

  DateTime? _startDate;
  DateTime? _endDate;

  List<dynamic> _vendors = [];
  List<dynamic> _products = [];
  List<dynamic> _verticals = [];
  bool _isLoadingVendors = true;
  bool _isLoadingProducts = false;
  bool _isLoadingVerticals = true;

  @override
  void initState() {
    super.initState();
    final o = widget.offer;
    _originalPriceController = TextEditingController(
      text: o?['originalPrice']?.toString() ?? '',
    );
    _offerPriceController = TextEditingController(
      text: o?['offerPrice']?.toString() ?? '',
    );
    _sortOrderController = TextEditingController(
      text: o?['sortOrder']?.toString() ?? '0',
    );

    _isActive = o?['isActive'] ?? true;
    final isVendorRole =
        widget.userRole == 'VENDOR_MEMBER' || widget.userRole == 'VENDOR';
    _selectedVendorId =
        o?['vendorId'] ?? (isVendorRole ? widget.vendorId : null);
    _selectedProductId = o?['productId'];
    _selectedVariantId = o?['variantId'];
    _selectedPlacements = _extractInitialPlacements(o);

    if (o?['startDate'] != null) {
      _startDate = DateTime.tryParse(o['startDate'].toString());
    }
    if (o?['endDate'] != null) {
      _endDate = DateTime.tryParse(o['endDate'].toString());
    }

    _fetchVerticals();

    if (isVendorRole) {
      _isLoadingVendors = false;
      if (_selectedVendorId != null) {
        _fetchProducts(_selectedVendorId!);
      }
    } else {
      _fetchVendors();
    }
  }

  @override
  void dispose() {
    _originalPriceController.dispose();
    _offerPriceController.dispose();
    _sortOrderController.dispose();
    super.dispose();
  }

  List<String> _extractInitialPlacements(dynamic o) {
    if (o == null) return [_homePlacementKey];

    final seen = <String>{};
    final verticalIds = <String>[];

    void addVerticalId(dynamic raw) {
      final id = raw?.toString().trim() ?? '';
      if (id.isNotEmpty && seen.add(id)) {
        verticalIds.add(id);
      }
    }

    if (o is Map) {
      if (o['verticalIds'] is List) {
        for (final item in (o['verticalIds'] as List)) {
          addVerticalId(item);
        }
      }
      if (o['verticals'] is List) {
        for (final item in (o['verticals'] as List)) {
          if (item is Map) {
            addVerticalId(item['id'] ?? item['vertical']?['id']);
          }
        }
      }
      addVerticalId(o['verticalId'] ?? o['vertical']?['id']);

      final showOnHome = o['showOnHome'] is bool
          ? o['showOnHome'] as bool
          : verticalIds.isEmpty;

      final placements = <String>[
        if (showOnHome) _homePlacementKey,
        ...verticalIds,
      ];
      return placements.isNotEmpty ? placements : [_homePlacementKey];
    }

    return [_homePlacementKey];
  }

  Future<void> _fetchVerticals() async {
    try {
      dynamic result;
      try {
        result = await ref
            .read(adminVerticalsRepositoryProvider)
            .verticalsFindAll();
      } catch (_) {
        result = await ref
            .read(adminVerticalsRepositoryProvider)
            .verticalsFindAllActive();
      }
      if (mounted) {
        final list = result is List
            ? result
            : (result is Map ? (result['data'] ?? []) : []);
        setState(() {
          _verticals = List<dynamic>.from(list as Iterable);
          _isLoadingVerticals = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingVerticals = false);
    }
  }

  Future<void> _fetchVendors() async {
    try {
      final result = await ref.read(adminVendorsRepositoryProvider).getVendors();
      if (mounted) {
        setState(() {
          _vendors = (result is List)
              ? result
              : (result['items'] ??
                  result['vendors'] ??
                  result['data']?['vendors'] ??
                  []);
          _isLoadingVendors = false;
        });

        if (_selectedVendorId != null) {
          _fetchProducts(_selectedVendorId!);
        }
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingVendors = false);
    }
  }

  Future<void> _fetchProducts(String vendorId) async {
    setState(() {
      _isLoadingProducts = true;
      _products = [];
    });
    try {
      final result = await ref
          .read(adminVendorsRepositoryProvider)
          .getProducts(vendorId);
      if (mounted) {
        setState(() {
          _products = (result is List)
              ? result
              : (result['items'] ??
                  result['products'] ??
                  result['data']?['products'] ??
                  []);
          _isLoadingProducts = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingProducts = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isEdit = widget.offer != null;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isVendor =
        widget.userRole == 'VENDOR_MEMBER' || widget.userRole == 'VENDOR';

    return AppDialog(
      maxWidth: 620,
      maxHeight: 820,
      header: AppDialogHeader(
        icon: LucideIcons.tag,
        title: isEdit ? l10n.editOffer : l10n.addOffer,
        onClose: () => Navigator.pop(context),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppFieldLabel(
              label: isAr
                  ? 'أماكن العرض (يمكن اختيار أكثر من مكان)'
                  : 'Display Placements (Select one or more)',
              isRequired: true,
            ),
            _buildVerticalSelector(isAr),
            const SizedBox(height: 16),
            if (!isVendor) ...[
              AppFieldLabel(label: l10n.selectVendor, isRequired: true),
              _buildVendorSelector(l10n, isAr),
            ],
            if (_selectedVendorId != null) ...[
              if (!isVendor) const SizedBox(height: 16),
              AppFieldLabel(label: l10n.selectProduct, isRequired: true),
              _buildProductSelector(l10n, isAr),
              if (_hasSelectedProductVariants()) ...[
                const SizedBox(height: 16),
                AppFieldLabel(
                  label: isAr ? 'تطبيق العرض على' : 'Apply Offer To',
                ),
                _buildVariantSelector(context, l10n, isAr),
                _buildVariantOfferNotice(context),
              ],
            ],
            const SizedBox(height: 20),
            AppFieldLabel(label: l10n.offerPrice, isRequired: true),
            _buildTextField(
              controller: _offerPriceController,
              hint: '49',
              icon: LucideIcons.tag,
              keyboardType: TextInputType.number,
              validator: (v) =>
                  (v == null || v.isEmpty) ? l10n.fieldRequired : null,
            ),
            const SizedBox(height: 16),
            AppFieldLabel(label: l10n.originalPrice, isRequired: true),
            _buildTextField(
              controller: _originalPriceController,
              hint: '99',
              icon: LucideIcons.scissors,
              keyboardType: TextInputType.number,
              validator: (v) =>
                  (v == null || v.isEmpty) ? l10n.fieldRequired : null,
            ),
            const SizedBox(height: 20),
            _buildDateSelectors(l10n),
            const SizedBox(height: 16),
            if (!isVendor) ...[
              AppFieldLabel(label: l10n.sortOrder),
              _buildTextField(
                controller: _sortOrderController,
                hint: '0',
                icon: LucideIcons.listOrdered,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 16),
            ],
            _buildSwitchTile(l10n),
          ],
        ),
      ),
      footer: AppDialogFooter(
        cancelLabel: l10n.cancel,
        onCancel: () => Navigator.pop(context),
        confirmLabel: isEdit ? l10n.update : l10n.create,
        confirmIcon: LucideIcons.check,
        onConfirm: _submit,
      ),
    );
  }

  Widget _buildVerticalSelector(bool isAr) {
    if (_isLoadingVerticals) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final validVerticalIds = _verticals
        .map((v) => v['id']?.toString())
        .whereType<String>()
        .toSet();
    final safeValues = _selectedPlacements
        .where(
          (id) => id == _homePlacementKey || validVerticalIds.contains(id),
        )
        .toList();

    final items = <AppSearchableSelectItem<String>>[
      AppSearchableSelectItem<String>(
        value: _homePlacementKey,
        label: isAr ? 'الصفحة الرئيسية (عام)' : 'Home Screen (General)',
        icon: LucideIcons.house,
        isEmphasized: true,
        searchTerms: const [
          'home',
          'general',
          'الصفحة الرئيسية',
          'عام',
          'الرئيسية',
        ],
      ),
      ..._verticals.map((v) {
        final id = v['id']?.toString() ?? '';
        final nameEn = (v['name'] ?? '').toString().trim();
        final nameAr = (v['nameAr'] ?? '').toString().trim();
        final slug = (v['slug'] ?? '').toString().trim();
        final primary = isAr
            ? (nameAr.isNotEmpty ? nameAr : nameEn)
            : (nameEn.isNotEmpty ? nameEn : nameAr);
        final secondary = isAr
            ? (nameEn.isNotEmpty && nameEn != primary ? nameEn : null)
            : (nameAr.isNotEmpty && nameAr != primary ? nameAr : null);
        return AppSearchableSelectItem<String>(
          value: id,
          label: primary,
          subtitle: secondary,
          icon: LucideIcons.layoutGrid,
          searchTerms: [nameEn, nameAr, slug],
        );
      }).where((item) => item.value.isNotEmpty),
    ];

    return AppSearchableMultiSelectField<String>(
      key: const ValueKey('offer_vertical_selector'),
      values: safeValues,
      items: items,
      icon: LucideIcons.layoutGrid,
      hintText: isAr
          ? 'اختر مكاناً واحداً أو أكثر (الرئيسية، مطاعم، صيدليات...)'
          : 'Select one or more places (Home, Restaurants, Pharmacies...)',
      dialogTitle: isAr ? 'اختر أماكن العرض' : 'Select Display Placements',
      searchHintText: isAr
          ? 'ابحث عن الرئيسية أو نوع العمل...'
          : 'Search Home or business type...',
      emptyResultsText: isAr
          ? 'لا توجد أماكن عرض مطابقة'
          : 'No matching display placements',
      confirmLabel: isAr ? 'تأكيد' : 'Apply',
      cancelLabel: isAr ? 'إلغاء' : 'Cancel',
      selectAllLabel: isAr ? 'تحديد الكل' : 'Select All',
      clearAllLabel: isAr ? 'مسح' : 'Clear',
      validator: (selected) {
        if (selected == null || selected.isEmpty) {
          return isAr
              ? 'يرجى اختيار مكان عرض واحد على الأقل'
              : 'Please select at least one display placement';
        }
        return null;
      },
      onChanged: (next) => setState(() => _selectedPlacements = next),
    );
  }

  Widget _buildVendorSelector(AppLocalizations l10n, bool isAr) {
    if (_isLoadingVendors) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final items = _vendors.map((v) {
      final id = v['id']?.toString();
      final nameEn = (v['storeName'] ?? '').toString().trim();
      final nameAr = (v['storeNameAr'] ?? '').toString().trim();
      final primary = isAr
          ? (nameAr.isNotEmpty ? nameAr : nameEn)
          : (nameEn.isNotEmpty ? nameEn : nameAr);
      final secondary = isAr
          ? (nameEn.isNotEmpty && nameEn != primary ? nameEn : null)
          : (nameAr.isNotEmpty && nameAr != primary ? nameAr : null);
      return AppSearchableSelectItem<String?>(
        value: id,
        label: primary,
        subtitle: secondary,
        icon: LucideIcons.store,
        searchTerms: [nameEn, nameAr],
      );
    }).toList();

    return AppSearchableSelectField<String?>(
      key: const ValueKey('offer_vendor_selector'),
      value: _selectedVendorId,
      items: items,
      hintText: l10n.selectVendor,
      dialogTitle: l10n.selectVendor,
      searchHintText: isAr ? 'ابحث عن المتجر...' : 'Search store...',
      emptyResultsText: isAr ? 'لا توجد متاجر مطابقة' : 'No matching stores',
      icon: LucideIcons.store,
      validator: (v) => (v == null || v.isEmpty) ? l10n.fieldRequired : null,
      onChanged: widget.offer != null
          ? null
          : (v) {
              setState(() {
                _selectedVendorId = v;
                _selectedProductId = null;
                _selectedVariantId = null;
                _originalPriceController.clear();
              });
              if (v != null && v.isNotEmpty) _fetchProducts(v);
            },
    );
  }

  Widget _buildProductSelector(AppLocalizations l10n, bool isAr) {
    if (_isLoadingProducts) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final items = _products.map((p) {
      final id = p['id']?.toString();
      final nameEn = (p['name'] ?? '').toString().trim();
      final nameAr = (p['nameAr'] ?? '').toString().trim();
      final primary = isAr
          ? (nameAr.isNotEmpty ? nameAr : nameEn)
          : (nameEn.isNotEmpty ? nameEn : nameAr);
      final secondaryName = isAr
          ? (nameEn.isNotEmpty && nameEn != primary ? nameEn : null)
          : (nameAr.isNotEmpty && nameAr != primary ? nameAr : null);
      final price = p['basePrice'] ?? p['price'];
      final priceText = price != null
          ? '$price ${isAr ? 'ج.م' : 'EGP'}'
          : null;
      final subtitle = [
        ?secondaryName,
        ?priceText,
      ].join(' • ');

      return AppSearchableSelectItem<String?>(
        value: id,
        label: primary,
        subtitle: subtitle.isEmpty ? null : subtitle,
        icon: LucideIcons.package,
        searchTerms: [nameEn, nameAr],
      );
    }).toList();

    return AppSearchableSelectField<String?>(
      key: const ValueKey('offer_product_selector'),
      value: _selectedProductId,
      items: items,
      hintText: l10n.selectProduct,
      dialogTitle: l10n.selectProduct,
      searchHintText: isAr ? 'ابحث عن المنتج...' : 'Search product...',
      emptyResultsText: isAr ? 'لا توجد منتجات مطابقة' : 'No matching products',
      icon: LucideIcons.package,
      validator: (v) => (v == null || v.isEmpty) ? l10n.fieldRequired : null,
      onChanged: widget.offer != null
          ? null
          : (v) {
              setState(() {
                _selectedProductId = v;
                _selectedVariantId = null;
              });
              // Auto-fill price
              if (v != null) {
                final product = _products
                    .where((p) => p['id']?.toString() == v)
                    .firstOrNull;
                if (product != null) {
                  dynamic price = product['basePrice'] ?? product['price'];
                  if (price == null && product['variants'] is List) {
                    final vars = (product['variants'] as List)
                        .whereType<Map>()
                        .toList();
                    if (vars.isNotEmpty) {
                      price = vars.first['basePrice'] ?? vars.first['price'];
                    }
                  }
                  if (price != null) {
                    _originalPriceController.text = price.toString();
                  } else {
                    _originalPriceController.clear();
                  }
                }
              }
            },
    );
  }

  bool _hasSelectedProductVariants() {
    if (_selectedProductId == null) return false;
    final product = _products
        .where((p) => p['id']?.toString() == _selectedProductId)
        .firstOrNull;
    if (product == null) return false;
    return product['hasVariants'] == true ||
        (product['variants'] as List?)?.isNotEmpty == true;
  }

  List<dynamic> _getSelectedProductVariants() {
    if (_selectedProductId == null) return [];
    final product = _products
        .where((p) => p['id']?.toString() == _selectedProductId)
        .firstOrNull;
    if (product == null) return [];
    return (product['variants'] as List?) ?? [];
  }

  Widget _buildVariantSelector(
    BuildContext context,
    AppLocalizations l10n,
    bool isAr,
  ) {
    final variants = _getSelectedProductVariants();
    final items = <AppSearchableSelectItem<String?>>[
      AppSearchableSelectItem<String?>(
        value: null,
        label: isAr
            ? 'جميع الأصناف (خصم نسبي على كل الأصناف)'
            : 'All Variants (Proportional Discount)',
        icon: LucideIcons.layers,
        isEmphasized: true,
        searchTerms: const ['all', 'variants', 'جميع', 'الأصناف'],
      ),
      ...variants.map((v) {
        final nameEn = (v['name'] ?? '').toString().trim();
        final nameAr = (v['nameAr'] ?? '').toString().trim();
        final vName = isAr
            ? (nameAr.isNotEmpty ? nameAr : nameEn)
            : (nameEn.isNotEmpty ? nameEn : nameAr);
        final vPrice = v['basePrice'] ?? v['price'] ?? '';
        return AppSearchableSelectItem<String?>(
          value: v['id']?.toString(),
          label: '$vName ($vPrice ${isAr ? 'ج.م' : 'EGP'})',
          icon: LucideIcons.layers,
          searchTerms: [nameEn, nameAr],
        );
      }),
    ];

    return AppSearchableSelectField<String?>(
      key: const ValueKey('offer_variant_selector'),
      value: _selectedVariantId,
      items: items,
      icon: LucideIcons.layers,
      dialogTitle: isAr ? 'تطبيق العرض على' : 'Apply Offer To',
      searchHintText: isAr ? 'ابحث عن الصنف...' : 'Search variant...',
      emptyResultsText: isAr ? 'لا توجد أصناف مطابقة' : 'No matching variants',
      onChanged: widget.offer != null
          ? null
          : (v) {
              setState(() {
                _selectedVariantId = v;
                if (v == null) {
                  final product = _products
                      .where((p) => p['id']?.toString() == _selectedProductId)
                      .firstOrNull;
                  if (product != null) {
                    final price = product['basePrice'] ?? product['price'];
                    if (price != null) {
                      _originalPriceController.text = price.toString();
                    }
                  }
                } else {
                  final variant = variants
                      .where((item) => item['id']?.toString() == v)
                      .firstOrNull;
                  if (variant != null) {
                    final price = variant['basePrice'] ?? variant['price'];
                    if (price != null) {
                      _originalPriceController.text = price.toString();
                    }
                  }
                }
              });
            },
    );
  }

  Widget _buildVariantOfferNotice(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    return AppDialogSectionCard(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      backgroundColor: AppColors.info.withValues(alpha: 0.08),
      borderColor: AppColors.info.withValues(alpha: 0.28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(LucideIcons.info, size: 17, color: AppColors.info),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isAr
                  ? 'اختر "جميع الأصناف" لتطبيق الخصم بنسبة مئوية على جميع الأنواع (مثل بيتزا جبنة، بيتزا تونة)، أو حدد صنفاً معيناً لخصم ذلك الصنف فقط.'
                  : 'Select "All Variants" to apply the discount proportionally across all flavors/types (e.g. Cheese Pizza, Tuna Pizza), or choose a specific variant to discount only that item.',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.info,
                fontWeight: FontWeight.w500,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
    int? maxLines = 1,
    int? minLines,
  }) {
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      validator: validator,
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      minLines: minLines,
      scrollPhysics: const NeverScrollableScrollPhysics(),
      decoration: AppDialogStyles.inputDecoration(
        context,
        hintText: hint,
        icon: icon,
      ),
    );
  }

  Widget _buildDateSelectors(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppFieldLabel(label: l10n.startDate),
        _buildDatePicker(
          l10n,
          _startDate,
          (d) => setState(() => _startDate = d),
        ),
        const SizedBox(height: 16),
        AppFieldLabel(label: l10n.endDate),
        _buildDatePicker(
          l10n,
          _endDate,
          (d) => setState(() => _endDate = d),
        ),
      ],
    );
  }

  Widget _buildDatePicker(
    AppLocalizations l10n,
    DateTime? date,
    Function(DateTime?) onSelect,
  ) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: () async {
        final d = await showDatePicker(
          context: context,
          initialDate: date ?? DateTime.now(),
          firstDate: DateTime.now().subtract(const Duration(days: 365)),
          lastDate: DateTime.now().add(const Duration(days: 365)),
          builder: AppDialogStyles.adaptivePickerTheme,
        );
        if (d != null && mounted) {
          final t = await showTimePicker(
            context: context,
            initialTime: TimeOfDay.fromDateTime(date ?? DateTime.now()),
            builder: AppDialogStyles.adaptivePickerTheme,
          );
          if (t != null) {
            onSelect(DateTime(d.year, d.month, d.day, t.hour, t.minute));
          }
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: AppDialogStyles.inputDecoration(
          context,
          icon: LucideIcons.calendar,
          suffixIcon: date != null
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 16),
                  onPressed: () => onSelect(null),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                )
              : null,
        ),
        child: Text(
          date != null
              ? DateFormat('MMM dd, yyyy hh:mm a').format(date)
              : l10n.noExpiry,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontSize: 14,
            color: date != null
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _buildSwitchTile(AppLocalizations l10n) {
    return AppDialogSectionCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: SwitchListTile(
          title: Text(
            l10n.active,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          value: _isActive,
          onChanged: (v) => setState(() => _isActive = v),
          activeThumbColor: AppColors.primary,
          contentPadding: EdgeInsets.zero,
        ),
      ),
    );
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      final showOnHome = _selectedPlacements.contains(_homePlacementKey);
      final verticalIds = _selectedPlacements
          .where((id) => id != _homePlacementKey)
          .toList();
      Navigator.pop(context, {
        'productId': _selectedProductId,
        'variantId': _selectedVariantId,
        'vendorId': _selectedVendorId,
        'showOnHome': showOnHome,
        'verticalIds': verticalIds,
        'verticalId': verticalIds.isNotEmpty ? verticalIds.first : null,
        'originalPrice': double.tryParse(_originalPriceController.text) ?? 0,
        'offerPrice': double.tryParse(_offerPriceController.text) ?? 0,
        'isActive': _isActive,
        'sortOrder': int.tryParse(_sortOrderController.text) ?? 0,
        'startDate': _startDate == null
            ? null
            : toOffsetIso8601String(_startDate!),
        'endDate': _endDate == null
            ? null
            : toOffsetIso8601String(_endDate!),
      });
    }
  }
}


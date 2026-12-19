import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:data/data.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class _OfferDraftItem {
  final String? productId;
  final String? variantId;
  final String? variantName;
  final String? variantNameAr;
  final List<String> optionIds;
  final List<Map<String, dynamic>> options;
  final String selectedUnit;
  final String name;
  final String nameAr;
  final int price; // integer base unit price in EGP (before options)
  final int quantity;
  final String? description;
  final String? imageUrl;
  final XFile? imageFile;
  final bool isCustomTotal;

  const _OfferDraftItem({
    this.productId,
    this.variantId,
    this.variantName,
    this.variantNameAr,
    this.optionIds = const [],
    this.options = const [],
    this.selectedUnit = 'package',
    required this.name,
    required this.nameAr,
    required this.price,
    this.quantity = 1,
    this.description,
    this.imageUrl,
    this.imageFile,
    this.isCustomTotal = false,
  });

  int get optionsTotal => options.fold<int>(
        0,
        (sum, o) => sum + ((o['priceAdded'] as num?)?.round() ?? 0),
      );

  int get unitTotal => price + optionsTotal;
  int get lineTotal => unitTotal * quantity;
}

class AddProductInChatDialog extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;

  const AddProductInChatDialog({
    super.key,
    required this.vendorId,
    required this.vendorName,
  });

  @override
  ConsumerState<AddProductInChatDialog> createState() =>
      _AddProductInChatDialogState();
}

class _AddProductInChatDialogState
    extends ConsumerState<AddProductInChatDialog> {
  // Mode: false = Menu catalog builder, true = Unlisted / custom item
  bool _isCustomMode = false;

  // Catalog state
  List<Map<String, dynamic>> _products = [];
  final Map<String, Map<String, dynamic>> _productDetailsCache = {};
  bool _isLoadingCatalog = true;
  bool _isLoadingProductDetail = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Active catalog selection state
  Map<String, dynamic>? _selectedProduct;
  String? _selectedVariantId;
  final Set<String> _selectedOptionIds = {};
  String _selectedUnit = 'package';
  int _catalogQty = 1;
  final TextEditingController _catalogPriceController = TextEditingController();
  final TextEditingController _catalogNoteController = TextEditingController();

  // Custom / unlisted item form state
  final TextEditingController _customNameController = TextEditingController();
  final TextEditingController _customPriceController = TextEditingController();
  final TextEditingController _customNotesController = TextEditingController();
  int _customQty = 1;
  XFile? _customImageFile;
  Uint8List? _customImageBytes;
  bool _isPickingImage = false;

  // Overall offer basket
  final List<_OfferDraftItem> _offerItems = [];
  final TextEditingController _offerNotesController = TextEditingController();
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _fetchCatalog();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _catalogPriceController.dispose();
    _catalogNoteController.dispose();
    _customNameController.dispose();
    _customPriceController.dispose();
    _customNotesController.dispose();
    _offerNotesController.dispose();
    super.dispose();
  }

  Future<void> _fetchCatalog() async {
    try {
      final repo = ref.read(adminVendorsRepositoryProvider);
      final res = await repo.getProducts(
        widget.vendorId,
        limit: 150,
        includeInactive: false,
      );
      final rawList = (res is Map)
          ? (res['products'] ?? res['items'] ?? const [])
          : (res is List ? res : const []);
      if (mounted) {
        setState(() {
          _products = (rawList as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((p) => p['isActive'] != false)
              .toList();
          _isLoadingCatalog = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingCatalog = false);
    }
  }

  Future<void> _selectCatalogProduct(Map<String, dynamic> summary) async {
    final productId = summary['id']?.toString();
    if (productId == null || productId.isEmpty) return;

    setState(() {
      _selectedProduct = _productDetailsCache[productId] ?? summary;
      _selectedVariantId = null;
      _selectedOptionIds.clear();
      _selectedUnit = 'package';
      _catalogQty = 1;
      _catalogNoteController.clear();
      _validationError = null;
      _isLoadingProductDetail = !_productDetailsCache.containsKey(productId);
    });

    if (!_productDetailsCache.containsKey(productId)) {
      try {
        final detail = await ref
            .read(adminVendorsRepositoryProvider)
            .getVendorProduct(
              widget.vendorId,
              productId,
              includeInactive: false,
            );
        if (detail is Map) {
          final parsed = Map<String, dynamic>.from(detail);
          _productDetailsCache[productId] = parsed;
          if (mounted && _selectedProduct?['id']?.toString() == productId) {
            setState(() {
              _selectedProduct = parsed;
              _isLoadingProductDetail = false;
              _applyDefaultVariantAndPrice(parsed);
            });
          }
          return;
        }
      } catch (_) {
        // Fall back to summary
      }
      if (mounted) {
        setState(() {
          _isLoadingProductDetail = false;
          if (_selectedProduct != null) {
            _applyDefaultVariantAndPrice(_selectedProduct!);
          }
        });
      }
    } else {
      _applyDefaultVariantAndPrice(_productDetailsCache[productId]!);
    }
  }

  void _applyDefaultVariantAndPrice(Map<String, dynamic> product) {
    final variants = _activeVariantsOf(product);
    if (variants.isNotEmpty) {
      _selectedVariantId = variants.first['id']?.toString();
    }
    _syncCatalogPriceField();
  }

  List<Map<String, dynamic>> _activeVariantsOf(Map<String, dynamic> product) {
    final raw = product['variants'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((v) => v['isActive'] != false)
        .toList();
  }

  List<Map<String, dynamic>> _activeOptionGroupsOf(
    Map<String, dynamic> product,
  ) {
    final groups = <Map<String, dynamic>>[];
    void collect(dynamic raw) {
      if (raw is! List) return;
      for (final g in raw) {
        if (g is Map) {
          final map = Map<String, dynamic>.from(g);
          final opts = (map['options'] is List)
              ? (map['options'] as List)
                  .whereType<Map>()
                  .map((o) => Map<String, dynamic>.from(o))
                  .where((o) => o['isActive'] != false)
                  .toList()
              : const <Map<String, dynamic>>[];
          if (opts.isNotEmpty) {
            groups.add({...map, 'options': opts});
          }
        }
      }
    }

    collect(product['optionGroups']);
    if (_selectedVariantId != null) {
      final matched = _activeVariantsOf(product).where(
        (v) => v['id']?.toString() == _selectedVariantId,
      );
      if (matched.isNotEmpty) {
        collect(matched.first['optionGroups']);
      }
    }
    return groups;
  }

  void _syncCatalogPriceField() {
    final p = _selectedProduct;
    if (p == null) return;
    num base = (p['basePrice'] as num?) ?? 0;
    if (_selectedVariantId != null) {
      final v = _activeVariantsOf(p)
          .where((e) => e['id']?.toString() == _selectedVariantId)
          .firstOrNull;
      if (v != null && v['basePrice'] != null) {
        base = (v['basePrice'] as num?) ?? base;
      }
    }
    final sellByStrip = p['sellByStrip'] == true &&
        ((p['stripsPerPackage'] as num?)?.toInt() ?? 0) >= 2;
    int resolved = base.round();
    if (_selectedUnit == 'strip' && sellByStrip) {
      final divider = (p['stripsPerPackage'] as num).toInt();
      resolved = (base / divider).ceil().clamp(1, 10000000);
    }
    _catalogPriceController.text = resolved.toString();
  }

  Future<void> _pickCustomImage() async {
    if (_isPickingImage) return;
    setState(() => _isPickingImage = true);
    try {
      final picker = ImagePicker();
      final XFile? image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image != null) {
        XFile finalImage = image;
        try {
          final cropped = await ImageCropper().cropImage(
            sourcePath: image.path,
            aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
            compressQuality: 85,
            maxWidth: 1080,
            maxHeight: 1080,
            uiSettings: [
              AndroidUiSettings(
                toolbarTitle: 'Crop Photo',
                toolbarColor: const Color(0xFFD4920E),
                toolbarWidgetColor: Colors.white,
                activeControlsWidgetColor: const Color(0xFFD4920E),
                initAspectRatio: CropAspectRatioPreset.square,
                lockAspectRatio: true,
              ),
              IOSUiSettings(
                title: 'Crop Photo',
                aspectRatioLockEnabled: true,
                resetAspectRatioEnabled: false,
              ),
            ],
          );
          if (cropped == null) return;
          finalImage = XFile(cropped.path);
        } catch (_) {
          finalImage = image;
        }
        final bytes = await finalImage.readAsBytes();
        if (mounted) {
          setState(() {
            _customImageFile = finalImage;
            _customImageBytes = bytes;
          });
        }
      }
    } catch (e) {
      MediaPermissionHelper.handlePickerError(
        e,
        context: mounted ? context : null,
      );
    } finally {
      if (mounted) setState(() => _isPickingImage = false);
    }
  }

  _OfferDraftItem? _buildCatalogDraft(bool isAr) {
    final p = _selectedProduct;
    if (p == null) {
      setState(() {
        _validationError = isAr
            ? 'اختر منتجاً من القائمة أولاً'
            : 'Please select a product from the menu first';
      });
      return null;
    }

    final variants = _activeVariantsOf(p);
    final hasVariants = p['hasVariants'] == true || variants.isNotEmpty;
    Map<String, dynamic>? selectedVariant;
    if (hasVariants) {
      selectedVariant = variants
          .where((v) => v['id']?.toString() == _selectedVariantId)
          .firstOrNull;
      if (selectedVariant == null) {
        setState(() {
          _validationError = isAr
              ? 'يرجى اختيار الحجم أو النوع لهذا المنتج'
              : 'Please select a variant for this product';
        });
        return null;
      }
    }

    final groups = _activeOptionGroupsOf(p);
    final selectedOptionsList = <Map<String, dynamic>>[];
    for (final g in groups) {
      final opts = (g['options'] as List).cast<Map<String, dynamic>>();
      final picked = opts
          .where((o) => _selectedOptionIds.contains(o['id']?.toString()))
          .toList();
      final isReq = g['isRequired'] == true;
      final minSel = (g['minSelect'] as num?)?.toInt() ?? 0;
      final maxSel = (g['maxSelect'] as num?)?.toInt() ?? 99;
      final requiredMin = isReq ? (minSel < 1 ? 1 : minSel) : minSel;
      final gName = isAr && (g['nameAr']?.toString().trim().isNotEmpty ?? false)
          ? g['nameAr'].toString().trim()
          : (g['name']?.toString().trim() ?? '');
      if (picked.length < requiredMin) {
        setState(() {
          _validationError = isAr
              ? 'يرجى اختيار $requiredMin على الأقل من "$gName"'
              : 'Select at least $requiredMin option(s) from "$gName"';
        });
        return null;
      }
      if (picked.length > maxSel) {
        setState(() {
          _validationError = isAr
              ? 'الحد الأقصى للاختيار من "$gName" هو $maxSel'
              : 'Select at most $maxSel option(s) from "$gName"';
        });
        return null;
      }
      for (final o in picked) {
        selectedOptionsList.add({
          'id': o['id']?.toString(),
          'name': o['name']?.toString() ?? '',
          'nameAr': o['nameAr']?.toString() ?? o['name']?.toString() ?? '',
          'priceAdded': (o['priceAdded'] as num?)?.round() ?? 0,
        });
      }
    }

    final price = int.tryParse(_catalogPriceController.text.trim());
    if (price == null || price < 0) {
      setState(() {
        _validationError = isAr
            ? 'أدخل سعراً صحيحاً للمنتج'
            : 'Please enter a valid integer price';
      });
      return null;
    }

    final pName = p['name']?.toString().trim() ?? '';
    final pNameAr = p['nameAr']?.toString().trim().isNotEmpty == true
        ? p['nameAr'].toString().trim()
        : pName;
    final img = (selectedVariant?['imageUrl'] ?? p['imageUrl'] ?? p['image'])
        ?.toString()
        .trim();

    return _OfferDraftItem(
      productId: p['id']?.toString(),
      variantId: selectedVariant?['id']?.toString(),
      variantName: selectedVariant?['name']?.toString(),
      variantNameAr: (selectedVariant?['nameAr']?.toString().trim().isNotEmpty ==
              true)
          ? selectedVariant!['nameAr'].toString().trim()
          : selectedVariant?['name']?.toString(),
      optionIds: selectedOptionsList
          .map((o) => o['id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toList(),
      options: selectedOptionsList,
      selectedUnit: _selectedUnit,
      name: pName,
      nameAr: pNameAr,
      price: price,
      quantity: _catalogQty,
      description: _catalogNoteController.text.trim().isNotEmpty
          ? _catalogNoteController.text.trim()
          : null,
      imageUrl: img != null && img.isNotEmpty ? img : null,
      isCustomTotal: false,
    );
  }

  _OfferDraftItem? _buildCustomDraft(bool isAr) {
    final price = int.tryParse(_customPriceController.text.trim());
    if (price == null || price <= 0) {
      setState(() {
        _validationError = isAr
            ? 'أدخل سعراً صحيحاً أكبر من صفر'
            : 'Please enter a valid price greater than 0';
      });
      return null;
    }

    final rawName = _customNameController.text.trim();
    final name = rawName.isNotEmpty ? rawName : 'إجمالي الطلب';
    return _OfferDraftItem(
      productId: null,
      name: name,
      nameAr: name,
      price: price,
      quantity: _customQty,
      description: _customNotesController.text.trim().isNotEmpty
          ? _customNotesController.text.trim()
          : null,
      imageFile: _customImageFile,
      isCustomTotal: true,
    );
  }

  void _addCurrentToOffer(bool isAr) {
    if (_offerItems.length >= 30) {
      setState(() {
        _validationError = isAr
            ? 'الحد الأقصى 30 صنفاً في العرض الواحد'
            : 'Maximum 30 items per offer';
      });
      return;
    }
    final draft =
        _isCustomMode ? _buildCustomDraft(isAr) : _buildCatalogDraft(isAr);
    if (draft == null) return;

    setState(() {
      _offerItems.add(draft);
      _validationError = null;
      if (_isCustomMode) {
        _customNameController.clear();
        _customPriceController.clear();
        _customNotesController.clear();
        _customQty = 1;
        _customImageFile = null;
        _customImageBytes = null;
      } else {
        _selectedOptionIds.clear();
        _catalogQty = 1;
        _catalogNoteController.clear();
      }
    });
  }

  int get _grandTotal =>
      _offerItems.fold<int>(0, (sum, item) => sum + item.lineTotal);

  void _submitOffer(bool isAr) {
    final itemsToSend = List<_OfferDraftItem>.from(_offerItems);
    if (itemsToSend.isEmpty) {
      final draft =
          _isCustomMode ? _buildCustomDraft(isAr) : _buildCatalogDraft(isAr);
      if (draft == null) return;
      itemsToSend.add(draft);
    }

    final totalPrice =
        itemsToSend.fold<int>(0, (sum, item) => sum + item.lineTotal);
    final single = itemsToSend.length == 1 ? itemsToSend.first : null;
    Navigator.pop(context, {
      'isBundleOffer': true,
      'totalPrice': totalPrice,
      'notes': _offerNotesController.text.trim(),
      if (single != null) ...{
        'isCustomTotal': single.isCustomTotal,
        'productId': single.productId,
        'name': single.name,
        'nameAr': single.nameAr,
        'basePrice': single.unitTotal,
        'description': single.description ?? '',
      },
      'items': itemsToSend
          .map(
            (it) => {
              if (it.productId != null) 'productId': it.productId,
              if (it.variantId != null) 'variantId': it.variantId,
              if (it.variantName != null) 'variantName': it.variantName,
              if (it.variantNameAr != null) 'variantNameAr': it.variantNameAr,
              if (it.optionIds.isNotEmpty) 'optionIds': it.optionIds,
              if (it.options.isNotEmpty) 'options': it.options,
              'selectedUnit': it.selectedUnit,
              'name': it.name,
              'nameAr': it.nameAr,
              'price': it.price,
              'quantity': it.quantity,
              'unitTotal': it.unitTotal,
              'lineTotal': it.lineTotal,
              if (it.description != null) 'description': it.description,
              if (it.description != null) 'descriptionAr': it.description,
              if (it.imageUrl != null) 'imageUrl': it.imageUrl,
              if (it.imageFile != null) 'imageFile': it.imageFile,
              'isCustomTotal': it.isCustomTotal,
            },
          )
          .toList(),
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final egp = isAr ? 'ج.م' : 'EGP';

    final filteredProducts = _searchQuery.trim().isEmpty
        ? _products
        : _products.where((p) {
            final q = _searchQuery.trim().toLowerCase();
            final n = (p['name']?.toString() ?? '').toLowerCase();
            final nAr = (p['nameAr']?.toString() ?? '').toLowerCase();
            return n.contains(q) || nAr.contains(q);
          }).toList();

    return AppDialog(
      maxWidth: 620,
      scrollableBody: false,
      header: AppDialogHeader(
        icon: LucideIcons.shoppingBag,
        title: isAr ? 'إنشاء عرض طلب للعميل' : l10n.createOrderOffer,
        subtitle: l10n.vendor(widget.vendorName),
        onClose: () => Navigator.pop(context),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Live Offer Basket Summary ──────────────────────────────────
          if (_offerItems.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        LucideIcons.shoppingCart,
                        size: 16,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isAr
                              ? 'الأصناف المضافة للعرض (${_offerItems.length})'
                              : 'Items in Offer (${_offerItems.length})',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      Text(
                        '$_grandTotal $egp',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: AppColors.primary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._offerItems.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final it = entry.value;
                    final title = isAr ? it.nameAr : it.name;
                    final vLabel = isAr ? it.variantNameAr : it.variantName;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: theme.cardColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppDialogStyles.borderColor(context),
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${it.quantity}×',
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$title${vLabel != null && vLabel.isNotEmpty ? ' ($vLabel)' : ''}${it.selectedUnit == 'strip' ? (isAr ? ' • شريط' : ' • Strip') : ''}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (it.options.isNotEmpty)
                                  Text(
                                    it.options
                                        .map((o) =>
                                            '+ ${isAr ? (o['nameAr'] ?? o['name']) : o['name']}')
                                        .join('، '),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.65),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${it.lineTotal} $egp',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 4),
                          InkWell(
                            onTap: () =>
                                setState(() => _offerItems.removeAt(idx)),
                            borderRadius: BorderRadius.circular(20),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                LucideIcons.trash2,
                                size: 15,
                                color: AppColors.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // ── Mode Switcher ──────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppDialogStyles.subtleSurfaceColor(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppDialogStyles.borderColor(context)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _buildModeTab(
                    label: isAr ? 'من القائمة' : 'From Menu',
                    icon: LucideIcons.utensils,
                    selected: !_isCustomMode,
                    onTap: () => setState(() {
                      _isCustomMode = false;
                      _validationError = null;
                    }),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _buildModeTab(
                    label: isAr ? 'منتج غير بالقائمة' : 'Unlisted Item',
                    icon: LucideIcons.receipt,
                    selected: _isCustomMode,
                    onTap: () => setState(() {
                      _isCustomMode = true;
                      _validationError = null;
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          if (_validationError != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.error.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColors.error.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.circleAlert,
                    size: 16,
                    color: AppColors.error,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _validationError!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],

          // ── Tab Body ───────────────────────────────────────────────────
          if (!_isCustomMode)
            _buildCatalogSection(isAr, egp, theme, filteredProducts)
          else
            _buildCustomSection(isAr, egp, theme),

          const SizedBox(height: 12),

          // Add another item button
          OutlinedButton.icon(
            onPressed: () => _addCurrentToOffer(isAr),
            icon: const Icon(LucideIcons.plusCircle, size: 17),
            label: Text(
              isAr
                  ? 'إضافة هذا الصنف إلى العرض (لإضافة أصناف/متغيرات أخرى)'
                  : 'Add to Offer (to add more products / variants)',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),

          if (_offerItems.isNotEmpty) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _offerNotesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: isAr
                    ? 'ملاحظة عامة للعميل (اختياري)'
                    : 'General Offer Note (optional)',
                prefixIcon: const Icon(LucideIcons.messageSquare, size: 18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ],
        ),
      ),
      footer: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(l10n.cancel),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton.icon(
              onPressed: () => _submitOffer(isAr),
              icon: const Icon(LucideIcons.send, size: 16),
              label: Text(
                _offerItems.isNotEmpty
                    ? (isAr
                        ? 'إرسال العرض ($_grandTotal $egp)'
                        : 'Send Offer ($_grandTotal $egp)')
                    : (isAr ? 'إرسال العرض' : 'Send Offer'),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildModeTab({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.black : Colors.grey,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.black : Colors.grey,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCatalogSection(
    bool isAr,
    String egp,
    ThemeData theme,
    List<Map<String, dynamic>> filteredProducts,
  ) {
    if (_isLoadingCatalog) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_products.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppDialogStyles.subtleSurfaceColor(context),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          isAr
              ? 'لا توجد منتجات نشطة في القائمة. استخدم تبويب "منتج غير بالقائمة".'
              : 'No active menu products found. Use the "Unlisted Item" tab.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      );
    }

    final selected = _selectedProduct;
    final variants =
        selected != null ? _activeVariantsOf(selected) : const <Map<String, dynamic>>[];
    final optionGroups =
        selected != null ? _activeOptionGroupsOf(selected) : const <Map<String, dynamic>>[];
    final sellByStrip = selected != null &&
        selected['sellByStrip'] == true &&
        ((selected['stripsPerPackage'] as num?)?.toInt() ?? 0) >= 2;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Search box
        TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _searchQuery = v),
          decoration: InputDecoration(
            hintText: isAr ? 'ابحث عن منتج...' : 'Search menu products...',
            prefixIcon: const Icon(LucideIcons.search, size: 18),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Product horizontal/vertical compact list
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 175),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppDialogStyles.borderColor(context)),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: filteredProducts.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: AppDialogStyles.borderColor(context),
              ),
              itemBuilder: (context, index) {
                final p = filteredProducts[index];
                final pid = p['id']?.toString();
                final isSelected = selected?['id']?.toString() == pid;
                final pName = isAr &&
                        (p['nameAr']?.toString().trim().isNotEmpty ?? false)
                    ? p['nameAr'].toString().trim()
                    : (p['name']?.toString().trim() ?? '');
                final hasVars = p['hasVariants'] == true ||
                    (p['variants'] is List && (p['variants'] as List).isNotEmpty);
                final price = (p['basePrice'] as num?)?.round();

                return InkWell(
                  onTap: () => _selectCatalogProduct(p),
                  child: Container(
                    color: isSelected
                        ? AppColors.primary.withValues(alpha: 0.12)
                        : null,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isSelected
                              ? LucideIcons.circleCheck
                              : LucideIcons.package,
                          size: 17,
                          color: isSelected
                              ? AppColors.primary
                              : theme.colorScheme.onSurface
                                  .withValues(alpha: 0.5),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            pName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                        if (hasVars) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isAr ? 'متغيرات' : 'Variants',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.blue,
                              ),
                            ),
                          ),
                        ],
                        if (price != null) ...[
                          const SizedBox(width: 8),
                          Text(
                            '$price $egp',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        // Selected product configurator (variants, options, strip, qty, price)
        if (selected != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppDialogStyles.subtleSurfaceColor(context),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppDialogStyles.borderColor(context)),
            ),
            child: _isLoadingProductDetail
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Variants
                      if (variants.isNotEmpty) ...[
                        Text(
                          isAr ? 'اختر المتغير / الحجم *' : 'Select Variant *',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: variants.map((v) {
                            final vId = v['id']?.toString();
                            final picked = _selectedVariantId == vId;
                            final vName = isAr &&
                                    (v['nameAr']?.toString().trim().isNotEmpty ??
                                        false)
                                ? v['nameAr'].toString().trim()
                                : (v['name']?.toString().trim() ?? '');
                            final vPrice = (v['basePrice'] as num?)?.round() ?? 0;
                            return ChoiceChip(
                              label: Text('$vName • $vPrice $egp'),
                              selected: picked,
                              selectedColor:
                                  AppColors.primary.withValues(alpha: 0.25),
                              onSelected: (_) {
                                setState(() {
                                  _selectedVariantId = vId;
                                  _selectedOptionIds.clear();
                                  _syncCatalogPriceField();
                                  _validationError = null;
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Option Groups
                      for (final g in optionGroups) ...[
                        Builder(
                          builder: (context) {
                            final gName = isAr &&
                                    (g['nameAr']?.toString().trim().isNotEmpty ??
                                        false)
                                ? g['nameAr'].toString().trim()
                                : (g['name']?.toString().trim() ?? '');
                            final isReq = g['isRequired'] == true;
                            final maxSel =
                                (g['maxSelect'] as num?)?.toInt() ?? 99;
                            final opts = (g['options'] as List)
                                .cast<Map<String, dynamic>>();
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        gName,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        isReq
                                            ? (isAr ? '(مطلوب)' : '(Required)')
                                            : (isAr
                                                ? '(اختياري)'
                                                : '(Optional)'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: isReq
                                              ? AppColors.error
                                              : Colors.grey,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: opts.map((o) {
                                      final oId = o['id']?.toString() ?? '';
                                      final oName = isAr &&
                                              (o['nameAr']
                                                      ?.toString()
                                                      .trim()
                                                      .isNotEmpty ??
                                                  false)
                                          ? o['nameAr'].toString().trim()
                                          : (o['name']?.toString().trim() ??
                                              '');
                                      final addPrice =
                                          (o['priceAdded'] as num?)?.round() ??
                                              0;
                                      final isPicked =
                                          _selectedOptionIds.contains(oId);
                                      return FilterChip(
                                        label: Text(
                                          addPrice > 0
                                              ? '$oName (+$addPrice $egp)'
                                              : oName,
                                        ),
                                        selected: isPicked,
                                        selectedColor: AppColors.primary
                                            .withValues(alpha: 0.22),
                                        onSelected: (val) {
                                          setState(() {
                                            if (val) {
                                              if (maxSel == 1) {
                                                for (final other in opts) {
                                                  _selectedOptionIds.remove(
                                                    other['id']?.toString(),
                                                  );
                                                }
                                              }
                                              _selectedOptionIds.add(oId);
                                            } else {
                                              _selectedOptionIds.remove(oId);
                                            }
                                            _validationError = null;
                                          });
                                        },
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],

                      // Package vs Strip toggle
                      if (sellByStrip) ...[
                        Row(
                          children: [
                            Text(
                              isAr ? 'الوحدة:' : 'Unit:',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(width: 10),
                            ChoiceChip(
                              label: Text(isAr ? 'علبة' : 'Package'),
                              selected: _selectedUnit == 'package',
                              onSelected: (_) => setState(() {
                                _selectedUnit = 'package';
                                _syncCatalogPriceField();
                              }),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: Text(isAr ? 'شريط' : 'Strip'),
                              selected: _selectedUnit == 'strip',
                              onSelected: (_) => setState(() {
                                _selectedUnit = 'strip';
                                _syncCatalogPriceField();
                              }),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],

                      // Price + Quantity Row
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _catalogPriceController,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: isAr
                                    ? 'سعر الوحدة ($egp)'
                                    : 'Unit Price ($egp)',
                                isDense: true,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          _buildQtyStepper(
                            value: _catalogQty,
                            onChanged: (v) => setState(() => _catalogQty = v),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _catalogNoteController,
                        decoration: InputDecoration(
                          labelText: isAr
                              ? 'ملاحظة على الصنف (اختياري)'
                              : 'Item note (optional)',
                          isDense: true,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ],
    );
  }

  Widget _buildCustomSection(bool isAr, String egp, ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _customNameController,
          decoration: InputDecoration(
            labelText: isAr
                ? 'اسم الصنف (اختياري - الافتراضي إجمالي الطلب)'
                : 'Item name (optional - defaults to Order Total)',
            prefixIcon: const Icon(LucideIcons.tag, size: 18),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _customPriceController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isAr ? 'السعر ($egp) *' : 'Price ($egp) *',
                  prefixIcon: const Icon(LucideIcons.banknote, size: 18),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            _buildQtyStepper(
              value: _customQty,
              onChanged: (v) => setState(() => _customQty = v),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _customNotesController,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: isAr
                ? 'تفاصيل أو ملاحظات (اختياري)'
                : 'Details / Notes (optional)',
            prefixIcon: const Icon(LucideIcons.fileText, size: 18),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          onTap: _pickCustomImage,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppDialogStyles.subtleSurfaceColor(context),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppDialogStyles.borderColor(context)),
            ),
            child: Row(
              children: [
                if (_customImageBytes != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: kIsWeb
                        ? Image.memory(
                            _customImageBytes!,
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          )
                        : Image.file(
                            File(_customImageFile!.path),
                            width: 44,
                            height: 44,
                            fit: BoxFit.cover,
                          ),
                  )
                else
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      LucideIcons.imagePlus,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _customImageFile != null
                        ? (isAr ? 'تغيير الصورة' : 'Change Photo')
                        : (isAr
                            ? 'إرفاق صورة (اختياري)'
                            : 'Attach Photo (optional)'),
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_customImageFile != null)
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () => setState(() {
                      _customImageFile = null;
                      _customImageBytes = null;
                    }),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildQtyStepper({
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppDialogStyles.borderColor(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: value > 1 ? () => onChanged(value - 1) : null,
            icon: const Icon(LucideIcons.minus, size: 15),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 38),
            padding: EdgeInsets.zero,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              '$value',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            onPressed: value < 99 ? () => onChanged(value + 1) : null,
            icon: const Icon(LucideIcons.plus, size: 15),
            constraints: const BoxConstraints(minWidth: 34, minHeight: 38),
            padding: EdgeInsets.zero,
          ),
        ],
      ),
    );
  }
}

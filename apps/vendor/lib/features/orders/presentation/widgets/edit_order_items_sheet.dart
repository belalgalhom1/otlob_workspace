import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/features/orders/presentation/orders_provider.dart';

class _NewOrderItemDraft {
  final String? productId;
  final String? variantId;
  final String? variantName;
  final List<String> optionIds;
  final List<String> optionLabels;
  final String selectedUnit;
  final String displayName;
  final int basePrice;
  final int optionsTotal;
  final int quantity;
  final String? specialRequest;

  const _NewOrderItemDraft({
    this.productId,
    this.variantId,
    this.variantName,
    this.optionIds = const [],
    this.optionLabels = const [],
    this.selectedUnit = 'package',
    required this.displayName,
    required this.basePrice,
    this.optionsTotal = 0,
    required this.quantity,
    this.specialRequest,
  });

  int get unitPrice => basePrice + optionsTotal;
  int get totalPrice => unitPrice * quantity;

  AddVendorOrderItemDto toDto() {
    return AddVendorOrderItemDto((b) {
      if (productId != null && productId!.isNotEmpty) {
        b.productId = productId;
      } else {
        b.customName = displayName;
        b.customPrice = basePrice;
      }
      if (variantId != null && variantId!.isNotEmpty) {
        b.variantId = variantId;
      }
      if (optionIds.isNotEmpty) {
        b.optionIds.replace(optionIds);
      }
      b.quantity = quantity;
      b.selectedUnit = AddVendorOrderItemDtoSelectedUnitEnum.valueOf(
        selectedUnit == 'strip' ? 'strip' : 'package',
      );
      if (specialRequest != null && specialRequest!.trim().isNotEmpty) {
        b.specialRequest = specialRequest!.trim();
      }
    });
  }
}

/// Interactive sheet allowing a vendor/admin to edit items on an active
/// order fulfillment before driver pickup:
/// - increase / decrease quantities
/// - mark unavailable / remove items
/// - replace / substitute unavailable items with catalog (variant/options) or custom items
/// - add new catalog or custom items
/// - notify the customer in the order chat or jump straight to Order Chat
class EditOrderItemsSheet extends ConsumerStatefulWidget {
  final String orderId;
  final String orderNumber;
  final String fulfillmentId;
  final String vendorId;
  final String storeName;
  final List<Map<String, dynamic>> activeItems;
  final bool isArabic;
  final VoidCallback? onOpenOrderChat;

  const EditOrderItemsSheet({
    super.key,
    required this.orderId,
    required this.orderNumber,
    required this.fulfillmentId,
    required this.vendorId,
    required this.storeName,
    required this.activeItems,
    required this.isArabic,
    this.onOpenOrderChat,
  });

  @override
  ConsumerState<EditOrderItemsSheet> createState() =>
      _EditOrderItemsSheetState();
}

class _EditOrderItemsSheetState extends ConsumerState<EditOrderItemsSheet> {
  final Map<String, int> _editedQuantities = {};
  final Set<String> _removedItemIds = {};
  final Map<String, _NewOrderItemDraft> _replacementsByItemId = {};
  final List<_NewOrderItemDraft> _addedItems = [];

  final TextEditingController _noteController = TextEditingController();
  bool _notifyInChat = true;
  bool _isSaving = false;
  String? _errorText;

  // Catalog cache shared across Add/Replace pickers in this session
  List<Map<String, dynamic>>? _catalogProducts;
  final Map<String, Map<String, dynamic>> _productDetailCache = {};

  @override
  void initState() {
    super.initState();
    for (final it in widget.activeItems) {
      final id = it['id']?.toString();
      if (id != null && id.isNotEmpty) {
        final q = int.tryParse((it['quantity'] ?? 1).toString()) ?? 1;
        _editedQuantities[id] = q < 1 ? 1 : q;
      }
    }
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  int _origQtyOf(Map<String, dynamic> it) =>
      int.tryParse((it['quantity'] ?? 1).toString()) ?? 1;

  int _unitPriceOf(Map<String, dynamic> it) =>
      (num.tryParse((it['unitPrice'] ?? 0).toString()) ?? 0).round();

  int get _originalSubtotal => widget.activeItems.fold<int>(
        0,
        (sum, it) =>
            sum +
            (num.tryParse((it['totalPrice'] ?? 0).toString()) ??
                    (_unitPriceOf(it) * _origQtyOf(it)))
                .round(),
      );

  int get _projectedSubtotal {
    int total = 0;
    for (final it in widget.activeItems) {
      final id = it['id']?.toString() ?? '';
      if (_removedItemIds.contains(id)) continue;
      if (_replacementsByItemId.containsKey(id)) {
        total += _replacementsByItemId[id]!.totalPrice;
      } else {
        final q = _editedQuantities[id] ?? _origQtyOf(it);
        total += _unitPriceOf(it) * q;
      }
    }
    for (final add in _addedItems) {
      total += add.totalPrice;
    }
    return total;
  }

  int get _survivingCount {
    int count = 0;
    for (final it in widget.activeItems) {
      final id = it['id']?.toString() ?? '';
      if (!_removedItemIds.contains(id)) count++;
    }
    count += _addedItems.length;
    return count;
  }

  bool get _hasChanges {
    if (_removedItemIds.isNotEmpty ||
        _replacementsByItemId.isNotEmpty ||
        _addedItems.isNotEmpty) {
      return true;
    }
    for (final it in widget.activeItems) {
      final id = it['id']?.toString() ?? '';
      if ((_editedQuantities[id] ?? _origQtyOf(it)) != _origQtyOf(it)) {
        return true;
      }
    }
    return false;
  }

  Future<List<Map<String, dynamic>>> _loadCatalog() async {
    if (_catalogProducts != null) return _catalogProducts!;
    final res = await ref.read(adminVendorsRepositoryProvider).getProducts(
          widget.vendorId,
          limit: 150,
          includeInactive: false,
        );
    final raw = (res is Map)
        ? (res['products'] ?? res['items'] ?? const [])
        : (res is List ? res : const []);
    _catalogProducts = (raw as List)
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((p) => p['isActive'] != false)
        .toList();
    return _catalogProducts!;
  }

  Future<Map<String, dynamic>?> _loadProductDetail(String productId) async {
    if (_productDetailCache.containsKey(productId)) {
      return _productDetailCache[productId];
    }
    final detail = await ref.read(adminVendorsRepositoryProvider).getVendorProduct(
          widget.vendorId,
          productId,
          includeInactive: false,
        );
    if (detail is Map) {
      final map = Map<String, dynamic>.from(detail);
      _productDetailCache[productId] = map;
      return map;
    }
    return null;
  }

  Future<void> _openItemPicker({
    String? replacingOrderItemId,
    String? replacingItemName,
  }) async {
    final picked = await showDialog<_NewOrderItemDraft>(
      context: context,
      builder: (ctx) => _VendorCatalogItemPickerDialog(
        isArabic: widget.isArabic,
        title: replacingOrderItemId != null
            ? (widget.isArabic
                ? 'اختر البديل لـ "$replacingItemName"'
                : 'Choose Substitute for "$replacingItemName"')
            : (widget.isArabic ? 'إضافة صنف للطلب' : 'Add Item to Order'),
        loadCatalog: _loadCatalog,
        loadDetail: _loadProductDetail,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _errorText = null;
      if (replacingOrderItemId != null) {
        _removedItemIds.remove(replacingOrderItemId);
        _replacementsByItemId[replacingOrderItemId] = picked;
      } else {
        _addedItems.add(picked);
      }
    });
  }

  Future<void> _saveChanges() async {
    final isAr = widget.isArabic;
    if (!_hasChanges) {
      setState(() {
        _errorText = isAr
            ? 'لم تقم بأي تعديل على الأصناف بعد'
            : 'No item changes made yet';
      });
      return;
    }
    if (_survivingCount <= 0) {
      setState(() {
        _errorText = isAr
            ? 'لا يمكن حذف جميع الأصناف. استخدم زر رفض الطلب بدلاً من ذلك.'
            : 'Cannot remove all items. Please reject the store portion instead.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final updateList = <UpdateOrderItemQuantityDto>[];
      for (final it in widget.activeItems) {
        final id = it['id']?.toString() ?? '';
        if (id.isEmpty ||
            _removedItemIds.contains(id) ||
            _replacementsByItemId.containsKey(id)) {
          continue;
        }
        final orig = _origQtyOf(it);
        final next = _editedQuantities[id] ?? orig;
        if (next != orig) {
          updateList.add(
            UpdateOrderItemQuantityDto(
              (b) => b
                ..orderItemId = id
                ..quantity = next,
            ),
          );
        }
      }

      final replaceList = _replacementsByItemId.entries
          .map(
            (e) => ReplaceVendorOrderItemDto(
              (b) => b
                ..orderItemId = e.key
                ..replacement = e.value.toDto().toBuilder(),
            ),
          )
          .toList();

      final addList = _addedItems.map((d) => d.toDto()).toList();
      final noteText = _noteController.text.trim();

      final dto = EditVendorOrderItemsDto((b) {
        if (updateList.isNotEmpty) {
          b.updateItems.replace(updateList);
        }
        if (_removedItemIds.isNotEmpty) {
          b.removeItemIds.replace(_removedItemIds);
        }
        if (replaceList.isNotEmpty) {
          b.replaceItems.replace(replaceList);
        }
        if (addList.isNotEmpty) {
          b.addItems.replace(addList);
        }
        if (noteText.isNotEmpty) {
          b.note = noteText;
        }
        b.notifyInChat = _notifyInChat;
      });

      final updatedOrder = await ref
          .read(ordersProvider.notifier)
          .editFulfillmentItems(widget.fulfillmentId, dto);

      if (!mounted) return;
      Navigator.pop(context, updatedOrder);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorText = ErrorUtils.translate(context, e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isArabic;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final egp = isAr ? 'ج.م' : 'EGP';
    final delta = _projectedSubtotal - _originalSubtotal;

    return Material(
      color: theme.scaffoldBackgroundColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark ? Colors.white24 : Colors.grey.shade300,
              borderRadius: BorderRadius.circular(10),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.pencil,
                    color: AppColors.primary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAr ? 'تعديل أصناف الطلب' : 'Edit Order Items',
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '${widget.storeName} • #${widget.orderNumber}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.onOpenOrderChat != null)
                  TextButton.icon(
                    onPressed: _isSaving
                        ? null
                        : () {
                            Navigator.pop(context);
                            widget.onOpenOrderChat!();
                          },
                    icon: const Icon(LucideIcons.messageSquare, size: 15),
                    label: Text(
                      isAr ? 'محادثة العميل' : 'Chat',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                    ),
                  ),
                IconButton(
                  onPressed: _isSaving ? null : () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 20),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Scrollable body
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorText != null) ...[
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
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
                              _errorText!,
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
                  ],

                  // Existing Items List
                  ...widget.activeItems.map((it) {
                    final id = it['id']?.toString() ?? '';
                    final pName = it['productName']?.toString() ?? '';
                    final vName = it['variantName']?.toString();
                    final unitPrice = _unitPriceOf(it);
                    final origQty = _origQtyOf(it);
                    final curQty = _editedQuantities[id] ?? origQty;
                    final isRemoved = _removedItemIds.contains(id);
                    final replacement = _replacementsByItemId[id];

                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isRemoved
                            ? AppColors.error.withValues(alpha: 0.05)
                            : replacement != null
                                ? Colors.amber.withValues(alpha: 0.07)
                                : theme.cardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isRemoved
                              ? AppColors.error.withValues(alpha: 0.3)
                              : replacement != null
                                  ? Colors.amber.withValues(alpha: 0.45)
                                  : theme.dividerColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$pName${vName != null && vName.isNotEmpty ? ' ($vName)' : ''}',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        decoration: (isRemoved ||
                                                replacement != null)
                                            ? TextDecoration.lineThrough
                                            : null,
                                        color: (isRemoved ||
                                                replacement != null)
                                            ? theme.colorScheme.onSurface
                                                .withValues(alpha: 0.5)
                                            : null,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '$unitPrice $egp × $curQty = ${unitPrice * curQty} $egp',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: theme.colorScheme.onSurface
                                            .withValues(alpha: 0.65),
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!isRemoved && replacement == null) ...[
                                _buildMiniQtyStepper(
                                  value: curQty,
                                  onChanged: (v) => setState(() {
                                    _editedQuantities[id] = v;
                                    _errorText = null;
                                  }),
                                ),
                              ],
                            ],
                          ),

                          // Replacement preview card
                          if (replacement != null) ...[
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color:
                                      AppColors.success.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    LucideIcons.refreshCw,
                                    size: 14,
                                    color: AppColors.success,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${isAr ? 'البديل:' : 'Substitute:'} ${replacement.quantity}× ${replacement.displayName}${replacement.variantName != null ? ' (${replacement.variantName})' : ''}',
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.success,
                                          ),
                                        ),
                                        if (replacement.optionLabels.isNotEmpty)
                                          Text(
                                            replacement.optionLabels
                                                .map((o) => '+ $o')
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
                                  Text(
                                    '${replacement.totalPrice} $egp',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w800,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],

                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (isRemoved)
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    _removedItemIds.remove(id);
                                    _errorText = null;
                                  }),
                                  icon: const Icon(LucideIcons.undo2, size: 14),
                                  label: Text(
                                    isAr ? 'تراجع عن الحذف' : 'Undo Remove',
                                  ),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                )
                              else if (replacement != null)
                                TextButton.icon(
                                  onPressed: () => setState(() {
                                    _replacementsByItemId.remove(id);
                                    _errorText = null;
                                  }),
                                  icon: const Icon(LucideIcons.undo2, size: 14),
                                  label: Text(
                                    isAr
                                        ? 'إلغاء الاستبدال'
                                        : 'Cancel Substitute',
                                  ),
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                )
                              else ...[
                                OutlinedButton.icon(
                                  onPressed: () => _openItemPicker(
                                    replacingOrderItemId: id,
                                    replacingItemName: pName,
                                  ),
                                  icon: const Icon(
                                    LucideIcons.arrowLeftRight,
                                    size: 13.5,
                                  ),
                                  label: Text(
                                    isAr ? 'استبدال بصنف آخر' : 'Replace Item',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: Colors.amber.shade800,
                                    side: BorderSide(
                                      color: Colors.amber.shade700
                                          .withValues(alpha: 0.6),
                                    ),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => setState(() {
                                    _removedItemIds.add(id);
                                    _errorText = null;
                                  }),
                                  icon: const Icon(
                                    LucideIcons.trash2,
                                    size: 13.5,
                                  ),
                                  label: Text(
                                    isAr ? 'غير متوفر' : 'Unavailable',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: AppColors.error,
                                    side: BorderSide(
                                      color: AppColors.error
                                          .withValues(alpha: 0.5),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    );
                  }),

                  // Newly Added Items
                  if (_addedItems.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      isAr ? 'أصناف جديدة مضافة' : 'Newly Added Items',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ..._addedItems.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final add = entry.value;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: AppColors.success.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.success.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${add.quantity}×',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.success,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${add.displayName}${add.variantName != null ? ' (${add.variantName})' : ''}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (add.optionLabels.isNotEmpty)
                                    Text(
                                      add.optionLabels
                                          .map((o) => '+ $o')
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
                            Text(
                              '${add.totalPrice} $egp',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  setState(() => _addedItems.removeAt(idx)),
                              icon: const Icon(
                                LucideIcons.x,
                                size: 16,
                                color: AppColors.error,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],

                  // Add New Item CTA
                  const SizedBox(height: 6),
                  OutlinedButton.icon(
                    onPressed: _isSaving ? null : () => _openItemPicker(),
                    icon: const Icon(LucideIcons.plusCircle, size: 17),
                    label: Text(
                      isAr ? 'إضافة صنف جديد للطلب' : 'Add New Item to Order',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(color: AppColors.primary),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),
                  TextField(
                    controller: _noteController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: isAr
                          ? 'ملاحظة للعميل (مثال: الصنف غير متوفر وتم استبداله)'
                          : 'Note to Customer (e.g., item unavailable, substituted)',
                      prefixIcon: const Icon(LucideIcons.messageSquare, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: _notifyInChat,
                    onChanged: (v) => setState(() => _notifyInChat = v),
                    title: Text(
                      isAr
                          ? 'إرسال ملخص التعديلات تلقائياً في محادثة الطلب'
                          : 'Post modification summary automatically in Order Chat',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Sticky Footer with subtotal delta + save button
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            decoration: BoxDecoration(
              color: theme.cardColor,
              border: Border(
                top: BorderSide(
                  color: theme.dividerColor.withValues(alpha: 0.4),
                ),
              ),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          isAr ? 'إجمالي أصناف المتجر:' : 'Store Items Subtotal:',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (delta != 0) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: (delta > 0
                                        ? Colors.amber
                                        : AppColors.success)
                                    .withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${delta > 0 ? '+' : ''}$delta $egp',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: delta > 0
                                      ? Colors.amber.shade800
                                      : AppColors.success,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                          ],
                          Text(
                            '$_projectedSubtotal $egp',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: AppColors.primary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveChanges,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 17,
                              height: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.black,
                              ),
                            )
                          : const Icon(LucideIcons.check, size: 17),
                      label: Text(
                        isAr
                            ? 'حفظ التعديلات وإشعار العميل'
                            : 'Save Changes & Notify Customer',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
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
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildMiniQtyStepper({
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: value > 1 ? () => onChanged(value - 1) : null,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(
                LucideIcons.minus,
                size: 14,
                color: value > 1 ? null : Colors.grey.withValues(alpha: 0.4),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Text(
              '$value',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          InkWell(
            onTap: value < 99 ? () => onChanged(value + 1) : null,
            child: const Padding(
              padding: EdgeInsets.all(6),
              child: Icon(LucideIcons.plus, size: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _VendorCatalogItemPickerDialog extends StatefulWidget {
  final bool isArabic;
  final String title;
  final Future<List<Map<String, dynamic>>> Function() loadCatalog;
  final Future<Map<String, dynamic>?> Function(String productId) loadDetail;

  const _VendorCatalogItemPickerDialog({
    required this.isArabic,
    required this.title,
    required this.loadCatalog,
    required this.loadDetail,
  });

  @override
  State<_VendorCatalogItemPickerDialog> createState() =>
      _VendorCatalogItemPickerDialogState();
}

class _VendorCatalogItemPickerDialogState
    extends State<_VendorCatalogItemPickerDialog> {
  bool _customMode = false;
  bool _loading = true;
  bool _loadingDetail = false;
  List<Map<String, dynamic>> _products = [];
  String _search = '';
  Map<String, dynamic>? _selectedProduct;
  String? _selectedVariantId;
  final Set<String> _selectedOptionIds = {};
  String _selectedUnit = 'package';
  int _qty = 1;
  final TextEditingController _customNameCtrl = TextEditingController();
  final TextEditingController _customPriceCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _customNameCtrl.dispose();
    _customPriceCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final list = await widget.loadCatalog();
      if (mounted) {
        setState(() {
          _products = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _variantsOf(Map<String, dynamic> p) {
    final raw = p['variants'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((v) => v['isActive'] != false)
        .toList();
  }

  List<Map<String, dynamic>> _optionGroupsOf(Map<String, dynamic> p) {
    final groups = <Map<String, dynamic>>[];
    void collect(dynamic raw) {
      if (raw is! List) return;
      for (final g in raw) {
        if (g is Map) {
          final m = Map<String, dynamic>.from(g);
          final opts = (m['options'] is List)
              ? (m['options'] as List)
                  .whereType<Map>()
                  .map((o) => Map<String, dynamic>.from(o))
                  .where((o) => o['isActive'] != false)
                  .toList()
              : const <Map<String, dynamic>>[];
          if (opts.isNotEmpty) groups.add({...m, 'options': opts});
        }
      }
    }

    collect(p['optionGroups']);
    if (_selectedVariantId != null) {
      final v = _variantsOf(p)
          .where((e) => e['id']?.toString() == _selectedVariantId)
          .firstOrNull;
      if (v != null) collect(v['optionGroups']);
    }
    return groups;
  }

  Future<void> _selectProduct(Map<String, dynamic> summary) async {
    final pid = summary['id']?.toString();
    if (pid == null || pid.isEmpty) return;
    setState(() {
      _selectedProduct = summary;
      _selectedVariantId = null;
      _selectedOptionIds.clear();
      _selectedUnit = 'package';
      _loadingDetail = true;
      _error = null;
    });
    final detail = await widget.loadDetail(pid);
    if (!mounted) return;
    final resolved = detail ?? summary;
    final vars = _variantsOf(resolved);
    setState(() {
      _selectedProduct = resolved;
      _selectedVariantId = vars.isNotEmpty ? vars.first['id']?.toString() : null;
      _loadingDetail = false;
    });
  }

  void _confirm() {
    final isAr = widget.isArabic;
    if (_customMode) {
      final name = _customNameCtrl.text.trim();
      final price = int.tryParse(_customPriceCtrl.text.trim());
      if (name.isEmpty || price == null || price < 0) {
        setState(() {
          _error = isAr
              ? 'أدخل اسم الصنف وسعراً صحيحاً'
              : 'Enter item name and valid integer price';
        });
        return;
      }
      Navigator.pop(
        context,
        _NewOrderItemDraft(
          displayName: name,
          basePrice: price,
          quantity: _qty,
          specialRequest: _noteCtrl.text.trim().isNotEmpty
              ? _noteCtrl.text.trim()
              : null,
        ),
      );
      return;
    }

    final p = _selectedProduct;
    if (p == null) {
      setState(() {
        _error = isAr ? 'اختر منتجاً أولاً' : 'Please select a product';
      });
      return;
    }

    final variants = _variantsOf(p);
    final hasVars = p['hasVariants'] == true || variants.isNotEmpty;
    Map<String, dynamic>? variant;
    if (hasVars) {
      variant = variants
          .where((v) => v['id']?.toString() == _selectedVariantId)
          .firstOrNull;
      if (variant == null) {
        setState(() {
          _error = isAr ? 'يرجى اختيار المتغير' : 'Please select a variant';
        });
        return;
      }
    }

    final groups = _optionGroupsOf(p);
    final optIds = <String>[];
    final optLabels = <String>[];
    int optsTotal = 0;
    for (final g in groups) {
      final opts = (g['options'] as List).cast<Map<String, dynamic>>();
      final picked = opts
          .where((o) => _selectedOptionIds.contains(o['id']?.toString()))
          .toList();
      final minReq = g['isRequired'] == true
          ? (((g['minSelect'] as num?)?.toInt() ?? 1) < 1
              ? 1
              : (g['minSelect'] as num?)?.toInt() ?? 1)
          : ((g['minSelect'] as num?)?.toInt() ?? 0);
      final maxSel = (g['maxSelect'] as num?)?.toInt() ?? 99;
      if (picked.length < minReq || picked.length > maxSel) {
        final gName = isAr ? (g['nameAr'] ?? g['name'] ?? '') : (g['name'] ?? '');
        setState(() {
          _error = isAr
              ? 'يرجى مراجعة اختيارات "$gName"'
              : 'Please check required selections for "$gName"';
        });
        return;
      }
      for (final o in picked) {
        optIds.add(o['id'].toString());
        optLabels.add(
          (isAr ? (o['nameAr'] ?? o['name']) : (o['name'] ?? o['nameAr']))
              .toString(),
        );
        optsTotal += (o['priceAdded'] as num?)?.round() ?? 0;
      }
    }

    num base = (variant?['basePrice'] as num?) ?? (p['basePrice'] as num?) ?? 0;
    final sellByStrip = p['sellByStrip'] == true &&
        ((p['stripsPerPackage'] as num?)?.toInt() ?? 0) >= 2;
    int unitBase = base.round();
    if (_selectedUnit == 'strip' && sellByStrip) {
      unitBase = (base / (p['stripsPerPackage'] as num).toInt())
          .ceil()
          .clamp(1, 10000000);
    }

    final pName = isAr && (p['nameAr']?.toString().trim().isNotEmpty ?? false)
        ? p['nameAr'].toString().trim()
        : (p['name']?.toString().trim() ?? '');
    final vName = variant != null
        ? (isAr && (variant['nameAr']?.toString().trim().isNotEmpty ?? false)
            ? variant['nameAr'].toString().trim()
            : variant['name']?.toString().trim())
        : null;

    Navigator.pop(
      context,
      _NewOrderItemDraft(
        productId: p['id']?.toString(),
        variantId: variant?['id']?.toString(),
        variantName: vName,
        optionIds: optIds,
        optionLabels: optLabels,
        selectedUnit: _selectedUnit,
        displayName: pName,
        basePrice: unitBase,
        optionsTotal: optsTotal,
        quantity: _qty,
        specialRequest:
            _noteCtrl.text.trim().isNotEmpty ? _noteCtrl.text.trim() : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.isArabic;
    final egp = isAr ? 'ج.م' : 'EGP';
    final filtered = _search.trim().isEmpty
        ? _products
        : _products.where((p) {
            final q = _search.trim().toLowerCase();
            return (p['name']?.toString().toLowerCase() ?? '').contains(q) ||
                (p['nameAr']?.toString().toLowerCase() ?? '').contains(q);
          }).toList();
    final sel = _selectedProduct;
    final variants = sel != null ? _variantsOf(sel) : const <Map<String, dynamic>>[];
    final groups = sel != null ? _optionGroupsOf(sel) : const <Map<String, dynamic>>[];
    final sellByStrip = sel != null &&
        sel['sellByStrip'] == true &&
        ((sel['stripsPerPackage'] as num?)?.toInt() ?? 0) >= 2;

    return AppDialog(
      maxWidth: 540,
      header: AppDialogHeader(
        icon: LucideIcons.packagePlus,
        title: widget.title,
        onClose: () => Navigator.pop(context),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment<bool>(
                value: false,
                label: Text(isAr ? 'من القائمة' : 'From Menu'),
              ),
              ButtonSegment<bool>(
                value: true,
                label: Text(isAr ? 'صنف مخصص' : 'Custom Item'),
              ),
            ],
            selected: {_customMode},
            onSelectionChanged: (s) => setState(() {
              _customMode = s.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 12),
          if (_error != null) ...[
            Text(
              _error!,
              style: const TextStyle(
                color: AppColors.error,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (!_customMode) ...[
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              TextField(
                onChanged: (v) => setState(() => _search = v),
                decoration: InputDecoration(
                  hintText: isAr ? 'ابحث في القائمة...' : 'Search menu...',
                  prefixIcon: const Icon(LucideIcons.search, size: 17),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 165),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppDialogStyles.borderColor(context),
                    ),
                  ),
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final p = filtered[idx];
                      final isSel = sel?['id']?.toString() == p['id']?.toString();
                      final pName = isAr &&
                              (p['nameAr']?.toString().trim().isNotEmpty ??
                                  false)
                          ? p['nameAr'].toString().trim()
                          : (p['name']?.toString().trim() ?? '');
                      return ListTile(
                        dense: true,
                        selected: isSel,
                        title: Text(
                          pName,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: p['basePrice'] != null
                            ? Text('${(p['basePrice'] as num).round()} $egp')
                            : null,
                        onTap: () => _selectProduct(p),
                      );
                    },
                  ),
                ),
              ),
              if (sel != null) ...[
                const SizedBox(height: 10),
                if (_loadingDetail)
                  const Center(child: CircularProgressIndicator(strokeWidth: 2))
                else ...[
                  if (variants.isNotEmpty) ...[
                    Text(
                      isAr ? 'المتغير *' : 'Variant *',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: variants.map((v) {
                        final vId = v['id']?.toString();
                        final vName = isAr
                            ? (v['nameAr'] ?? v['name'] ?? '')
                            : (v['name'] ?? v['nameAr'] ?? '');
                        return ChoiceChip(
                          label: Text(
                            '$vName • ${(v['basePrice'] as num?)?.round() ?? 0} $egp',
                          ),
                          selected: _selectedVariantId == vId,
                          onSelected: (_) => setState(() {
                            _selectedVariantId = vId;
                            _selectedOptionIds.clear();
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                  ],
                  for (final g in groups) ...[
                    Text(
                      '${isAr ? (g['nameAr'] ?? g['name']) : (g['name'] ?? g['nameAr'])}${g['isRequired'] == true ? ' *' : ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: (g['options'] as List)
                          .cast<Map<String, dynamic>>()
                          .map((o) {
                        final oId = o['id']?.toString() ?? '';
                        final oName = isAr
                            ? (o['nameAr'] ?? o['name'] ?? '')
                            : (o['name'] ?? o['nameAr'] ?? '');
                        final add = (o['priceAdded'] as num?)?.round() ?? 0;
                        final maxSel = (g['maxSelect'] as num?)?.toInt() ?? 99;
                        return FilterChip(
                          label: Text(add > 0 ? '$oName (+$add $egp)' : '$oName'),
                          selected: _selectedOptionIds.contains(oId),
                          onSelected: (val) => setState(() {
                            if (val) {
                              if (maxSel == 1) {
                                for (final other in (g['options'] as List)
                                    .cast<Map<String, dynamic>>()) {
                                  _selectedOptionIds
                                      .remove(other['id']?.toString());
                                }
                              }
                              _selectedOptionIds.add(oId);
                            } else {
                              _selectedOptionIds.remove(oId);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (sellByStrip) ...[
                    Row(
                      children: [
                        ChoiceChip(
                          label: Text(isAr ? 'علبة' : 'Package'),
                          selected: _selectedUnit == 'package',
                          onSelected: (_) =>
                              setState(() => _selectedUnit = 'package'),
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: Text(isAr ? 'شريط' : 'Strip'),
                          selected: _selectedUnit == 'strip',
                          onSelected: (_) =>
                              setState(() => _selectedUnit = 'strip'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ],
          ] else ...[
            TextField(
              controller: _customNameCtrl,
              decoration: InputDecoration(
                labelText: isAr ? 'اسم الصنف *' : 'Item Name *',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _customPriceCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isAr ? 'سعر الوحدة ($egp) *' : 'Unit Price ($egp) *',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                isAr ? 'الكمية:' : 'Quantity:',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: _qty > 1 ? () => setState(() => _qty--) : null,
                icon: const Icon(LucideIcons.minusCircle, size: 20),
              ),
              Text(
                '$_qty',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              IconButton(
                onPressed: _qty < 99 ? () => setState(() => _qty++) : null,
                icon: const Icon(LucideIcons.plusCircle, size: 20),
              ),
            ],
          ),
          TextField(
            controller: _noteCtrl,
            decoration: InputDecoration(
              labelText: isAr ? 'ملاحظة (اختياري)' : 'Note (optional)',
              isDense: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
      footer: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: Text(isAr ? 'إلغاء' : 'Cancel'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _confirm,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.black,
              ),
              child: Text(
                isAr ? 'تأكيد الاختيار' : 'Confirm Selection',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

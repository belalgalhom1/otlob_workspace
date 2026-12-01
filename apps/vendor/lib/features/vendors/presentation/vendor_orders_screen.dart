import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/features/vendors/presentation/widgets/merchant_design_system.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class VendorOrdersScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;
  final String? vendorLogo;

  const VendorOrdersScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    this.vendorLogo,
  });

  @override
  ConsumerState<VendorOrdersScreen> createState() => _VendorOrdersScreenState();
}

class _VendorOrdersScreenState extends ConsumerState<VendorOrdersScreen> {
  static final _moneyFmt = NumberFormat('#,##0.00', 'en_US');
  static final _dateFmt = DateFormat('yyyy-MM-dd HH:mm', 'en_US');
  static const _statusFilters = <String?>[
    null,
    'PENDING',
    'ACCEPTED',
    'PREPARING',
    'READY_FOR_PICKUP',
    'LOOKING_FOR_DRIVER',
    'DRIVER_ASSIGNED',
    'PENDING_PAYMENT',
    'PICKED_UP',
    'DELIVERED',
    'CANCELLED',
  ];

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedStatus;
  int _page = 1;
  int _totalPages = 1;
  int _total = 0;
  bool _isLoading = true;
  String? _error;
  List<dynamic> _orders = const [];

  @override
  void initState() {
    super.initState();
    _fetchOrders();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchOrders({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    } else if (_error != null) {
      setState(() => _error = null);
    }

    try {
      final res = await ref.read(vendorOrdersRepositoryProvider).ordersFindAll(
            vendorId: widget.vendorId,
            status: _selectedStatus,
            page: _page,
            limit: 20,
          );
      if (!mounted) return;
      List<dynamic> items = const [];
      int total = 0;
      int totalPages = 1;
      if (res is List) {
        items = res;
        total = res.length;
      } else if (res is Map) {
        final rawList = res['orders'] ?? res['items'] ?? res['data'];
        if (rawList is List) {
          items = rawList;
        }
        total = (res['total'] as num?)?.toInt() ?? items.length;
        totalPages = (res['totalPages'] as num?)?.toInt() ?? 1;
      }
      setState(() {
        _orders = items;
        _total = total;
        _totalPages = totalPages < 1 ? 1 : totalPages;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = ErrorUtils.translate(context, e);
      });
    }
  }

  /// Resolves the canonical backend status for this vendor's portion of [order].
  String _resolveStoreOrderStatus(Map<dynamic, dynamic> order) {
    final myFulfillmentStatus =
        order['myFulfillmentStatus']?.toString().trim() ?? '';
    if (myFulfillmentStatus.isNotEmpty) {
      return myFulfillmentStatus;
    }

    final rawFulfillments = order['vendorFulfillments'];
    if (rawFulfillments is List && rawFulfillments.isNotEmpty) {
      final distinctVendorIds = <String>{};
      final matchingVendorFulfillments = <Map<dynamic, dynamic>>[];
      for (final item in rawFulfillments) {
        if (item is! Map) continue;
        final vid = (item['vendorId'] ??
                (item['vendor'] is Map ? item['vendor']['id'] : null))
            ?.toString();
        if (vid != null && vid.isNotEmpty) {
          distinctVendorIds.add(vid);
          if (vid == widget.vendorId) {
            matchingVendorFulfillments.add(item);
          }
        }
      }
      if (distinctVendorIds.length > 1 &&
          matchingVendorFulfillments.isNotEmpty) {
        final statuses = matchingVendorFulfillments
            .map((f) => (f['status'] ?? '').toString().trim().toUpperCase())
            .where((s) => s.isNotEmpty)
            .toList();
        if (statuses.isNotEmpty &&
            statuses.every((s) => s == 'REJECTED' || s == 'CANCELLED')) {
          return statuses.first;
        }
      }
    }

    return (order['status'] ?? 'PENDING').toString().trim();
  }

  String _statusLabel(String status, bool isAr) {
    switch (status.trim().toUpperCase()) {
      case 'PENDING':
        return isAr ? 'جديد' : 'New';
      case 'CHANGES_REQUESTED':
        return isAr ? 'مطلوب تعديلات' : 'Changes Requested';
      case 'ACCEPTED':
        return isAr ? 'مقبول' : 'Accepted';
      case 'PREPARING':
        return isAr ? 'قيد التحضير' : 'Preparing';
      case 'READY_FOR_PICKUP':
        return isAr ? 'جاهز للاستلام' : 'Ready for Pickup';
      case 'LOOKING_FOR_DRIVER':
        return isAr ? 'جاري البحث عن سائق' : 'Looking for Driver';
      case 'DRIVER_ASSIGNED':
        return isAr ? 'تم تعيين السائق' : 'Driver Assigned';
      case 'PENDING_PAYMENT':
        return isAr ? 'في انتظار الدفع' : 'Pending Payment';
      case 'PARTIALLY_PICKED_UP':
        return isAr ? 'تم استلام جزء من الطلب' : 'Partially Picked Up';
      case 'PICKED_UP':
        return isAr ? 'تم الاستلام' : 'Picked Up';
      case 'DELIVERED':
        return isAr ? 'تم التوصيل' : 'Delivered';
      case 'CANCELLED':
        return isAr ? 'ملغي' : 'Cancelled';
      case 'REJECTED':
        return isAr ? 'مرفوض' : 'Rejected';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status.trim().toUpperCase()) {
      case 'PENDING':
      case 'CHANGES_REQUESTED':
        return MerchantColors.amber;
      case 'ACCEPTED':
        return MerchantColors.brand400;
      case 'PREPARING':
        return MerchantColors.blue;
      case 'LOOKING_FOR_DRIVER':
        return MerchantColors.cyan;
      case 'DRIVER_ASSIGNED':
        return Colors.orange;
      case 'PENDING_PAYMENT':
      case 'PARTIALLY_PICKED_UP':
      case 'PICKED_UP':
        return MerchantColors.indigo;
      case 'READY_FOR_PICKUP':
        return MerchantColors.teal;
      case 'DELIVERED':
        return MerchantColors.emerald;
      case 'CANCELLED':
      case 'REJECTED':
        return MerchantColors.rose;
      default:
        return MerchantColors.blue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final l10n = AppLocalizations.of(context)!;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currency = isAr ? 'ج.م' : 'EGP';

    final q = _searchQuery.trim().toLowerCase();
    final filtered = _orders.where((o) {
      if (q.isEmpty) return true;
      if (o is! Map) return false;
      final orderNum = (o['orderNumber'] ?? o['id'] ?? '').toString().toLowerCase();
      final customerName = (o['customer']?['user']?['name'] ??
              o['customer']?['name'] ??
              o['customerName'] ??
              '')
          .toString()
          .toLowerCase();
      return orderNum.contains(q) || customerName.contains(q);
    }).toList();

    return Scaffold(
      backgroundColor: MerchantColors.canvas(context),
      appBar: MerchantSubScreenAppBar(
        title: isAr ? 'طلبات المتجر' : 'Store Orders',
        subtitle: '${widget.vendorName} • $_total',
        vendorLogo: widget.vendorLogo,
        trailing: MerchantPressable(
          onTap: _fetchOrders,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: isDark ? MerchantColors.navy800 : MerchantColors.slate100,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: MerchantColors.hairlineBorder(context)),
            ),
            child: const Icon(LucideIcons.refreshCw, size: 16),
          ),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: isAr
                        ? 'بحث برقم الطلب أو اسم العميل...'
                        : 'Search by order # or customer...',
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.xCircle, size: 17),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: MerchantColors.inputSurface(context),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: MerchantColors.hairlineBorder(context),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: MerchantColors.hairlineBorder(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _statusFilters.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final st = _statusFilters[index];
                      final isSelected = _selectedStatus == st;
                      final label = st == null
                          ? (isAr ? 'الكل' : 'All')
                          : _statusLabel(st, isAr);
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedStatus = st;
                            _page = 1;
                          });
                          _fetchOrders();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? MerchantColors.brand400
                                : MerchantColors.inputSurface(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? MerchantColors.brand400
                                  : MerchantColors.hairlineBorder(context),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: isSelected
                                    ? MerchantColors.navy950
                                    : MerchantColors.mutedText(context),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: AppRefreshIndicator(
              onRefresh: () => _fetchOrders(silent: true),
              child: _isLoading
                  ? const PullToRefreshStateBox(
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _error != null
                  ? PullToRefreshStateBox(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.alertTriangle,
                                size: 42,
                                color: MerchantColors.rose,
                              ),
                              const SizedBox(height: 12),
                              Text(_error!, textAlign: TextAlign.center),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: _fetchOrders,
                                icon: const Icon(LucideIcons.refreshCw, size: 15),
                                label: Text(l10n.retry),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : filtered.isEmpty
                  ? PullToRefreshStateBox(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: MerchantSurfaceCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 32,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.shoppingBag,
                                  size: 40,
                                  color: MerchantColors.mutedText(context),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  isAr
                                      ? 'لا توجد طلبات مطابقة لهذا المتجر'
                                      : 'No orders found for this store',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: filtered.length + (_totalPages > 1 ? 1 : 0),
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        if (index == filtered.length) {
                          return _buildPagination(isAr);
                                }
                                final o = filtered[index] as Map;
                                final orderNum = (o['orderNumber'] ?? o['id'] ?? '')
                                    .toString();
                                final customer = (o['customer']?['user']?['name'] ??
                                        o['customer']?['name'] ??
                                        o['customerName'] ??
                                        (isAr ? 'عميل' : 'Customer'))
                                    .toString();
                                final createdRaw = o['createdAt']?.toString();
                                final createdAt = createdRaw != null
                                    ? DateTime.tryParse(createdRaw)?.toLocal()
                                    : null;
                                final dateLabel = createdAt != null
                                    ? _dateFmt.format(createdAt)
                                    : '';
                                final items = o['items'];
                                final itemsCount = items is List
                                    ? items.length
                                    : ((o['_count']?['items'] as num?)?.toInt() ??
                                        0);
                                final totalAmount = double.tryParse(
                                      (o['total'] ??
                                              o['totalAmount'] ??
                                              o['subtotal'] ??
                                              0)
                                          .toString(),
                                    ) ??
                                    0;
                                final status = _resolveStoreOrderStatus(o);
                                final stColor = _statusColor(status);

                                return MerchantSurfaceCard(
                                  borderRadius: 20,
                                  padding: const EdgeInsets.all(14),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 42,
                                        height: 42,
                                        decoration: BoxDecoration(
                                          color: stColor.withValues(alpha: 0.14),
                                          borderRadius: BorderRadius.circular(13),
                                        ),
                                        child: Icon(
                                          LucideIcons.shoppingBag,
                                          size: 19,
                                          color: stColor,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    '#$orderNum',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight: FontWeight.w800,
                                                      fontFeatures:
                                                          MerchantColors.tabularNums,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Text(
                                                  '•',
                                                  style: TextStyle(
                                                    color: MerchantColors.mutedText(
                                                      context,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    customer,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontSize: 12.5,
                                                      fontWeight: FontWeight.w700,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              [
                                                if (dateLabel.isNotEmpty) dateLabel,
                                                if (itemsCount > 0)
                                                  isAr
                                                      ? '$itemsCount عناصر'
                                                      : '$itemsCount items',
                                              ].join(' • '),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontFeatures:
                                                    MerchantColors.tabularNums,
                                                color: MerchantColors.mutedText(
                                                  context,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Column(
                                        crossAxisAlignment: CrossAxisAlignment.end,
                                        children: [
                                          Text(
                                            '${_moneyFmt.format(totalAmount)} $currency',
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: MerchantColors.emerald,
                                              fontFeatures:
                                                  MerchantColors.tabularNums,
                                            ),
                                          ),
                                          const SizedBox(height: 5),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color:
                                                  stColor.withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              _statusLabel(status, isAr),
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w800,
                                                color: stColor,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildPagination(bool isAr) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          OutlinedButton(
            onPressed: _page > 1
                ? () {
                    setState(() => _page--);
                    _fetchOrders();
                  }
                : null,
            child: Text(isAr ? 'السابق' : 'Prev'),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '$_page / $_totalPages',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: MerchantColors.tabularNums,
              ),
            ),
          ),
          OutlinedButton(
            onPressed: _page < _totalPages
                ? () {
                    setState(() => _page++);
                    _fetchOrders();
                  }
                : null,
            child: Text(isAr ? 'التالي' : 'Next'),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/features/vendors/presentation/branches_screen.dart';
import 'package:vendor/features/vendors/presentation/vendor_members_screen.dart';
import 'package:vendor/features/vendors/presentation/vendor_menu_products_screen.dart';
import 'package:vendor/features/vendors/presentation/vendor_orders_screen.dart';
import 'package:vendor/features/vendors/presentation/vendor_provider.dart';
import 'package:vendor/features/vendors/presentation/vertical_provider.dart';
import 'package:vendor/features/vendors/presentation/verticals_screen.dart';
import 'package:vendor/features/vendors/presentation/widgets/add_vendor_dialog.dart';
import 'package:vendor/features/vendors/presentation/widgets/merchant_design_system.dart';
import 'package:vendor/features/wallet/presentation/admin_vendor_wallet_screen.dart';
import 'package:vendor/features/wallet/presentation/vendor_reports_screen.dart';
import 'package:vendor/features/wallet/presentation/widgets/manual_transaction_dialog.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';

class VendorsScreen extends ConsumerStatefulWidget {
  final String? userRole;
  final String? vendorRole;
  final List<String> permissions;

  /// `0` = Merchants (`التجار`), `1` = Business Types (`أنواع العمل`).
  final int initialTab;

  const VendorsScreen({
    super.key,
    this.userRole,
    this.vendorRole,
    this.permissions = const [],
    this.initialTab = 0,
  });

  @override
  ConsumerState<VendorsScreen> createState() => _VendorsScreenState();
}

class _VendorsScreenState extends ConsumerState<VendorsScreen> {
  static final _moneyFmt = NumberFormat('#,##0.##', 'en_US');

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  late int _selectedTab;
  String _searchQuery = '';
  String _statusFilter = 'ALL'; // ALL, OPEN, PENDING, CLOSED
  String? _selectedVerticalId;
  bool _contractedOnly = false;
  final Set<String> _togglingVendorIds = <String>{};

  bool _hasPermission(String permission) =>
      widget.userRole == 'SUPER_ADMIN' ||
      widget.permissions.contains(permission);

  bool get _canViewWallet =>
      _hasPermission('VIEW_FINANCIALS') || _hasPermission('MANAGE_FINANCE');

  bool get _canManageFinance => _hasPermission('MANAGE_FINANCE');

  bool get _showBusinessTypesTab =>
      widget.userRole != 'VENDOR_MEMBER' && _hasPermission('MANAGE_VENDORS');

  bool get _canEditVendor =>
      widget.userRole != 'VENDOR_MEMBER' ||
      widget.vendorRole == 'OWNER' ||
      widget.vendorRole == 'MANAGER';

  bool get _canDeleteVendor =>
      widget.userRole != 'VENDOR_MEMBER' || widget.vendorRole == 'OWNER';

  bool get _canManageStaff =>
      widget.userRole != 'VENDOR_MEMBER' ||
      widget.vendorRole == 'OWNER' ||
      widget.vendorRole == 'MANAGER';

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _statusFilter != 'ALL' ||
      _selectedVerticalId != null ||
      _contractedOnly;

  bool get _hasAdvancedFilterDot =>
      _selectedVerticalId != null ||
      _contractedOnly ||
      _statusFilter == 'CLOSED';

  @override
  void initState() {
    super.initState();
    _selectedTab = _showBusinessTypesTab ? widget.initialTab.clamp(0, 1) : 0;
    Future.microtask(() {
      if (!mounted) return;
      final verticalsState = ref.read(verticalProvider);
      if (!verticalsState.hasValue && !verticalsState.isLoading) {
        ref.read(verticalProvider.notifier).fetchVerticals();
      } else if (verticalsState.isLoading && !verticalsState.hasValue) {
        ref.read(verticalProvider.notifier).fetchVerticals();
      }
    });
  }

  @override
  void didUpdateWidget(covariant VendorsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab && _showBusinessTypesTab) {
      setState(() {
        _selectedTab = widget.initialTab.clamp(0, 1);
      });
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _resetAllFilters() {
    _searchDebounce?.cancel();
    final hadServerSearch = _searchQuery.trim().isNotEmpty;
    setState(() {
      _searchController.clear();
      _searchQuery = '';
      _statusFilter = 'ALL';
      _selectedVerticalId = null;
      _contractedOnly = false;
    });
    if (hadServerSearch) {
      final state = ref.read(vendorProvider).asData?.value;
      if (state != null && state.vendors.length < state.total) {
        ref.read(vendorProvider.notifier).fetchVendors();
      }
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    final data = ref.read(vendorProvider).asData?.value;
    if (data != null && data.vendors.length < data.total) {
      _searchDebounce?.cancel();
      _searchDebounce = Timer(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        ref.read(vendorProvider.notifier).fetchVendors(
              search: value.trim().isEmpty ? null : value.trim(),
            );
      });
    }
  }

  String _getEffectiveStatus(dynamic v) {
    final globalStatus = (v['status'] ?? 'CLOSED').toString().toUpperCase();
    if (globalStatus == 'CLOSED' && v['isClosedBySchedule'] == true) {
      return 'CLOSED_HOURS';
    }
    return globalStatus;
  }

  bool _isPendingStatus(dynamic v) {
    final st = (v['status'] ?? '').toString().toUpperCase();
    return st == 'PAUSED' || st == 'PENDING' || st == 'SUSPENDED';
  }

  List<dynamic> _applyFilters(List<dynamic> vendors) {
    final q = _searchQuery.trim().toLowerCase();
    return vendors.where((v) {
      if (v is! Map) return false;

      // Status KPI / Filter
      if (_statusFilter == 'OPEN') {
        if (_getEffectiveStatus(v) != 'OPEN') return false;
      } else if (_statusFilter == 'PENDING') {
        if (!_isPendingStatus(v)) return false;
      } else if (_statusFilter == 'CLOSED') {
        final eff = _getEffectiveStatus(v);
        if (eff != 'CLOSED' && eff != 'CLOSED_HOURS') return false;
      }

      // Business Type (Vertical)
      if (_selectedVerticalId != null && _selectedVerticalId!.isNotEmpty) {
        final vVertId =
            (v['verticalId'] ?? v['vertical']?['id'])?.toString() ?? '';
        if (vVertId != _selectedVerticalId) return false;
      }

      // Contracted Only
      if (_contractedOnly && v['isContracted'] != true) {
        return false;
      }

      // Search Query
      if (q.isNotEmpty) {
        final nameEn = (v['storeName'] ?? '').toString().toLowerCase();
        final nameAr = (v['storeNameAr'] ?? '').toString().toLowerCase();
        final phone = (v['phone'] ?? '').toString().toLowerCase();
        final taxId = (v['taxId'] ?? '').toString().toLowerCase();
        final vertEn = (v['vertical']?['name'] ?? '').toString().toLowerCase();
        final vertAr =
            (v['vertical']?['nameAr'] ?? '').toString().toLowerCase();
        final matches = nameEn.contains(q) ||
            nameAr.contains(q) ||
            phone.contains(q) ||
            taxId.contains(q) ||
            vertEn.contains(q) ||
            vertAr.contains(q);
        if (!matches) return false;
      }

      return true;
    }).toList();
  }

  String _localizedVerticalName(dynamic vertical, bool isArabic) {
    if (vertical is! Map) return '';
    final ar = (vertical['nameAr'] ?? '').toString().trim();
    final en = (vertical['name'] ?? '').toString().trim();
    if (isArabic) return ar.isNotEmpty ? ar : en;
    return en.isNotEmpty ? en : ar;
  }

  String _primaryVendorName(dynamic v, bool isArabic) {
    final ar = (v['storeNameAr'] ?? '').toString().trim();
    final en = (v['storeName'] ?? '').toString().trim();
    if (isArabic) return ar.isNotEmpty ? ar : (en.isNotEmpty ? en : '—');
    return en.isNotEmpty ? en : (ar.isNotEmpty ? ar : '—');
  }

  String _secondaryVendorName(dynamic v, bool isArabic) {
    final ar = (v['storeNameAr'] ?? '').toString().trim();
    final en = (v['storeName'] ?? '').toString().trim();
    if (isArabic) {
      return (en.isNotEmpty && en != ar) ? en : '';
    }
    return (ar.isNotEmpty && ar != en) ? ar : '';
  }

  int _ordersCountFor(dynamic v) {
    final countMap = v['_count'];
    if (countMap is Map) {
      final raw = countMap['orders'] ?? countMap['orderFulfillments'];
      if (raw is num) return raw.toInt();
      return int.tryParse(raw?.toString() ?? '') ?? 0;
    }
    return 0;
  }

  int _branchesCountFor(dynamic v) {
    if (v['branches'] is List) return (v['branches'] as List).length;
    final countMap = v['_count'];
    if (countMap is Map && countMap['branches'] is num) {
      return (countMap['branches'] as num).toInt();
    }
    return 0;
  }

  double _walletBalanceFor(dynamic v) {
    final raw = v['walletBalance'];
    if (raw is num) return raw.toDouble();
    return double.tryParse(raw?.toString() ?? '') ?? 0.0;
  }

  String _formatCommission(dynamic v) {
    final raw = v['commissionRate'];
    final numVal = raw is num
        ? raw.toDouble()
        : (double.tryParse(raw?.toString() ?? '') ?? 0.0);
    if (numVal == numVal.roundToDouble()) {
      return '${numVal.toInt()}%';
    }
    return '${numVal.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final l10n = AppLocalizations.of(context)!;

    ref.listen<AsyncValue<VendorStateData>>(vendorProvider, (previous, state) {
      if (state.hasError && !state.isLoading) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, state.error)),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    });

    final vendorState = ref.watch(vendorProvider);
    final verticalsState = ref.watch(verticalProvider);
    final verticals = verticalsState.asData?.value ?? const <dynamic>[];
    final allVendors = vendorState.asData?.value.vendors ?? const <dynamic>[];
    final totalCount = vendorState.asData?.value.total ?? allVendors.length;

    Future<void> onRefresh() async {
      if (_selectedTab == 1 && _showBusinessTypesTab) {
        await ref.read(verticalProvider.notifier).fetchVerticals();
      } else {
        await Future.wait([
          ref.read(vendorProvider.notifier).fetchVendors(
                search: _searchQuery.trim().isEmpty ? null : _searchQuery.trim(),
              ),
          if (_showBusinessTypesTab)
            ref.read(verticalProvider.notifier).fetchVerticals(),
        ]);
      }
    }

    return AppRefreshIndicator(
      onRefresh: onRefresh,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Padding(
          // Prevents top KPI cards / segmented tabs from ever clipping under sticky header
          padding: const EdgeInsets.only(top: 10, bottom: 28),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final isMobile = width < 640;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 1. Nested Segmented Tabs (التجار | أنواع العمل)
                  if (_showBusinessTypesTab) ...[
                    MerchantSegmentedTabs(
                      key: const ValueKey('merchants_segmented_tabs'),
                      selectedIndex: _selectedTab,
                      onChanged: (idx) => setState(() => _selectedTab = idx),
                      tabs: [
                        MerchantSegmentedTabItem(
                          label: l10n.vendors,
                          icon: LucideIcons.store,
                          count: totalCount,
                        ),
                        MerchantSegmentedTabItem(
                          label: l10n.businessTypes,
                          icon: LucideIcons.layers,
                          count:
                              verticalsState.hasValue ? verticals.length : null,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],

                  // 2. Active Tab Body
                  if (_selectedTab == 1 && _showBusinessTypesTab)
                    const VerticalsScreen(embedded: true)
                  else
                    _buildMerchantsTab(
                      context: context,
                      vendorState: vendorState,
                      allVendors: allVendors,
                      totalCount: totalCount,
                      verticals: verticals,
                      width: width,
                      isMobile: isMobile,
                      isArabic: isArabic,
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMerchantsTab({
    required BuildContext context,
    required AsyncValue<VendorStateData> vendorState,
    required List<dynamic> allVendors,
    required int totalCount,
    required List<dynamic> verticals,
    required double width,
    required bool isMobile,
    required bool isArabic,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final activeCount =
        allVendors.where((v) => _getEffectiveStatus(v) == 'OPEN').length;
    final pendingCount = allVendors.where(_isPendingStatus).length;
    final filteredVendors = _applyFilters(allVendors);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // A. Interactive 3-Column Top KPI Cards
        _buildInteractiveKpiRow(
          context: context,
          totalCount: totalCount,
          activeCount: activeCount,
          pendingCount: pendingCount,
          isArabic: isArabic,
          isCompact: width < 520,
        ),

        const SizedBox(height: 14),

        // B. Search Bar + 44x44 Advanced Filter Button
        _buildSearchAndFilterBar(
          context: context,
          verticals: verticals,
          isArabic: isArabic,
        ),

        const SizedBox(height: 10),

        // C. Horizontal Scrollable Quick Filter Pills
        _buildQuickFilterPills(
          context: context,
          verticals: verticals,
          isArabic: isArabic,
        ),

        // D. Primary Golden Gradient CTA (+ إضافة تاجر جديد)
        if (widget.userRole != 'VENDOR_MEMBER') ...[
          const SizedBox(height: 12),
          MerchantPrimaryGradientButton(
            key: const ValueKey('add_merchant_cta'),
            label: isArabic ? 'إضافة تاجر جديد' : l10n.addVendor,
            icon: LucideIcons.plus,
            onPressed: () => _openAddVendorDialog(context),
          ),
        ],

        // E. Results Counter + Reset Filters Link
        if (vendorState.hasValue) ...[
          const SizedBox(height: 14),
          _buildResultsHeader(
            context: context,
            shownCount: filteredVendors.length,
            totalCount: allVendors.length,
            isArabic: isArabic,
          ),
        ],

        const SizedBox(height: 12),

        // F. Merchant Cards / States
        if (vendorState.isLoading && !vendorState.hasValue)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 64),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (vendorState.hasError && !vendorState.hasValue)
          _buildErrorState(context, vendorState.error)
        else if (filteredVendors.isEmpty)
          _buildEmptyState(context, isArabic)
        else
          _buildVendorGrid(
            context: context,
            vendors: filteredVendors,
            width: width,
            isArabic: isArabic,
          ),
      ],
    );
  }

  // =========================================================================
  // A. INTERACTIVE 3-COLUMN TOP KPI CARDS
  // =========================================================================
  Widget _buildInteractiveKpiRow({
    required BuildContext context,
    required int totalCount,
    required int activeCount,
    required int pendingCount,
    required bool isArabic,
    required bool isCompact,
  }) {
    return Row(
      children: [
        Expanded(
          child: _buildKpiCard(
            key: const ValueKey('kpi_filter_all'),
            context: context,
            label: isArabic ? 'كل التجار' : 'All Merchants',
            count: totalCount,
            icon: LucideIcons.store,
            color: MerchantColors.brand400,
            isSelected: _statusFilter == 'ALL',
            isCompact: isCompact,
            onTap: () => setState(() => _statusFilter = 'ALL'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildKpiCard(
            key: const ValueKey('kpi_filter_open'),
            context: context,
            label: isArabic ? 'نشط الآن' : 'Active Now',
            count: activeCount,
            icon: LucideIcons.checkCircle2,
            color: MerchantColors.emerald,
            isSelected: _statusFilter == 'OPEN',
            isCompact: isCompact,
            onTap: () => setState(
              () => _statusFilter = _statusFilter == 'OPEN' ? 'ALL' : 'OPEN',
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _buildKpiCard(
            key: const ValueKey('kpi_filter_pending'),
            context: context,
            label: isArabic ? 'قيد الانتظار' : 'Pending',
            count: pendingCount,
            icon: LucideIcons.clock,
            color: MerchantColors.amber,
            isSelected: _statusFilter == 'PENDING',
            isCompact: isCompact,
            onTap: () => setState(
              () => _statusFilter =
                  _statusFilter == 'PENDING' ? 'ALL' : 'PENDING',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required Key key,
    required BuildContext context,
    required String label,
    required int count,
    required IconData icon,
    required Color color,
    required bool isSelected,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MerchantSurfaceCard(
      key: key,
      borderRadius: 18,
      activeRingColor: isSelected ? color : null,
      topAccentBarColor: isSelected ? color : null,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 14,
        vertical: isCompact ? 12 : 14,
      ),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.16 : 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(height: 10),
          Text(
            count.toString(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: isCompact ? 20 : 22,
              fontWeight: FontWeight.w900,
              fontFeatures: MerchantColors.tabularNums,
              color: Theme.of(context).colorScheme.onSurface,
              height: 1.05,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: MerchantColors.mutedText(context),
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // B. SEARCH BAR + ADVANCED FILTER BUTTON
  // =========================================================================
  Widget _buildSearchAndFilterBar({
    required BuildContext context,
    required List<dynamic> verticals,
    required bool isArabic,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hint = isArabic
        ? 'ابحث بالاسم، الهاتف، نوع العمل أو الرقم الضريبي...'
        : 'Search by store name, phone, type, or tax ID...';

    return Row(
      children: [
        Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: MerchantColors.inputSurface(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: MerchantColors.hairlineBorder(context),
              ),
            ),
            child: TextField(
              key: const ValueKey('merchants_search_input'),
              controller: _searchController,
              onChanged: _onSearchChanged,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              decoration: InputDecoration(
                hintText: hint,
                hintStyle: TextStyle(
                  fontSize: 12.5,
                  color: MerchantColors.mutedText(context),
                ),
                prefixIcon: Icon(
                  LucideIcons.search,
                  size: 17,
                  color: MerchantColors.mutedText(context),
                ),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        tooltip: isArabic ? 'مسح' : 'Clear',
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                        icon: Icon(
                          LucideIcons.x,
                          size: 16,
                          color: MerchantColors.mutedText(context),
                        ),
                      )
                    : null,
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        MerchantPressable(
          onTap: () => _openAdvancedFilterSheet(context, verticals, isArabic),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                key: const ValueKey('merchants_advanced_filter_btn'),
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _hasAdvancedFilterDot
                      ? MerchantColors.brand400
                          .withValues(alpha: isDark ? 0.16 : 0.14)
                      : MerchantColors.inputSurface(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _hasAdvancedFilterDot
                        ? MerchantColors.brand400.withValues(alpha: 0.55)
                        : MerchantColors.hairlineBorder(context),
                  ),
                ),
                child: Icon(
                  LucideIcons.slidersHorizontal,
                  size: 18,
                  color: _hasAdvancedFilterDot
                      ? (isDark
                          ? MerchantColors.brand300
                          : MerchantColors.brand600)
                      : Theme.of(context).colorScheme.onSurface,
                ),
              ),
              if (_hasAdvancedFilterDot)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: MerchantColors.brand400,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? MerchantColors.navy950 : Colors.white,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  // =========================================================================
  // C. HORIZONTAL QUICK FILTER PILLS
  // =========================================================================
  Widget _buildQuickFilterPills({
    required BuildContext context,
    required List<dynamic> verticals,
    required bool isArabic,
  }) {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _buildQuickPill(
            context: context,
            label: isArabic ? 'الكل' : 'All',
            isSelected: _selectedVerticalId == null && !_contractedOnly,
            onTap: () => setState(() {
              _selectedVerticalId = null;
              _contractedOnly = false;
            }),
          ),
          const SizedBox(width: 8),
          for (final vert in verticals) ...[
            if (vert is Map && vert['id'] != null) ...[
              _buildQuickPill(
                context: context,
                label: _localizedVerticalName(vert, isArabic),
                isSelected: _selectedVerticalId == vert['id'].toString(),
                onTap: () {
                  final id = vert['id'].toString();
                  setState(() {
                    _selectedVerticalId = _selectedVerticalId == id ? null : id;
                  });
                },
              ),
              const SizedBox(width: 8),
            ],
          ],
          _buildQuickPill(
            key: const ValueKey('quick_filter_contracted'),
            context: context,
            label: isArabic ? 'متعاقد فقط' : 'Contracted Only',
            icon: LucideIcons.shieldCheck,
            isSelected: _contractedOnly,
            isGoldAccent: true,
            onTap: () => setState(() => _contractedOnly = !_contractedOnly),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickPill({
    Key? key,
    required BuildContext context,
    required String label,
    IconData? icon,
    required bool isSelected,
    bool isGoldAccent = false,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgColor;
    final Color fgColor;
    final Color borderColor;

    if (isSelected) {
      bgColor = isGoldAccent
          ? MerchantColors.brand400
          : (isDark ? MerchantColors.brand400 : MerchantColors.navy950);
      fgColor = isGoldAccent
          ? MerchantColors.navy950
          : (isDark ? MerchantColors.navy950 : Colors.white);
      borderColor = Colors.transparent;
    } else {
      bgColor = isDark
          ? MerchantColors.navy900.withValues(alpha: 0.9)
          : Colors.white;
      fgColor = MerchantColors.mutedText(context);
      borderColor = MerchantColors.hairlineBorder(context);
    }

    return MerchantPressable(
      onTap: onTap,
      child: AnimatedContainer(
        key: key,
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 13, color: fgColor),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // E. RESULTS COUNTER + RESET FILTERS
  // =========================================================================
  Widget _buildResultsHeader({
    required BuildContext context,
    required int shownCount,
    required int totalCount,
    required bool isArabic,
  }) {
    final text = isArabic
        ? 'عرض $shownCount من أصل $totalCount متجر'
        : 'Showing $shownCount of $totalCount merchants';
    return Row(
      children: [
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              fontFeatures: MerchantColors.tabularNums,
              color: MerchantColors.mutedText(context),
            ),
          ),
        ),
        if (_hasActiveFilters)
          InkWell(
            key: const ValueKey('reset_merchant_filters_btn'),
            borderRadius: BorderRadius.circular(8),
            onTap: _resetAllFilters,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.rotateCcw,
                    size: 12.5,
                    color: MerchantColors.brand500,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isArabic ? 'إعادة ضبط الفلاتر' : 'Reset Filters',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: MerchantColors.brand500,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // =========================================================================
  // F. ENTERPRISE MERCHANT CARDS GRID / LIST
  // =========================================================================
  Widget _buildVendorGrid({
    required BuildContext context,
    required List<dynamic> vendors,
    required double width,
    required bool isArabic,
  }) {
    // 2 columns on wide desktop (>= 980px), single full-width cards on mobile/tablet
    if (width >= 980 && vendors.length > 1) {
      final rows = <Widget>[];
      for (var i = 0; i < vendors.length; i += 2) {
        final left = vendors[i];
        final right = i + 1 < vendors.length ? vendors[i + 1] : null;
        rows.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _buildEnterpriseMerchantCard(context, left, isArabic)),
                const SizedBox(width: 16),
                Expanded(
                  child: right != null
                      ? _buildEnterpriseMerchantCard(context, right, isArabic)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        );
      }
      return Column(children: rows);
    }

    return Column(
      children: [
        for (var i = 0; i < vendors.length; i++) ...[
          _buildEnterpriseMerchantCard(context, vendors[i], isArabic),
          if (i != vendors.length - 1) const SizedBox(height: 16),
        ],
      ],
    );
  }

  Widget _buildEnterpriseMerchantCard(
    BuildContext context,
    dynamic v,
    bool isArabic,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final l10n = AppLocalizations.of(context)!;
    final vendorId = (v['id'] ?? '').toString();
    final primaryName = _primaryVendorName(v, isArabic);
    final secondaryName = _secondaryVendorName(v, isArabic);
    final verticalLabel = _localizedVerticalName(v['vertical'], isArabic);
    final isContracted = v['isContracted'] == true;
    final commissionLabel = _formatCommission(v);
    final effectiveStatus = _getEffectiveStatus(v);
    final isOpen = effectiveStatus == 'OPEN';
    final isPending = _isPendingStatus(v);
    final isToggling = _togglingVendorIds.contains(vendorId);

    final Color statusColor = isOpen
        ? MerchantColors.emerald
        : (isPending ? MerchantColors.amber : MerchantColors.slate400);

    final String statusLabel = switch (effectiveStatus) {
      'OPEN' => isArabic ? 'مفتوح الآن' : 'Open Now',
      'CLOSED_HOURS' => isArabic ? 'خارج الدوام' : 'Off-Hours',
      'PAUSED' || 'PENDING' => isArabic ? 'قيد الانتظار' : 'Pending',
      'SUSPENDED' => isArabic ? 'موقوف' : 'Suspended',
      _ => isArabic ? 'مغلق مؤقتاً' : 'Closed',
    };

    final coverUrl = ImageUtils.formatImageUrl(v['coverImage']?.toString());
    final logoUrl = ImageUtils.formatImageUrl(v['logo']?.toString());
    final walletBalance = _walletBalanceFor(v);
    final branchesCount = _branchesCountFor(v);
    final ordersCount = _ordersCountFor(v);

    final cardSurfaceBase = isDark ? MerchantColors.navy900 : Colors.white;

    return MerchantSurfaceCard(
      key: ValueKey('merchant_card_$vendorId'),
      borderRadius: 26,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // 1. Top Cover Banner (height 84) with smooth bottom-to-top surface fade
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 84,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Fallback ambient gradient
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: AlignmentDirectional.topStart,
                      end: AlignmentDirectional.bottomEnd,
                      colors: isDark
                          ? [
                              MerchantColors.navy700,
                              MerchantColors.navy900,
                            ]
                          : [
                              const Color(0xFF1E293B),
                              const Color(0xFF334155),
                            ],
                    ),
                  ),
                ),
                if (coverUrl.isNotEmpty)
                  Opacity(
                    opacity: 0.55,
                    child: Image.network(
                      coverUrl,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                // Bottom-to-top blend into card surface
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.12),
                        cardSurfaceBase.withValues(alpha: isDark ? 0.92 : 0.72),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Card Main Content (starts at top: 52 so logo overlaps cover banner cleanly)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 52, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Overlapping Store Identity Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 64x64 Store Logo + 4px surface ring + live status dot
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: isDark
                                ? MerchantColors.navy800
                                : MerchantColors.slate100,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: cardSurfaceBase,
                              width: 4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: logoUrl.isNotEmpty
                                ? Image.network(
                                    logoUrl,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const Icon(
                                      LucideIcons.store,
                                      size: 26,
                                      color: MerchantColors.brand400,
                                    ),
                                  )
                                : const Icon(
                                    LucideIcons.store,
                                    size: 26,
                                    color: MerchantColors.brand400,
                                  ),
                          ),
                        ),
                        PositionedDirectional(
                          bottom: -1,
                          end: -1,
                          child: Container(
                            width: 15,
                            height: 15,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: cardSurfaceBase,
                                width: 2.5,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 12),

                    // Store Name + Business Type + Secondary Name (offset below cover line)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 34),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              primaryName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                                color: Theme.of(context).colorScheme.onSurface,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              [
                                if (verticalLabel.isNotEmpty) verticalLabel,
                                if (secondaryName.isNotEmpty) secondaryName,
                              ].join(' • '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: MerchantColors.mutedText(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(width: 8),

                    // Compact Status Toggle Switch + Status Label underneath
                    Padding(
                      padding: const EdgeInsets.only(top: 32),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildCompactStatusSwitch(
                            vendorId: vendorId,
                            isOpen: isOpen,
                            enabled: _canEditVendor && !isToggling,
                            onChanged: (nextOpen) =>
                                _quickToggleVendorStatus(v, nextOpen),
                          ),
                          const SizedBox(height: 4),
                          GestureDetector(
                            onTap: _canEditVendor
                                ? () => _confirmStatusChange(context, v)
                                : null,
                            child: Text(
                              statusLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: statusColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // 3. Recessed 3-Column Interactive Metrics Strip (100% real fields)
                _buildMetricsStrip(
                  context: context,
                  vendor: v,
                  walletBalance: walletBalance,
                  branchesCount: branchesCount,
                  ordersCount: ordersCount,
                  commissionLabel: commissionLabel,
                  isArabic: isArabic,
                ),

                const SizedBox(height: 12),

                // 4. 6 Smart Action Tiles (3x2 Grid)
                _buildSmartActionTiles(
                  context: context,
                  vendor: v,
                  branchesCount: branchesCount,
                  ordersCount: ordersCount,
                  isArabic: isArabic,
                ),
              ],
            ),
          ),

          // 3. Cover Banner Top Overlays (Contract Pill at Start, 3 Glass Buttons at End)
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Row(
              children: [
                // Contract + Commission Pill
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: MerchantColors.navy950.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: isContracted
                                ? MerchantColors.brand400
                                    .withValues(alpha: 0.55)
                                : Colors.white.withValues(alpha: 0.16),
                          ),
                        ),
                        child: Text(
                          isContracted
                              ? (isArabic
                                  ? 'شريك متعاقد • $commissionLabel'
                                  : 'Contracted • $commissionLabel')
                              : (isArabic
                                  ? 'غير متعاقد • $commissionLabel'
                                  : 'Non-Contracted • $commissionLabel'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: MerchantColors.tabularNums,
                            color: isContracted
                                ? MerchantColors.brand300
                                : Colors.white.withValues(alpha: 0.88),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),

                // 3 Compact Glass Action Buttons: Call, Edit, More Menu (⋮)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MerchantGlassIconButton(
                      key: ValueKey('merchant_call_$vendorId'),
                      icon: LucideIcons.phoneCall,
                      tooltip: l10n.call,
                      onTap: () => _callVendor(v),
                    ),
                    if (_canEditVendor) ...[
                      const SizedBox(width: 6),
                      MerchantGlassIconButton(
                        key: ValueKey('merchant_edit_$vendorId'),
                        icon: LucideIcons.pencil,
                        tooltip: l10n.editVendor,
                        onTap: () => _showEditVendorDialog(context, v),
                      ),
                    ],
                    const SizedBox(width: 6),
                    _buildMoreMenuButton(context, v, isArabic),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactStatusSwitch({
    required String vendorId,
    required bool isOpen,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      key: ValueKey('merchant_status_switch_$vendorId'),
      onTap: enabled ? () => onChanged(!isOpen) : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.55,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: 44,
          height: 24,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            color: isOpen
                ? MerchantColors.emerald
                : (isDark ? MerchantColors.navy700 : MerchantColors.slate200),
            boxShadow: isOpen
                ? [
                    BoxShadow(
                      color: MerchantColors.emerald.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            alignment:
                isOpen ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(
              width: 19,
              height: 19,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMoreMenuButton(
    BuildContext context,
    dynamic v,
    bool isArabic,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final vendorId = (v['id'] ?? '').toString();
    return PopupMenuButton<String>(
      key: ValueKey('merchant_more_$vendorId'),
      tooltip: isArabic ? 'المزيد' : 'More',
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      onSelected: (action) {
        switch (action) {
          case 'edit':
            _showEditVendorDialog(context, v);
            break;
          case 'status':
            _confirmStatusChange(context, v);
            break;
          case 'call':
            _callVendor(v);
            break;
          case 'adjust_wallet':
            _openAdjustWalletDialog(context, v);
            break;
          case 'delete':
            _confirmDelete(context, v);
            break;
        }
      },
      itemBuilder: (ctx) => [
        if (_canEditVendor)
          PopupMenuItem<String>(
            value: 'edit',
            child: Row(
              children: [
                const Icon(LucideIcons.pencil, size: 16),
                const SizedBox(width: 10),
                Text(l10n.editVendor),
              ],
            ),
          ),
        if (_canEditVendor)
          PopupMenuItem<String>(
            value: 'status',
            child: Row(
              children: [
                const Icon(LucideIcons.activity, size: 16),
                const SizedBox(width: 10),
                Text(l10n.changeStatusTitle),
              ],
            ),
          ),
        PopupMenuItem<String>(
          value: 'call',
          child: Row(
            children: [
              const Icon(LucideIcons.phoneCall, size: 16),
              const SizedBox(width: 10),
              Text(l10n.call),
            ],
          ),
        ),
        if (widget.userRole != 'VENDOR_MEMBER' && _canManageFinance)
          PopupMenuItem<String>(
            value: 'adjust_wallet',
            child: Row(
              children: [
                const Icon(
                  LucideIcons.coins,
                  size: 16,
                  color: MerchantColors.emerald,
                ),
                const SizedBox(width: 10),
                Text(l10n.adjustWallet),
              ],
            ),
          ),
        if (_canDeleteVendor) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: 'delete',
            child: Row(
              children: [
                const Icon(
                  LucideIcons.trash2,
                  size: 16,
                  color: MerchantColors.rose,
                ),
                const SizedBox(width: 10),
                Text(
                  l10n.deleteVendor,
                  style: const TextStyle(
                    color: MerchantColors.rose,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: MerchantColors.navy950.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
            child: const Icon(
              LucideIcons.moreVertical,
              size: 15,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricsStrip({
    required BuildContext context,
    required dynamic vendor,
    required double walletBalance,
    required int branchesCount,
    required int ordersCount,
    required String commissionLabel,
    required bool isArabic,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currency = isArabic ? 'ج.م' : 'EGP';
    final canOpenWallet =
        widget.userRole != 'VENDOR_MEMBER' && _canViewWallet;
    final walletSign = walletBalance < 0 ? '-' : '';
    final formattedWallet =
        '$walletSign${_moneyFmt.format(walletBalance.abs())} $currency';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: isDark
            ? MerchantColors.navy950.withValues(alpha: 0.58)
            : MerchantColors.slate50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: MerchantColors.hairlineBorder(context)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            // Col 1: Real Wallet Balance (or Commission % if no wallet access)
            Expanded(
              child: _buildMetricCell(
                context: context,
                label: canOpenWallet
                    ? (isArabic ? 'المحفظة' : 'Wallet')
                    : (isArabic ? 'العمولة' : 'Commission'),
                value: canOpenWallet ? formattedWallet : commissionLabel,
                valueColor: canOpenWallet
                    ? (walletBalance < 0
                        ? MerchantColors.rose
                        : (isDark
                            ? MerchantColors.emerald
                            : MerchantColors.emeraldDarkText))
                    : (isDark
                        ? MerchantColors.brand300
                        : MerchantColors.brand600),
                onTap: canOpenWallet ? () => _viewWallet(context, vendor) : null,
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 4,
              endIndent: 4,
              color: MerchantColors.hairlineBorder(context),
            ),
            // Col 2: Real Branches Count
            Expanded(
              child: _buildMetricCell(
                context: context,
                label: isArabic ? 'الفروع' : 'Branches',
                value: branchesCount.toString(),
                valueColor: Theme.of(context).colorScheme.onSurface,
                onTap: () => _viewBranches(context, vendor),
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              indent: 4,
              endIndent: 4,
              color: MerchantColors.hairlineBorder(context),
            ),
            // Col 3: Real Orders Count
            Expanded(
              child: _buildMetricCell(
                context: context,
                label: isArabic ? 'الطلبات' : 'Orders',
                value: ordersCount.toString(),
                valueColor: isDark
                    ? MerchantColors.brand300
                    : MerchantColors.brand600,
                onTap: () => _viewOrders(context, vendor),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCell({
    required BuildContext context,
    required String label,
    required String value,
    required Color valueColor,
    VoidCallback? onTap,
  }) {
    final child = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w900,
                fontFeatures: MerchantColors.tabularNums,
                color: valueColor,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: MerchantColors.mutedText(context),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return child;
    return MerchantPressable(onTap: onTap, child: child);
  }

  Widget _buildSmartActionTiles({
    required BuildContext context,
    required dynamic vendor,
    required int branchesCount,
    required int ordersCount,
    required bool isArabic,
  }) {
    final l10n = AppLocalizations.of(context)!;
    final tiles = <_MerchantTileConfig>[
      // 1. Branches (Teal)
      _MerchantTileConfig(
        icon: LucideIcons.mapPin,
        color: MerchantColors.teal,
        label: l10n.branches,
        badgeCount: branchesCount > 0 ? branchesCount : null,
        onTap: () => _viewBranches(context, vendor),
      ),
      // 2. Menu & Products (Amber)
      _MerchantTileConfig(
        icon: LucideIcons.utensilsCrossed,
        color: MerchantColors.amber,
        label: isArabic ? 'المنيو والمنتجات' : 'Menu & Products',
        onTap: () => _viewMenuAndProducts(context, vendor),
      ),
      // 3. Reports & Analytics (Indigo)
      _MerchantTileConfig(
        icon: LucideIcons.barChart3,
        color: MerchantColors.indigo,
        label: isArabic ? 'التقارير' : 'Reports',
        onTap: () => _viewReports(context, vendor),
      ),
      // 4. Wallet (Emerald — role-gated)
      if (widget.userRole != 'VENDOR_MEMBER' && _canViewWallet)
        _MerchantTileConfig(
          icon: LucideIcons.wallet,
          color: MerchantColors.emerald,
          label: isArabic ? 'المحفظة' : 'Wallet',
          onTap: () => _viewWallet(context, vendor),
        ),
      // 5. Staff (Cyan — role-gated)
      if (_canManageStaff)
        _MerchantTileConfig(
          icon: LucideIcons.users,
          color: MerchantColors.cyan,
          label: isArabic ? 'الموظفون' : 'Staff',
          onTap: () => _viewStaff(context, vendor),
        ),
      // 6. Orders (Blue)
      _MerchantTileConfig(
        icon: LucideIcons.shoppingBag,
        color: MerchantColors.blue,
        label: l10n.orders,
        badgeCount: ordersCount > 0 ? ordersCount : null,
        onTap: () => _viewOrders(context, vendor),
      ),
    ];

    // Arrange cleanly in a 3-column grid (2 rows for 6 tiles, adapts seamlessly if role hides a tile)
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 3) {
      final chunk = tiles.sublist(i, (i + 3).clamp(0, tiles.length));
      rows.add(
        Row(
          children: [
            for (var j = 0; j < 3; j++) ...[
              if (j > 0) const SizedBox(width: 8),
              Expanded(
                child: j < chunk.length
                    ? _buildActionTile(context, chunk[j])
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        ),
      );
      if (i + 3 < tiles.length) {
        rows.add(const SizedBox(height: 8));
      }
    }

    return Column(children: rows);
  }

  Widget _buildActionTile(BuildContext context, _MerchantTileConfig tile) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return MerchantPressable(
      onTap: tile.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 11),
        decoration: BoxDecoration(
          color: isDark
              ? MerchantColors.navy800.withValues(alpha: 0.52)
              : MerchantColors.slate50,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: MerchantColors.hairlineBorder(context)),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tile.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(tile.icon, size: 17, color: tile.color),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    tile.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            if (tile.badgeCount != null)
              PositionedDirectional(
                top: -3,
                end: -1,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5.5,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: tile.color.withValues(alpha: isDark ? 0.22 : 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: tile.color.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Text(
                    '${tile.badgeCount}',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w800,
                      fontFeatures: MerchantColors.tabularNums,
                      color: tile.color,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // =========================================================================
  // ADVANCED FILTER BOTTOM SHEET
  // =========================================================================
  Future<void> _openAdvancedFilterSheet(
    BuildContext context,
    List<dynamic> verticals,
    bool isArabic,
  ) async {
    String tempStatus = _statusFilter;
    String? tempVerticalId = _selectedVerticalId;
    bool tempContracted = _contractedOnly;

    await showMerchantBottomSheet<void>(
      context: context,
      title: isArabic ? 'تصفية التجار المتقدمة' : 'Advanced Merchant Filters',
      subtitle: isArabic
          ? 'خصّص النتائج حسب الحالة، نوع العمل، والتعاقد'
          : 'Filter merchants by status, business type, and contract',
      child: StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          final statuses = [
            ('ALL', isArabic ? 'الكل' : 'All'),
            ('OPEN', isArabic ? 'نشط الآن' : 'Active'),
            ('PENDING', isArabic ? 'قيد الانتظار' : 'Pending'),
            ('CLOSED', isArabic ? 'مغلق' : 'Closed'),
          ];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isArabic ? 'حالة المتجر' : 'Store Status',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: statuses.map((item) {
                  final selected = tempStatus == item.$1;
                  return ChoiceChip(
                    label: Text(item.$2),
                    selected: selected,
                    onSelected: (_) => setSheetState(() => tempStatus = item.$1),
                    selectedColor: MerchantColors.brand400,
                    labelStyle: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? MerchantColors.navy950
                          : Theme.of(sheetCtx).colorScheme.onSurface,
                    ),
                  );
                }).toList(),
              ),
              if (verticals.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  isArabic ? 'نوع العمل' : 'Business Type',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(isArabic ? 'الكل' : 'All'),
                      selected: tempVerticalId == null,
                      onSelected: (_) =>
                          setSheetState(() => tempVerticalId = null),
                      selectedColor: MerchantColors.brand400,
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tempVerticalId == null
                            ? MerchantColors.navy950
                            : Theme.of(sheetCtx).colorScheme.onSurface,
                      ),
                    ),
                    ...verticals.whereType<Map>().map((vert) {
                      final id = vert['id']?.toString();
                      final selected = id != null && tempVerticalId == id;
                      return ChoiceChip(
                        label: Text(_localizedVerticalName(vert, isArabic)),
                        selected: selected,
                        onSelected: (_) => setSheetState(
                          () => tempVerticalId = selected ? null : id,
                        ),
                        selectedColor: MerchantColors.brand400,
                        labelStyle: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? MerchantColors.navy950
                              : Theme.of(sheetCtx).colorScheme.onSurface,
                        ),
                      );
                    }),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  isArabic ? 'الشركاء المتعاقدون فقط' : 'Contracted Partners Only',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                value: tempContracted,
                activeTrackColor: MerchantColors.brand400,
                onChanged: (val) => setSheetState(() => tempContracted = val),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        setState(() {
                          _statusFilter = 'ALL';
                          _selectedVerticalId = null;
                          _contractedOnly = false;
                        });
                        Navigator.pop(sheetCtx);
                      },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(isArabic ? 'إعادة ضبط' : 'Clear'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: MerchantPrimaryGradientButton(
                      label: isArabic ? 'تطبيق الفلاتر' : 'Apply Filters',
                      icon: LucideIcons.check,
                      height: 46,
                      onPressed: () {
                        setState(() {
                          _statusFilter = tempStatus;
                          _selectedVerticalId = tempVerticalId;
                          _contractedOnly = tempContracted;
                        });
                        Navigator.pop(sheetCtx);
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  // =========================================================================
  // EMPTY & ERROR STATES
  // =========================================================================
  Widget _buildEmptyState(BuildContext context, bool isArabic) {
    final l10n = AppLocalizations.of(context)!;
    return MerchantSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: MerchantColors.brand400.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              LucideIcons.store,
              size: 28,
              color: MerchantColors.brand400,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _hasActiveFilters
                ? (isArabic
                    ? 'لا توجد متاجر تطابق معايير البحث'
                    : 'No merchants match your filters')
                : l10n.noVendorsFound,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _hasActiveFilters
                ? (isArabic
                    ? 'جرّب تغيير البحث أو إعادة ضبط الفلاتر لعرض جميع التجار.'
                    : 'Try adjusting your search or resetting filters.')
                : (isArabic
                    ? 'أضف أول تاجر للبدء في إدارة الفروع والمنتجات.'
                    : 'Add your first merchant to manage branches and products.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: MerchantColors.mutedText(context),
            ),
          ),
          if (_hasActiveFilters) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _resetAllFilters,
              icon: const Icon(LucideIcons.rotateCcw, size: 15),
              label: Text(isArabic ? 'إعادة ضبط الفلاتر' : 'Reset Filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context, Object? error) {
    return MerchantSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            LucideIcons.alertCircle,
            size: 40,
            color: MerchantColors.rose,
          ),
          const SizedBox(height: 12),
          Text(
            ErrorUtils.translate(context, error),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: MerchantColors.rose,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () => ref.read(vendorProvider.notifier).fetchVendors(),
            icon: const Icon(LucideIcons.refreshCw, size: 15),
            label: Text(AppLocalizations.of(context)!.retry),
          ),
        ],
      ),
    );
  }

  // =========================================================================
  // ACTION HANDLERS & NAVIGATION (100% REAL BACKEND)
  // =========================================================================
  Future<void> _quickToggleVendorStatus(dynamic v, bool nextOpen) async {
    final vendorId = (v['id'] ?? '').toString();
    if (vendorId.isEmpty) return;
    final targetStatus = nextOpen ? 'OPEN' : 'CLOSED';
    setState(() => _togglingVendorIds.add(vendorId));
    try {
      await ref
          .read(vendorProvider.notifier)
          .updateVendorStatus(vendorId, targetStatus);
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
      if (mounted) {
        setState(() => _togglingVendorIds.remove(vendorId));
      }
    }
  }

  Future<void> _openAddVendorDialog(BuildContext context) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => AddVendorDialog(userRole: widget.userRole),
    );
    if (result != null && context.mounted) {
      try {
        await ref.read(vendorProvider.notifier).createVendor(result);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context)!.common_success_resource_created,
              ),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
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

  Future<void> _showEditVendorDialog(BuildContext context, dynamic v) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) =>
          AddVendorDialog(vendor: v, userRole: widget.userRole),
    );
    if (result != null && context.mounted) {
      try {
        await ref.read(vendorProvider.notifier).updateVendor(v['id'], result);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                AppLocalizations.of(context)!.common_success_resource_updated,
              ),
              backgroundColor: AppColors.success,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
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

  Future<void> _openAdjustWalletDialog(BuildContext context, dynamic v) async {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => ManualTransactionDialog(
        entityId: (v['id'] ?? '').toString(),
        isVendor: true,
        currentBalance: _walletBalanceFor(v),
        entityName: _primaryVendorName(v, isArabic),
      ),
    );
    if (result == true && mounted) {
      ref.read(vendorProvider.notifier).fetchVendors();
    }
  }

  Future<void> _callVendor(dynamic v) async {
    String? phone = v['phone']?.toString();
    if ((phone == null || phone.trim().isEmpty) &&
        v['branches'] != null &&
        (v['branches'] as List).isNotEmpty) {
      phone = v['branches'][0]['phone']?.toString();
    }

    await ExternalActionLauncher.callPhone(
      phone,
      context: mounted ? context : null,
    );
  }

  void _viewBranches(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BranchesScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          vendorLogo: v['logo']?.toString(),
          userRole: widget.userRole,
        ),
      ),
    );
  }

  void _viewMenuAndProducts(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VendorMenuProductsScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          vendorLogo: v['logo']?.toString(),
          vendorType: (v['vertical']?['slug'] ??
                  v['vertical']?['name'] ??
                  v['type'])
              ?.toString(),
          isAdmin: widget.userRole != 'VENDOR_MEMBER',
        ),
      ),
    );
  }

  void _viewReports(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VendorReportsScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          vendorLogo: v['logo']?.toString(),
          vendorType: (v['vertical']?['slug'] ??
                  v['vertical']?['name'] ??
                  v['type'])
              ?.toString(),
          isAdmin: widget.userRole != 'VENDOR_MEMBER',
        ),
      ),
    );
  }

  void _viewWallet(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final comm = v['commissionRate'];
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AdminVendorWalletScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          vendorLogo: v['logo']?.toString(),
          commissionRate: comm is num
              ? comm
              : num.tryParse(comm?.toString() ?? ''),
          canManageFinance: _canManageFinance,
        ),
      ),
    );
  }

  void _viewStaff(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VendorMembersScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          userRole: widget.userRole,
          vendorRole: widget.vendorRole,
        ),
      ),
    );
  }

  void _viewOrders(BuildContext context, dynamic v) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => VendorOrdersScreen(
          vendorId: (v['id'] ?? '').toString(),
          vendorName: _primaryVendorName(v, isArabic),
          vendorLogo: v['logo']?.toString(),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, dynamic v) async {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    final displayName = _primaryVendorName(v, isArabic);
    final confirmed = await AppConfirmDialog.show(
      context,
      title: l10n.deleteConfirmTitle,
      message: isArabic
          ? 'هل أنت متأكد من حذف "$displayName" نهائياً مع جميع فروعه ومنتجاته وبياناته؟ لا يمكن التراجع عن هذا الإجراء. (إذا كنت تريد إيقافه مؤقتاً، استخدم حالة "موقوف" بدلاً من الحذف.)'
          : 'Are you sure you want to permanently delete "$displayName" along with all of its branches, products, and data? This cannot be undone. (Use "Suspended" status to pause temporarily instead.)',
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      icon: LucideIcons.trash2,
      confirmIcon: LucideIcons.trash2,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref.read(vendorProvider.notifier).deleteVendor(v['id']);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.common_success_resource_deleted),
            backgroundColor: AppColors.success,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  String _translateStatus(BuildContext context, String status) {
    final l10n = AppLocalizations.of(context)!;
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';
    switch (status) {
      case 'OPEN':
        return l10n.open;
      case 'CLOSED':
        return l10n.closed;
      case 'CLOSED_HOURS':
        return isArabic ? 'مغلق (خارج الدوام)' : 'CLOSED (OFF-HOURS)';
      case 'PAUSED':
        return l10n.paused;
      case 'SUSPENDED':
        return l10n.suspended;
      default:
        return status;
    }
  }

  void _confirmStatusChange(BuildContext context, dynamic v) {
    final l10n = AppLocalizations.of(context)!;
    final currentStatus = (v['status'] ?? 'CLOSED').toString().toUpperCase();
    const statuses = ['OPEN', 'CLOSED', 'PAUSED', 'SUSPENDED'];

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        final theme = Theme.of(dialogCtx);
        return AppDialog(
          maxWidth: 440,
          header: AppDialogHeader(
            icon: LucideIcons.activity,
            title: l10n.changeStatusTitle,
            subtitle: (v['storeName'] ?? '').toString(),
            onClose: () => Navigator.pop(dialogCtx),
          ),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: statuses.asMap().entries.map((entry) {
              final index = entry.key;
              final status = entry.value;
              final isSelected = status == currentStatus;
              final Color statusColor = switch (status) {
                'OPEN' => AppColors.success,
                'CLOSED' => AppColors.error,
                'PAUSED' => AppColors.warning,
                _ => AppColors.textMuted,
              };

              return Padding(
                padding: EdgeInsets.only(
                  bottom: index == statuses.length - 1 ? 0 : 10,
                ),
                child: InkWell(
                  onTap: () {
                    Navigator.pop(dialogCtx);
                    if (!isSelected) {
                      ref
                          .read(vendorProvider.notifier)
                          .updateVendorStatus(v['id'], status);
                    }
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: AppDialogSectionCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    backgroundColor: isSelected
                        ? statusColor.withValues(alpha: 0.1)
                        : null,
                    borderColor: isSelected
                        ? statusColor.withValues(alpha: 0.45)
                        : null,
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: statusColor,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            _translateStatus(dialogCtx, status),
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: theme.colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (isSelected)
                          Icon(
                            LucideIcons.checkCircle2,
                            size: 18,
                            color: statusColor,
                          ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          footer: AppDialogFooter(
            cancelLabel: l10n.cancel,
            onCancel: () => Navigator.pop(dialogCtx),
          ),
        );
      },
    );
  }
}

class _MerchantTileConfig {
  final IconData icon;
  final Color color;
  final String label;
  final int? badgeCount;
  final VoidCallback onTap;

  const _MerchantTileConfig({
    required this.icon,
    required this.color,
    required this.label,
    this.badgeCount,
    required this.onTap,
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/utils/error_utils.dart';

import '../data/wallet_localization.dart';

/// Platform-wide Recent Transactions ledger for Admins (`MANAGE_FINANCE`) and
/// Super Admins (`GET /wallet/admin/platform-transactions`).
class PlatformTransactionsScreen extends ConsumerStatefulWidget {
  const PlatformTransactionsScreen({super.key});

  @override
  ConsumerState<PlatformTransactionsScreen> createState() =>
      _PlatformTransactionsScreenState();
}

class _PlatformTransactionsScreenState
    extends ConsumerState<PlatformTransactionsScreen> {
  static final _moneyFmt = NumberFormat('#,##0.00', 'en_US');
  static final _intFmt = NumberFormat('#,##0', 'en_US');

  final TextEditingController _searchController = TextEditingController();

  String _source = 'ALL';
  String _type = 'ALL';
  DateTimeRange? _dateRange;
  int _page = 1;
  static const int _pageSize = 30;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isExporting = false;
  String? _error;

  List<Map<String, dynamic>> _items = const [];
  Map<String, dynamic> _summary = const {};
  int _total = 0;
  int _totalPages = 1;

  bool get _isArabic => Localizations.localeOf(context).languageCode == 'ar';

  @override
  void initState() {
    super.initState();
    _fetch(reset: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  static int _asInt(dynamic v, [int fallback = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  Future<void> _fetch({bool reset = true}) async {
    if (reset) {
      setState(() {
        _isLoading = true;
        _error = null;
        _page = 1;
      });
    } else {
      if (_isLoadingMore || _page >= _totalPages) return;
      setState(() {
        _isLoadingMore = true;
        _page += 1;
      });
    }

    try {
      final repo = ref.read(adminWalletRepositoryProvider);
      final raw = await repo.walletGetPlatformTransactions(
        source: _source,
        type: _type == 'ALL' ? null : _type,
        search: _searchController.text.trim().isEmpty
            ? null
            : _searchController.text.trim(),
        from: _dateRange?.start.toUtc().toIso8601String(),
        to: _dateRange != null
            ? DateTime(
                _dateRange!.end.year,
                _dateRange!.end.month,
                _dateRange!.end.day,
                23,
                59,
                59,
                999,
              ).toUtc().toIso8601String()
            : null,
        page: _page,
        limit: _pageSize,
      );

      if (!mounted) return;
      final data =
          raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final rawItems = (data['items'] as List?) ?? const [];
      final parsedItems = rawItems
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final rawSummary = data['summary'] is Map
          ? Map<String, dynamic>.from(data['summary'] as Map)
          : <String, dynamic>{};

      setState(() {
        _items = reset ? parsedItems : [..._items, ...parsedItems];
        _summary = rawSummary;
        _total = _asInt(data['total'], parsedItems.length);
        _totalPages = _asInt(data['totalPages'], 1).clamp(1, 9999);
        _isLoading = false;
        _isLoadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isLoadingMore = false;
        _error = ErrorUtils.translate(context, e);
      });
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await AppDateRangePicker.show(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now,
      helpText: _isArabic ? 'اختر الفترة الزمنية' : 'Select Date Range',
      saveText: _isArabic ? 'تطبيق' : 'Apply',
      initialDateRange: _dateRange,
    );
    if (picked != null && mounted) {
      setState(() => _dateRange = picked);
      _fetch(reset: true);
    }
  }

  Future<void> _exportReport() async {
    if (_isExporting) return;
    final ar = _isArabic;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading:
                  const Icon(LucideIcons.fileText, color: AppColors.primary),
              title: Text(ar ? 'تصدير PDF' : 'Export PDF'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(
                LucideIcons.fileSpreadsheet,
                color: AppColors.success,
              ),
              title: Text(ar ? 'تصدير Excel (CSV)' : 'Export Excel (CSV)'),
              onTap: () => Navigator.pop(ctx, 'csv'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    setState(() => _isExporting = true);
    try {
      final section = ExportSection(
        title: ar ? 'المعاملات الأخيرة للمنصة' : 'Platform Recent Transactions',
        headers: ar
            ? const ['التاريخ', 'نوع المعاملة', 'الجهة', 'الحساب', 'رقم الطلب', 'المبلغ', 'الرصيد بعد']
            : const ['Date', 'Type', 'Entity', 'Role', 'Order', 'Amount', 'Balance After'],
        rows: _items.map((tx) {
          final name = ar
              ? (tx['entityNameAr'] ?? tx['entityName'] ?? '').toString()
              : (tx['entityName'] ?? tx['entityNameAr'] ?? '').toString();
          return [
            WalletLocalization.formatDateTime(tx['createdAt'], isArabic: ar),
            WalletLocalization.typeLabel(
              tx['type']?.toString() ?? '',
              isArabic: ar,
            ),
            name,
            _sourceLabel(tx['source']?.toString() ?? '', ar),
            (tx['orderNumber'] ?? '').toString(),
            _asDouble(tx['amount']).toStringAsFixed(2),
            _asDouble(tx['balanceAfter']).toStringAsFixed(2),
          ];
        }).toList(),
      );

      final title = ar
          ? 'تقرير المعاملات الأخيرة للمنصة'
          : 'Platform Recent Transactions Report';
      final filename =
          'platform_transactions_${DateTime.now().millisecondsSinceEpoch}';

      if (!mounted) return;
      if (choice == 'csv') {
        await DataExportService.exportSectionsCsv(
          context: context,
          title: title,
          sections: [section],
          filename: filename,
        );
      } else {
        await DataExportService.exportSectionsPdf(
          context: context,
          title: title,
          sections: [section],
          filename: filename,
          isRtl: ar,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  String _sourceLabel(String source, bool ar) {
    switch (source.toUpperCase()) {
      case 'DRIVER':
        return ar ? 'سائق' : 'Driver';
      case 'VENDOR':
        return ar ? 'متجر' : 'Vendor';
      case 'DRIVER_MANAGER':
        return ar ? 'مسؤول سائقين' : 'Manager';
      default:
        return source;
    }
  }

  (IconData, Color) _txStyle(String rawType, double amount) {
    switch (rawType.toUpperCase()) {
      case 'PENALTY':
      case 'BRONZE_PENALTY':
      case 'COMMISSION_DEDUCTION':
        return (LucideIcons.triangleAlert, AppColors.error);
      case 'DELIVERY_FEE':
        return (LucideIcons.bike, AppColors.success);
      case 'CASH_COLLECTED':
        return (LucideIcons.handCoins, AppColors.warning);
      case 'CASH_HANDED_TO_VENDOR':
        return (LucideIcons.store, AppColors.success);
      case 'ORDER_REVENUE':
        return (LucideIcons.shoppingBag, AppColors.success);
      case 'DELIVERY_SHARE':
        return (LucideIcons.userCheck, AppColors.info);
      case 'BONUS':
        return (LucideIcons.award, AppColors.primary);
      case 'PAYOUT':
        return (LucideIcons.banknote, AppColors.info);
      default:
        return (
          amount >= 0 ? LucideIcons.arrowDownLeft : LucideIcons.arrowUpRight,
          amount >= 0 ? AppColors.success : AppColors.error,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ar = _isArabic;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final currency = WalletLocalization.currency(ar);

    final totalInflow = _asDouble(_summary['totalInflow']);
    final totalOutflow = _asDouble(_summary['totalOutflow']);

    final sourceChips = [
      ('ALL', ar ? 'الكل' : 'All'),
      ('DRIVER', ar ? 'السائقون' : 'Drivers'),
      ('VENDOR', ar ? 'المتاجر' : 'Vendors'),
      ('DRIVER_MANAGER', ar ? 'مسؤولو السائقين' : 'Managers'),
    ];

    final typeChips = [
      ('ALL', ar ? 'كل الأنواع' : 'All Types'),
      ('DELIVERY_FEE', ar ? 'أرباح التوصيل' : 'Delivery Earnings'),
      ('CASH_COLLECTED', ar ? 'نقدية محصلة' : 'Cash Collected'),
      ('CASH_HANDED_TO_VENDOR', ar ? 'نقدية للمتجر' : 'Cash to Store'),
      ('ORDER_REVENUE', ar ? 'إيراد طلب' : 'Order Revenue'),
      ('COMMISSION_DEDUCTION', ar ? 'خصم عمولة' : 'Commission'),
      ('DELIVERY_SHARE', ar ? 'نسبة المشرف' : 'Manager Share'),
      ('PENALTY', ar ? 'غرامة' : 'Penalty'),
      ('BONUS', ar ? 'مكافأة' : 'Bonus'),
      ('PAYOUT', ar ? 'صرف / تسوية' : 'Payout'),
      ('ADJUSTMENT', ar ? 'تسوية' : 'Adjustment'),
    ];

    return AppRefreshIndicator(
      onRefresh: () => _fetch(reset: true),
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
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(
                            LucideIcons.circleAlert,
                            size: 46,
                            color: AppColors.error,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            _error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.error),
                          ),
                          const SizedBox(height: 16),
                          ElevatedButton.icon(
                            onPressed: () => _fetch(reset: true),
                            icon: const Icon(LucideIcons.refreshCw, size: 16),
                            label: Text(ar ? 'إعادة المحاولة' : 'Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final isPhone = constraints.maxWidth < 650;
                    final hPad = isPhone ? 14.0 : 22.0;

                    return ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(hPad, 10, hPad, 28),
                      children: [
                        // ── Compact Summary Strip ────────────────────────
                        Row(
                          children: [
                            Expanded(
                              child: _buildFlowCard(
                                label: ar ? 'إجمالي الإيداعات' : 'Inflow',
                                value: '+${_moneyFmt.format(totalInflow)} $currency',
                                color: AppColors.success,
                                theme: theme,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildFlowCard(
                                label: ar ? 'إجمالي الخصومات' : 'Outflow',
                                value: '-${_moneyFmt.format(totalOutflow)} $currency',
                                color: AppColors.error,
                                theme: theme,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _buildFlowCard(
                                label: ar ? 'المعاملات' : 'Count',
                                value: _intFmt.format(_total),
                                color: AppColors.primary,
                                theme: theme,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // ── Search + Date Range + Export ─────────────────
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.surface,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: borderColor),
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  onSubmitted: (_) => _fetch(reset: true),
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: theme.colorScheme.onSurface,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: ar
                                        ? 'ابحث برقم الطلب أو الاسم أو الهاتف...'
                                        : 'Search order #, name, or phone...',
                                    hintStyle: TextStyle(
                                      fontSize: 12.5,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.45),
                                    ),
                                    prefixIcon: Icon(
                                      LucideIcons.search,
                                      size: 16,
                                      color: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.5),
                                    ),
                                    suffixIcon: _searchController.text.isNotEmpty
                                        ? IconButton(
                                            icon: const Icon(LucideIcons.x, size: 15),
                                            onPressed: () {
                                              _searchController.clear();
                                              _fetch(reset: true);
                                            },
                                          )
                                        : null,
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                      horizontal: 8,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildIconAction(
                              icon: LucideIcons.calendar,
                              active: _dateRange != null,
                              tooltip: ar ? 'تصفية بالتاريخ' : 'Filter by date',
                              borderColor: borderColor,
                              onTap: _pickDateRange,
                            ),
                            const SizedBox(width: 8),
                            _buildIconAction(
                              icon: LucideIcons.download,
                              loading: _isExporting,
                              tooltip: ar ? 'تصدير التقرير' : 'Export report',
                              borderColor: borderColor,
                              onTap: _exportReport,
                            ),
                          ],
                        ),
                        if (_dateRange != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: InputChip(
                              label: Text(
                                '${DateFormat('yyyy-MM-dd').format(_dateRange!.start)} → ${DateFormat('yyyy-MM-dd').format(_dateRange!.end)}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              onDeleted: () {
                                setState(() => _dateRange = null);
                                _fetch(reset: true);
                              },
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),

                        // ── Source Filter Chips ──────────────────────────
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: sourceChips.map((s) {
                              final selected = _source == s.$1;
                              return Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: ChoiceChip(
                                  label: Text(s.$2),
                                  selected: selected,
                                  selectedColor: AppColors.primary,
                                  labelStyle: TextStyle(
                                    fontSize: 12,
                                    fontWeight: selected
                                        ? FontWeight.bold
                                        : FontWeight.w600,
                                    color: selected
                                        ? AppColors.onPrimary
                                        : theme.colorScheme.onSurface,
                                  ),
                                  onSelected: (_) {
                                    setState(() => _source = s.$1);
                                    _fetch(reset: true);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // ── Transaction Type Chips ───────────────────────
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: typeChips.map((t) {
                              final selected = _type == t.$1;
                              return Padding(
                                padding: const EdgeInsetsDirectional.only(end: 8),
                                child: FilterChip(
                                  label: Text(
                                    t.$2,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  selected: selected,
                                  onSelected: (_) {
                                    setState(() => _type = t.$1);
                                    _fetch(reset: true);
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // ── Section Title ────────────────────────────────
                        Text(
                          ar ? 'المعاملات الأخيرة' : 'Recent Transactions',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 10),

                        if (_items.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 42),
                            child: Center(
                              child: Text(
                                ar
                                    ? 'لا توجد معاملات مطابقة حالياً'
                                    : 'No matching transactions found',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                          )
                        else ...[
                          ..._items.map((tx) => _buildTransactionRow(
                                tx,
                                theme: theme,
                                borderColor: borderColor,
                                ar: ar,
                                currency: currency,
                              )),
                          if (_page < _totalPages)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: OutlinedButton(
                                onPressed: _isLoadingMore
                                    ? null
                                    : () => _fetch(reset: false),
                                child: _isLoadingMore
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(ar ? 'عرض المزيد' : 'Load More'),
                              ),
                            ),
                        ],
                      ],
                    );
                  },
                ),
    );
  }

  Widget _buildFlowCard({
    required String label,
    required String value,
    required Color color,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionRow(
    Map<String, dynamic> tx, {
    required ThemeData theme,
    required Color borderColor,
    required bool ar,
    required String currency,
  }) {
    final type = tx['type']?.toString() ?? '';
    final amount = _asDouble(tx['amount']);
    final balanceAfter = _asDouble(tx['balanceAfter']);
    final (icon, accentColor) = _txStyle(type, amount);
    final entityName = ar
        ? (tx['entityNameAr'] ?? tx['entityName'] ?? '').toString()
        : (tx['entityName'] ?? tx['entityNameAr'] ?? '').toString();
    final sourceLabel = _sourceLabel(tx['source']?.toString() ?? '', ar);
    final orderNumber = tx['orderNumber']?.toString();
    final dateStr = WalletLocalization.formatDateTime(
      tx['createdAt'],
      isArabic: ar,
    );
    final amountColor = type.toUpperCase() == 'CASH_COLLECTED'
        ? AppColors.warning
        : (amount >= 0 ? AppColors.success : AppColors.error);
    final signedStr =
        '${amount > 0 ? '+' : amount < 0 ? '-' : ''}${_moneyFmt.format(amount.abs())}';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 19, color: accentColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  WalletLocalization.typeLabel(type, isArabic: ar),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '$entityName ($sourceLabel)',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface
                            .withValues(alpha: 0.78),
                      ),
                    ),
                    if (orderNumber != null && orderNumber.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          orderNumber,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  dateStr,
                  style: TextStyle(
                    fontSize: 11,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  signedStr,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900,
                    color: amountColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${ar ? 'الرصيد:' : 'Bal:'} ${_moneyFmt.format(balanceAfter)} $currency',
                style: TextStyle(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildIconAction({
    required IconData icon,
    required String tooltip,
    required Color borderColor,
    required VoidCallback onTap,
    bool active = false,
    bool loading = false,
  }) {
    final theme = Theme.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: loading ? null : onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: active
                ? AppColors.primary.withValues(alpha: 0.14)
                : theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? AppColors.primary : borderColor,
            ),
          ),
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(icon, size: 17, color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

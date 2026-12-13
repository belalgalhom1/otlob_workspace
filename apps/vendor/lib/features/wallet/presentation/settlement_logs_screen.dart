import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/utils/error_utils.dart';

import '../data/wallet_localization.dart';

/// Super Admin unified Settlement Log screen (`GET /wallet/admin/settlement-logs`).
///
/// Surfaces both:
/// 1. **Debtors & Payment Status** ("who owes money, total owed, who paid vs
///    who hasn't, and total settled").
/// 2. **Settlement History** (chronological ledger across driver top-up
///    reviews, driver settlements, vendor payouts, and driver manager payouts).
class SettlementLogsScreen extends ConsumerStatefulWidget {
  const SettlementLogsScreen({super.key});

  @override
  ConsumerState<SettlementLogsScreen> createState() =>
      _SettlementLogsScreenState();
}

class _SettlementLogsScreenState extends ConsumerState<SettlementLogsScreen> {
  static final _moneyFmt = NumberFormat('#,##0.00', 'en_US');
  static final _intFmt = NumberFormat('#,##0', 'en_US');

  final TextEditingController _searchController = TextEditingController();

  // 0 = Debtors & Payment Status, 1 = Settlement History
  int _activeView = 0;

  // Debtors sub-filter: ALL | OWES | UNSETTLED | PARTIALLY_SETTLED | SETTLED
  String _debtFilter = 'ALL';

  // History filters
  String _category = 'ALL';
  String _status = 'ALL';
  DateTimeRange? _dateRange;
  int _page = 1;
  static const int _pageSize = 30;

  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isExporting = false;
  String? _error;

  List<Map<String, dynamic>> _items = const [];
  List<Map<String, dynamic>> _accounts = const [];
  Map<String, dynamic> _summary = const {};
  Map<String, dynamic> _debtOverview = const {};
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
      final raw = await repo.walletGetSettlementLogs(
        category: _category,
        status: _status,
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
      final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
      final rawItems = (data['items'] as List?) ?? const [];
      final parsedItems = rawItems
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      final rawSummary = data['summary'] is Map
          ? Map<String, dynamic>.from(data['summary'] as Map)
          : <String, dynamic>{};
      final rawDebtOverview = data['debtOverview'] is Map
          ? Map<String, dynamic>.from(data['debtOverview'] as Map)
          : <String, dynamic>{};
      final rawAccounts = (rawDebtOverview['accounts'] as List?) ?? const [];
      final parsedAccounts = rawAccounts
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      setState(() {
        _items = reset ? parsedItems : [..._items, ...parsedItems];
        _summary = rawSummary;
        _debtOverview = rawDebtOverview;
        _accounts = parsedAccounts;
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

  static double _asDouble(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0.0;
  }

  static int _asInt(dynamic v, [int fallback = 0]) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '') ?? fallback;
  }

  List<Map<String, dynamic>> get _filteredAccounts {
    if (_debtFilter == 'ALL') return _accounts;
    if (_debtFilter == 'OWES') {
      return _accounts.where((a) => _asDouble(a['owedAmount']) > 0).toList();
    }
    return _accounts
        .where((a) => a['paymentStatus']?.toString() == _debtFilter)
        .toList();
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
              leading: const Icon(LucideIcons.fileText, color: AppColors.primary),
              title: Text(ar ? 'تصدير PDF' : 'Export PDF'),
              onTap: () => Navigator.pop(ctx, 'pdf'),
            ),
            ListTile(
              leading: const Icon(LucideIcons.fileSpreadsheet, color: AppColors.success),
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
      final sections = <ExportSection>[
        ExportSection(
          title: ar ? 'المديونيات وحالة السداد' : 'Debtors & Payment Status',
          headers: ar
              ? const ['الاسم', 'النوع', 'الهاتف', 'الحالة', 'المتبقي (المديونية)', 'إجمالي السداد', 'عدد التسويات']
              : const ['Name', 'Role', 'Phone', 'Status', 'Owed Amount', 'Total Paid', 'Settlements'],
          rows: _filteredAccounts.map((a) {
            final name = ar
                ? (a['entityNameAr'] ?? a['entityName'] ?? '').toString()
                : (a['entityName'] ?? a['entityNameAr'] ?? '').toString();
            final role = a['entityType'] == 'VENDOR'
                ? (ar ? 'متجر' : 'Vendor')
                : (ar ? 'سائق' : 'Driver');
            return [
              name,
              role,
              (a['entityPhone'] ?? '').toString(),
              _paymentStatusLabel(a['paymentStatus']?.toString() ?? '', ar),
              _asDouble(a['owedAmount']).toStringAsFixed(2),
              _asDouble(a['totalPaid']).toStringAsFixed(2),
              '${_asInt(a['settlementCount'])}',
            ];
          }).toList(),
        ),
        ExportSection(
          title: ar ? 'سجل عمليات التسوية' : 'Settlement History',
          headers: ar
              ? const ['التاريخ', 'الجهة', 'النوع', 'الحالة', 'المبلغ', 'بواسطة', 'ملاحظات']
              : const ['Date', 'Entity', 'Type', 'Status', 'Amount', 'Reviewed By', 'Notes'],
          rows: _items.map((e) {
            final name = ar
                ? (e['entityNameAr'] ?? e['entityName'] ?? '').toString()
                : (e['entityName'] ?? e['entityNameAr'] ?? '').toString();
            return [
              WalletLocalization.formatDateTime(e['createdAt'], isArabic: ar),
              name,
              WalletLocalization.typeLabel(
                e['type']?.toString() ?? '',
                isArabic: ar,
              ),
              _entryStatusLabel(e['status']?.toString() ?? '', ar),
              _asDouble(e['amount']).toStringAsFixed(2),
              (e['actorName'] ?? '').toString(),
              (e['notes'] ?? '').toString(),
            ];
          }).toList(),
        ),
      ];

      final title = ar ? 'تقرير سجل التسويات والمديونيات' : 'Settlements & Debt Report';
      final filename = 'settlement_logs_${DateTime.now().millisecondsSinceEpoch}';

      if (!mounted) return;
      if (choice == 'csv') {
        await DataExportService.exportSectionsCsv(
          context: context,
          title: title,
          sections: sections,
          filename: filename,
        );
      } else {
        await DataExportService.exportSectionsPdf(
          context: context,
          title: title,
          sections: sections,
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

  String _paymentStatusLabel(String status, bool ar) {
    switch (status.toUpperCase()) {
      case 'UNSETTLED':
        return ar ? 'لم يسدد' : 'Unpaid';
      case 'PARTIALLY_SETTLED':
        return ar ? 'سدد جزئياً' : 'Partially Paid';
      case 'SETTLED':
        return ar ? 'تم السداد' : 'Paid';
      default:
        return status;
    }
  }

  String _entryStatusLabel(String status, bool ar) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return ar ? 'مقبول' : 'Approved';
      case 'REJECTED':
        return ar ? 'مرفوض' : 'Rejected';
      case 'PENDING':
        return ar ? 'معلق' : 'Pending';
      case 'COMPLETED':
        return ar ? 'مكتمل' : 'Completed';
      default:
        return status;
    }
  }

  Color _paymentStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'UNSETTLED':
        return AppColors.error;
      case 'PARTIALLY_SETTLED':
        return AppColors.warning;
      case 'SETTLED':
        return AppColors.success;
      default:
        return AppColors.primary;
    }
  }

  Color _entryStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
      case 'COMPLETED':
        return AppColors.success;
      case 'REJECTED':
        return AppColors.error;
      case 'PENDING':
        return AppColors.warning;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final ar = _isArabic;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final currency = WalletLocalization.currency(ar);

    final totalOwed = _asDouble(
      _debtOverview['totalOwedAmount'] ?? _summary['totalOwedAmount'],
    );
    final totalSettled = _asDouble(
      _debtOverview['totalSettledAmount'] ?? _summary['totalSettledAmount'],
    );
    final debtorCount = _asInt(_debtOverview['debtorCount']);
    final unsettledCount =
        _asInt(_debtOverview['unsettledCount']) +
        _asInt(_debtOverview['partiallySettledCount']);
    final settledCount = _asInt(_debtOverview['settledCount']);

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
                        // ── 4 KPI Summary Cards ──────────────────────────
                        _buildKpiGrid(
                          isPhone: isPhone,
                          isDark: isDark,
                          borderColor: borderColor,
                          ar: ar,
                          currency: currency,
                          totalOwed: totalOwed,
                          totalSettled: totalSettled,
                          debtorCount: debtorCount,
                          unsettledCount: unsettledCount,
                          settledCount: settledCount,
                        ),
                        const SizedBox(height: 14),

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
                                        ? 'ابحث بالاسم أو الهاتف أو الملاحظات...'
                                        : 'Search name, phone, or notes...',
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
                        const SizedBox(height: 14),

                        // ── View Switcher: Debtors vs History ────────────
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _buildSegmentButton(
                                  label: ar
                                      ? 'المديونيات وحالة السداد (${_accounts.length})'
                                      : 'Debtors & Status (${_accounts.length})',
                                  icon: LucideIcons.users,
                                  selected: _activeView == 0,
                                  onTap: () => setState(() => _activeView = 0),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _buildSegmentButton(
                                  label: ar
                                      ? 'سجل التسويات ($_total)'
                                      : 'History ($_total)',
                                  icon: LucideIcons.history,
                                  selected: _activeView == 1,
                                  onTap: () => setState(() => _activeView = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),

                        if (_activeView == 0)
                          ..._buildDebtorsSection(
                            theme: theme,
                            isDark: isDark,
                            borderColor: borderColor,
                            ar: ar,
                            currency: currency,
                          )
                        else
                          ..._buildHistorySection(
                            theme: theme,
                            isDark: isDark,
                            borderColor: borderColor,
                            ar: ar,
                            currency: currency,
                          ),
                      ],
                    );
                  },
                ),
    );
  }

  Widget _buildKpiGrid({
    required bool isPhone,
    required bool isDark,
    required Color borderColor,
    required bool ar,
    required String currency,
    required double totalOwed,
    required double totalSettled,
    required int debtorCount,
    required int unsettledCount,
    required int settledCount,
  }) {
    final cards = [
      _KpiCardData(
        title: ar ? 'إجمالي المديونيات (الفلوس عليهم)' : 'Total Owed',
        value: '${_moneyFmt.format(totalOwed)} $currency',
        subtitle: ar ? '$debtorCount حساب عليه فلوس' : '$debtorCount owing',
        icon: LucideIcons.circleAlert,
        color: AppColors.error,
      ),
      _KpiCardData(
        title: ar ? 'إجمالي السداد' : 'Total Settled',
        value: '${_moneyFmt.format(totalSettled)} $currency',
        subtitle: ar ? 'إجمالي التسويات المكتملة' : 'Completed settlements',
        icon: LucideIcons.circleCheck,
        color: AppColors.success,
      ),
      _KpiCardData(
        title: ar ? 'لم يسددوا بالكامل' : 'Unpaid / Partial',
        value: _intFmt.format(unsettledCount),
        subtitle: ar ? 'حسابات عليها متبقي' : 'Pending full settlement',
        icon: LucideIcons.clock,
        color: AppColors.warning,
      ),
      _KpiCardData(
        title: ar ? 'تم السداد' : 'Fully Settled',
        value: _intFmt.format(settledCount),
        subtitle: ar ? 'حسابات سددت بالكامل' : 'Cleared accounts',
        icon: LucideIcons.badgeCheck,
        color: AppColors.info,
      ),
    ];

    if (isPhone) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: _buildKpiCard(cards[0], isDark, borderColor)),
              const SizedBox(width: 10),
              Expanded(child: _buildKpiCard(cards[1], isDark, borderColor)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _buildKpiCard(cards[2], isDark, borderColor)),
              const SizedBox(width: 10),
              Expanded(child: _buildKpiCard(cards[3], isDark, borderColor)),
            ],
          ),
        ],
      );
    }

    return Row(
      children: [
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: _buildKpiCard(cards[i], isDark, borderColor)),
        ],
      ],
    );
  }

  Widget _buildKpiCard(_KpiCardData data, bool isDark, Color borderColor) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: data.color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: data.color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(data.icon, size: 15, color: data.color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  data.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              data.value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: data.color,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            data.subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDebtorsSection({
    required ThemeData theme,
    required bool isDark,
    required Color borderColor,
    required bool ar,
    required String currency,
  }) {
    final filterOptions = [
      ('ALL', ar ? 'الكل' : 'All'),
      ('OWES', ar ? 'عليهم فلوس' : 'Owes Money'),
      ('UNSETTLED', ar ? 'لم يسدد' : 'Unpaid'),
      ('PARTIALLY_SETTLED', ar ? 'سدد جزئياً' : 'Partial'),
      ('SETTLED', ar ? 'تم السداد' : 'Paid'),
    ];

    final list = _filteredAccounts;

    return [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: filterOptions.map((opt) {
            final selected = _debtFilter == opt.$1;
            final chipColor = opt.$1 == 'OWES' || opt.$1 == 'UNSETTLED'
                ? AppColors.error
                : (opt.$1 == 'SETTLED' ? AppColors.success : AppColors.primary);
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(opt.$2),
                selected: selected,
                selectedColor: chipColor,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: selected
                      ? (chipColor == AppColors.primary
                          ? AppColors.onPrimary
                          : Colors.white)
                      : theme.colorScheme.onSurface,
                ),
                onSelected: (_) => setState(() => _debtFilter = opt.$1),
              ),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 12),
      if (list.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 42),
          child: Center(
            child: Column(
              children: [
                Icon(
                  LucideIcons.circleCheck,
                  size: 46,
                  color: AppColors.success.withValues(alpha: 0.45),
                ),
                const SizedBox(height: 10),
                Text(
                  ar
                      ? 'لا توجد حسابات مطابقة لهذا الفلتر حالياً'
                      : 'No accounts match this filter right now',
                  style: TextStyle(
                    fontSize: 14,
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
              ],
            ),
          ),
        )
      else
        ...list.map((acc) => _buildAccountStatusCard(
              acc,
              theme: theme,
              isDark: isDark,
              borderColor: borderColor,
              ar: ar,
              currency: currency,
            )),
    ];
  }

  Widget _buildAccountStatusCard(
    Map<String, dynamic> acc, {
    required ThemeData theme,
    required bool isDark,
    required Color borderColor,
    required bool ar,
    required String currency,
  }) {
    final name = ar
        ? (acc['entityNameAr'] ?? acc['entityName'] ?? '').toString()
        : (acc['entityName'] ?? acc['entityNameAr'] ?? '').toString();
    final phone = acc['entityPhone']?.toString();
    final avatar = acc['entityAvatar']?.toString();
    final isVendor = acc['entityType']?.toString() == 'VENDOR';
    final status = acc['paymentStatus']?.toString() ?? 'SETTLED';
    final statusColor = _paymentStatusColor(status);
    final owed = _asDouble(acc['owedAmount']);
    final paid = _asDouble(acc['totalPaid']);
    final count = _asInt(acc['settlementCount']);
    final lastSettled = acc['lastSettledAt'];

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: owed > 0
              ? AppColors.error.withValues(alpha: 0.3)
              : borderColor,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppNetworkAvatar(
                imageUrl: ImageUtils.formatImageUrl(avatar),
                size: 40,
                borderRadius: isVendor ? 10 : 20,
                fallbackIcon: isVendor ? LucideIcons.store : LucideIcons.truck,
                fallbackIconSize: 18,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            isVendor
                                ? (ar ? 'متجر' : 'Vendor')
                                : (ar ? 'سائق' : 'Driver'),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (phone != null && phone.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        phone,
                        style: TextStyle(
                          fontSize: 12,
                          color: theme.colorScheme.onSurface
                              .withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  _paymentStatusLabel(status, ar),
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Divider(height: 1, color: borderColor),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildInlineMetric(
                  label: ar ? 'الفلوس اللي عليه (المديونية)' : 'Owed Balance',
                  value: '${_moneyFmt.format(owed)} $currency',
                  color: owed > 0 ? AppColors.error : AppColors.success,
                  theme: theme,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildInlineMetric(
                  label: ar ? 'إجمالي ما سدده' : 'Total Paid',
                  value: '${_moneyFmt.format(paid)} $currency',
                  color: AppColors.success,
                  theme: theme,
                ),
              ),
            ],
          ),
          if (lastSettled != null || count > 0) ...[
            const SizedBox(height: 6),
            Text(
              ar
                  ? 'عدد التسويات: $count${lastSettled != null ? ' • آخر سداد: ${WalletLocalization.formatDateTime(lastSettled, isArabic: true)}' : ''}'
                  : 'Settlements: $count${lastSettled != null ? ' • Last paid: ${WalletLocalization.formatDateTime(lastSettled, isArabic: false)}' : ''}',
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInlineMetric({
    required String label,
    required String value,
    required Color color,
    required ThemeData theme,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10.5,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.65),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: color,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildHistorySection({
    required ThemeData theme,
    required bool isDark,
    required Color borderColor,
    required bool ar,
    required String currency,
  }) {
    final categories = [
      ('ALL', ar ? 'الكل' : 'All'),
      ('TOPUP_REQUEST', ar ? 'شحن السائقين' : 'Driver Top-Ups'),
      ('DRIVER_SETTLEMENT', ar ? 'تسويات السائقين' : 'Driver Settlements'),
      ('VENDOR_SETTLEMENT', ar ? 'صرف المتاجر' : 'Vendor Payouts'),
      ('DRIVER_MANAGER_SETTLEMENT', ar ? 'صرف المشرفين' : 'Manager Payouts'),
    ];
    final statuses = [
      ('ALL', ar ? 'كل الحالات' : 'All Statuses'),
      ('APPROVED', ar ? 'مقبول' : 'Approved'),
      ('COMPLETED', ar ? 'مكتمل' : 'Completed'),
      ('PENDING', ar ? 'معلق' : 'Pending'),
      ('REJECTED', ar ? 'مرفوض' : 'Rejected'),
    ];

    return [
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: categories.map((c) {
            final selected = _category == c.$1;
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(
                label: Text(c.$2),
                selected: selected,
                selectedColor: AppColors.primary,
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: selected
                      ? AppColors.onPrimary
                      : theme.colorScheme.onSurface,
                ),
                onSelected: (_) {
                  setState(() => _category = c.$1);
                  _fetch(reset: true);
                },
              ),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 8),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: statuses.map((st) {
            final selected = _status == st.$1;
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilterChip(
                label: Text(st.$2, style: const TextStyle(fontSize: 11.5)),
                selected: selected,
                onSelected: (_) {
                  setState(() => _status = st.$1);
                  _fetch(reset: true);
                },
              ),
            );
          }).toList(),
        ),
      ),
      const SizedBox(height: 12),
      if (_items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 42),
          child: Center(
            child: Text(
              ar ? 'لا توجد عمليات تسوية في هذه الفترة' : 'No settlement records found',
              style: TextStyle(
                fontSize: 14,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
        )
      else ...[
        ..._items.map((item) => _buildHistoryCard(
              item,
              theme: theme,
              borderColor: borderColor,
              ar: ar,
              currency: currency,
            )),
        if (_page < _totalPages)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: OutlinedButton(
              onPressed: _isLoadingMore ? null : () => _fetch(reset: false),
              child: _isLoadingMore
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(ar ? 'عرض المزيد' : 'Load More'),
            ),
          ),
      ],
    ];
  }

  Widget _buildHistoryCard(
    Map<String, dynamic> item, {
    required ThemeData theme,
    required Color borderColor,
    required bool ar,
    required String currency,
  }) {
    final name = ar
        ? (item['entityNameAr'] ?? item['entityName'] ?? '').toString()
        : (item['entityName'] ?? item['entityNameAr'] ?? '').toString();
    final type = item['type']?.toString() ?? '';
    final status = item['status']?.toString() ?? '';
    final statusColor = _entryStatusColor(status);
    final amount = _asDouble(item['amount']);
    final actorName = item['actorName']?.toString();
    final notes = item['notes']?.toString();
    final walletNumber = item['platformWalletNumber']?.toString();
    final receiptUrl = item['receiptUrl']?.toString();
    final dateStr = WalletLocalization.formatDateTime(
      item['createdAt'],
      isArabic: ar,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      WalletLocalization.typeLabel(type, isArabic: ar),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$name • $dateStr',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    WalletLocalization.formatAmountWithCurrency(
                      amount,
                      isArabic: ar,
                      signed: true,
                      formatter: _moneyFmt,
                    ),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: amount >= 0 ? AppColors.success : AppColors.error,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _entryStatusLabel(status, ar),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          if ((actorName != null && actorName.isNotEmpty) ||
              (walletNumber != null && walletNumber.isNotEmpty) ||
              (notes != null && notes.isNotEmpty)) ...[
            const SizedBox(height: 8),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 4,
              children: [
                if (actorName != null && actorName.isNotEmpty)
                  Text(
                    ar ? 'بواسطة: $actorName' : 'By: $actorName',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                if (walletNumber != null && walletNumber.isNotEmpty)
                  Text(
                    ar ? 'محفظة: $walletNumber' : 'Wallet: $walletNumber',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
              ],
            ),
            if (notes != null && notes.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                notes,
                style: TextStyle(
                  fontSize: 12,
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ],
          ],
          if (receiptUrl != null && receiptUrl.isNotEmpty) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => _showReceiptPreview(receiptUrl),
                icon: const Icon(LucideIcons.image, size: 15),
                label: Text(ar ? 'عرض إيصال التحويل' : 'View Receipt'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showReceiptPreview(String url) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Stack(
          children: [
            InteractiveViewer(
              child: Image.network(
                ImageUtils.formatImageUrl(url),
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Icon(LucideIcons.imageOff, size: 42),
                ),
              ),
            ),
            PositionedDirectional(
              top: 6,
              end: 6,
              child: IconButton(
                onPressed: () => Navigator.pop(ctx),
                icon: const Icon(LucideIcons.x),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentButton({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected
                  ? AppColors.onPrimary
                  : theme.colorScheme.onSurface.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.w600,
                  color: selected
                      ? AppColors.onPrimary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          ],
        ),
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
                : Icon(
                    icon,
                    size: 17,
                    color: active ? AppColors.primary : AppColors.primary,
                  ),
          ),
        ),
      ),
    );
  }
}

class _KpiCardData {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;

  const _KpiCardData({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
  });
}

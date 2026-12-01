import 'package:vendor/core/widgets/dashboard_search_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:core/core.dart';
import 'package:data/providers.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:vendor/features/wallet/presentation/driver_manager_wallet_screen.dart';
import 'package:vendor/features/wallet/presentation/widgets/driver_manager_payout_dialog.dart';
import '../data/driver_models.dart';
import '../data/driver_providers.dart';

const Color _neutral500 = Color(0xFF6B7280);
const Color _neutral400 = Color(0xFF9CA3AF);

class DriverManagersScreen extends ConsumerStatefulWidget {
  final bool isEmbedded;
  const DriverManagersScreen({super.key, this.isEmbedded = true});

  @override
  ConsumerState<DriverManagersScreen> createState() => _DriverManagersScreenState();
}

class _DriverManagersScreenState extends ConsumerState<DriverManagersScreen> {
  bool _isLoading = true;
  bool _canManageFinance = false;
  String? _error;
  List<dynamic> _managers = [];
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadPermissions();
    _loadManagers();
  }

  Future<void> _loadPermissions() async {
    try {
      final authRepo = ref.read(sharedAuthRepositoryProvider);
      final role = await authRepo.getUserRole();
      final perms = await authRepo.getUserPermissions();
      if (!mounted) return;
      setState(() {
        _canManageFinance =
            role == 'SUPER_ADMIN' || perms.contains('MANAGE_FINANCE');
      });
    } catch (_) {}
  }

  Future<void> _loadManagers({bool silent = false}) async {
    if (!silent || _managers.isEmpty) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    } else {
      _error = null;
    }

    try {
      final repo = ref.read(adminDriversRepositoryProvider);
      final res = await repo.listDriverManagers();
      if (mounted) {
        setState(() {
          _managers = res is List ? res : [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ErrorUtils.translate(context, e);
          _isLoading = false;
        });
      }
    }
  }

  bool get _isAr => Localizations.localeOf(context).languageCode == 'ar';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isMobile = MediaQuery.of(context).size.width < 600;

    final filteredManagers = _managers.where((m) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = (m['name'] ?? '').toString().toLowerCase();
      final email = (m['email'] ?? '').toString().toLowerCase();
      final phone = (m['phone'] ?? '').toString().toLowerCase();
      return name.contains(q) || email.contains(q) || phone.contains(q);
    }).toList();

    final isStandalone = !widget.isEmbedded;

    final contentWidget = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isEmbedded) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  _isAr
                      ? 'إدارة وتعيين السائقين لمسؤولي السائقين ومتابعة محافظهم وعمولاتهم'
                      : 'Assign drivers to managers, oversee scopes, and track manager wallets',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              IconButton(
                onPressed: _isLoading ? null : _loadManagers,
                icon: const Icon(LucideIcons.refreshCw, size: 18),
                tooltip: _isAr ? 'تحديث' : 'Refresh',
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],

        // Modern Dashboard Search Bar
        DashboardSearchBar(
          controller: _searchController,
          hintText: _isAr ? 'بحث بالاسم، البريد أو الهاتف...' : 'Search by name, email, or phone...',
          onChanged: (v) => setState(() => _searchQuery = v.trim()),
          onClear: () {
            _searchController.clear();
            setState(() => _searchQuery = '');
          },
        ),
        const SizedBox(height: 16),

        // Content Area
        Expanded(
          child: AppRefreshIndicator(
            onRefresh: () => _loadManagers(silent: true),
            child: _isLoading
                ? const PullToRefreshStateBox(
                    child: CircularProgressIndicator(),
                  )
                : _error != null
                    ? PullToRefreshStateBox(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(LucideIcons.alertTriangle, color: AppColors.error, size: 36),
                            const SizedBox(height: 12),
                            Text(ErrorUtils.translate(context, _error)),
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: _loadManagers,
                              icon: const Icon(LucideIcons.refreshCw, size: 16),
                              label: Text(_isAr ? 'إعادة المحاولة' : 'Retry'),
                            ),
                          ],
                        ),
                      )
                    : filteredManagers.isEmpty
                        ? PullToRefreshStateBox(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(LucideIcons.users, size: 48, color: _neutral400),
                                const SizedBox(height: 12),
                                Text(
                                  _isAr ? 'لا يوجد مسؤولو سائقين مسجلون' : 'No driver managers found',
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _isAr
                                      ? 'يمكنك إضافة مسؤول سائقين جديد من قسم إدارة المستخدمين'
                                      : 'You can create a driver manager account from Users management',
                                  style: const TextStyle(color: _neutral500),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: filteredManagers.length,
                            separatorBuilder: (_, index) => const SizedBox(height: 16),
                            itemBuilder: (ctx, idx) {
                              final m = filteredManagers[idx];
                              return _buildManagerCard(m, theme, isDark);
                            },
                          ),
          ),
        ),
      ],
    );

    if (isStandalone) {
      return Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          backgroundColor: theme.colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(
            _isAr ? 'مسؤولو السائقين' : 'Driver Managers',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: theme.colorScheme.onSurface,
            ),
          ),
          actions: [
            IconButton(
              onPressed: _isLoading ? null : _loadManagers,
              icon: const Icon(LucideIcons.refreshCw, size: 18),
              tooltip: _isAr ? 'تحديث' : 'Refresh',
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 16 : 24,
              vertical: 12,
            ),
            child: contentWidget,
          ),
        ),
      );
    }

    return contentWidget;
  }

  Widget _buildManagerCard(dynamic m, ThemeData theme, bool isDark) {
    final name = (m['name'] ?? '').toString().trim();
    final avatar = m['avatar']?.toString();
    final email = (m['email'] ?? '').toString().trim();
    final phone = (m['phone'] ?? '').toString().trim();
    final userId = (m['userId'] ?? '').toString();
    final walletBalance = (m['walletBalance'] as num?)?.toDouble() ?? 0.0;
    final manageAll = m['manageAllDrivers'] == true;
    final assignedDrivers = m['assignedDrivers'] is List ? (m['assignedDrivers'] as List) : [];
    final assignedCount = ((m['assignedCount'] ?? m['assignedDriversCount']) as num?)?.toInt() ??
        assignedDrivers.length;
    final zoneName = m['zone'] is Map
        ? (_isAr ? (m['zone']['nameAr'] ?? m['zone']['name']) : m['zone']['name'])
        : null;

    final isMobile = MediaQuery.of(context).size.width < 600;
    final borderColor = isDark ? AppColors.borderDark : AppColors.borderLight;
    final secondaryTextColor = theme.colorScheme.onSurface.withValues(alpha: 0.68);

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: theme.colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: EdgeInsets.all(isMobile ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Top Section: Avatar + Name + Badges
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                AppNetworkAvatar(
                  imageUrl: ImageUtils.formatImageUrl(avatar),
                  size: 44,
                  fallbackIcon: LucideIcons.userCheck,
                  fallbackIconSize: 22,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  foregroundColor: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? (_isAr ? 'مسؤول سائقين' : 'Driver Manager') : name,
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (manageAll)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.green.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                _isAr ? 'يدير جميع السائقين' : 'Manages All Drivers',
                                style: const TextStyle(
                                  color: Colors.green,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.primary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                _isAr ? '$assignedCount سائق معين' : '$assignedCount Assigned',
                                style: const TextStyle(
                                  color: AppColors.primary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          if (zoneName != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                              ),
                              child: Text(
                                zoneName,
                                style: const TextStyle(
                                  color: Colors.orange,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // 2. Contact details (if any)
            if (email.isNotEmpty || phone.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurface.withValues(alpha: isDark ? 0.04 : 0.025),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: borderColor.withValues(alpha: 0.6)),
                ),
                child: Column(
                  children: [
                    if (email.isNotEmpty)
                      Row(
                        children: [
                          Icon(LucideIcons.mail, size: 14, color: secondaryTextColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              email,
                              style: TextStyle(
                                color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                                fontSize: 13,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    if (email.isNotEmpty && phone.isNotEmpty) const SizedBox(height: 6),
                    if (phone.isNotEmpty)
                      Row(
                        children: [
                          Icon(LucideIcons.phone, size: 14, color: secondaryTextColor),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Align(
                                alignment: _isAr ? Alignment.centerRight : Alignment.centerLeft,
                                child: Text(
                                  phone,
                                  style: TextStyle(
                                    color: theme.colorScheme.onSurface.withValues(alpha: 0.8),
                                    fontSize: 13,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 12),

            // 3. Dedicated Financial & Metric Card (Full Width - Zero Collisions)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          LucideIcons.wallet,
                          size: 20,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _isAr
                                  ? 'محفظة عمولة مسؤول السائقين'
                                  : 'Driver Manager Commission Wallet',
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryTextColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${walletBalance.toStringAsFixed(2)} ${_isAr ? 'ج.م' : 'EGP'}',
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (userId.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (_canManageFinance)
                          FilledButton.icon(
                            onPressed: walletBalance > 0
                                ? () => _openManagerPayout(
                                    userId: userId,
                                    managerName: name,
                                    walletBalance: walletBalance,
                                  )
                                : null,
                            icon: const Icon(LucideIcons.send, size: 15),
                            label: Text(
                              walletBalance > 0
                                  ? (_isAr
                                      ? 'تحويل وتصفير المحفظة'
                                      : 'Settle & Send Receipt')
                                  : (_isAr ? 'الرصيد مصفّر' : 'Settled'),
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        OutlinedButton.icon(
                          onPressed: () => _openManagerWallet(
                            userId: userId,
                            managerName: name,
                          ),
                          icon: const Icon(LucideIcons.receiptText, size: 15),
                          label: Text(
                            _isAr ? 'سجل المحفظة والإيصالات' : 'Wallet Ledger',
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(color: borderColor),
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 14),

            // 4. Drivers List Preview / Chips
            Text(
              _isAr ? 'السائقون المعينون' : 'Assigned Drivers',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            const SizedBox(height: 8),

            if (manageAll)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.green.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    const Icon(LucideIcons.checkCircle2, color: Colors.green, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _isAr
                            ? 'هذا المدير لديه صلاحية إدارة كامل أسطول السائقين بالمنصة تلقائياً.'
                            : 'This manager automatically oversees the entire driver fleet on the platform.',
                        style: const TextStyle(color: Colors.green, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              )
            else if (assignedDrivers.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  _isAr ? 'لم يتم تعيين أي سائقين لهذا المدير بعد.' : 'No drivers assigned to this manager yet.',
                  style: TextStyle(color: secondaryTextColor, fontSize: 13, fontStyle: FontStyle.italic),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: assignedDrivers.map<Widget>((d) {
                  final dName = (d['name'] ?? '').toString();
                  final dStatus = (d['status'] ?? '').toString();
                  final driverId = (d['driverId'] ?? '').toString();
                  final dAvatar = (d['avatar'] ??
                          (d['user'] is Map ? d['user']['avatar'] : null))
                      ?.toString();
                  Color statusColor = Colors.grey;
                  if (dStatus == 'ONLINE') statusColor = Colors.green;
                  if (dStatus == 'BUSY' || dStatus == 'ON_DELIVERY') statusColor = Colors.blue;
                  if (dStatus == 'ON_BREAK') statusColor = Colors.orange;

                  return Chip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        AppNetworkAvatar(
                          imageUrl: ImageUtils.formatImageUrl(dAvatar),
                          size: 20,
                          fallbackIcon: LucideIcons.user,
                          fallbackIconSize: 11,
                        ),
                        Positioned(
                          right: -1,
                          bottom: -1,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: theme.colorScheme.surface,
                                width: 1,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    label: Text(
                      dName.isEmpty ? (_isAr ? 'سائق' : 'Driver') : dName,
                      style: const TextStyle(fontSize: 12),
                    ),
                    deleteIcon: const Icon(LucideIcons.x, size: 14),
                    onDeleted: () => _confirmUnassignDriver(userId, driverId, dName),
                  );
                }).toList(),
              ),

            const SizedBox(height: 14),

            // 5. Action Buttons (Full width on mobile, right aligned on desktop)
            SizedBox(
              width: isMobile ? double.infinity : null,
              child: Align(
                alignment: isMobile ? Alignment.center : Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: () => _openAssignDriversDialog(m),
                  icon: const Icon(LucideIcons.userPlus, size: 16),
                  label: Text(_isAr ? 'تعيين / تعديل السائقين' : 'Assign / Edit Drivers'),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: borderColor),
                    minimumSize: isMobile ? const Size(double.infinity, 44) : null,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openManagerPayout({
    required String userId,
    required String managerName,
    required double walletBalance,
  }) async {
    final didPayout = await DriverManagerPayoutDialog.show(
      context,
      managerUserId: userId,
      managerName: managerName,
      currentBalance: walletBalance,
    );
    if (didPayout == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isAr
                ? 'تم تحويل المستحقات وتصفية المحفظة وإشعار المسؤول بنجاح'
                : 'Payout transferred and driver manager notified successfully',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      await _loadManagers();
    }
  }

  Future<void> _openManagerWallet({
    required String userId,
    required String managerName,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DriverManagerWalletScreen(
          userId: userId,
          managerName: managerName,
          canPayout: _canManageFinance,
        ),
      ),
    );
    if (mounted) {
      await _loadManagers();
    }
  }

  Future<void> _confirmUnassignDriver(String managerUserId, String driverId, String driverName) async {
    final confirm = await AppConfirmDialog.show(
      context,
      title: _isAr ? 'إلغاء تعيين السائق' : 'Unassign Driver',
      message: _isAr
          ? 'هل أنت متأكد من إلغاء تعيين السائق "$driverName" من هذا المدير؟'
          : 'Are you sure you want to unassign driver "$driverName" from this manager?',
      confirmLabel: _isAr ? 'إلغاء التعيين' : 'Unassign',
      cancelLabel: _isAr ? 'إلغاء' : 'Cancel',
      icon: LucideIcons.userMinus,
      confirmIcon: LucideIcons.userMinus,
      isDestructive: true,
    );

    if (confirm != true) return;

    try {
      final repo = ref.read(adminDriversRepositoryProvider);
      await repo.unassignDriversFromManager(
        driverManagerUserId: managerUserId,
        driverIds: [driverId],
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isAr ? 'تم إلغاء تعيين السائق بنجاح' : 'Driver unassigned successfully')),
        );
        ref.invalidate(driversProvider);
        _loadManagers(silent: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ErrorUtils.translate(context, e)), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _openAssignDriversDialog(dynamic manager) async {
    final managerUserId = (manager['userId'] ?? '').toString();
    final managerName = (manager['name'] ?? '').toString();
    final initialManageAll = manager['manageAllDrivers'] == true;
    final initialAssigned = manager['assignedDrivers'] is List ? (manager['assignedDrivers'] as List) : [];
    final initialSelectedIds = Set<String>.from(initialAssigned.map((d) => (d['driverId'] ?? '').toString()));

    await showDialog(
      context: context,
      builder: (ctx) => _AssignDriversDialog(
        managerUserId: managerUserId,
        managerName: managerName,
        initialManageAll: initialManageAll,
        initialSelectedDriverIds: initialSelectedIds,
        onSaved: _loadManagers,
      ),
    );
  }
}

class _AssignDriversDialog extends ConsumerStatefulWidget {
  final String managerUserId;
  final String managerName;
  final bool initialManageAll;
  final Set<String> initialSelectedDriverIds;
  final VoidCallback onSaved;

  const _AssignDriversDialog({
    required this.managerUserId,
    required this.managerName,
    required this.initialManageAll,
    required this.initialSelectedDriverIds,
    required this.onSaved,
  });

  @override
  ConsumerState<_AssignDriversDialog> createState() => _AssignDriversDialogState();
}

class _AssignDriversDialogState extends ConsumerState<_AssignDriversDialog> {
  late bool _manageAllDrivers;
  late Set<String> _selectedDriverIds;
  bool _isLoadingDrivers = true;
  bool _isSaving = false;
  String? _error;
  String? _submitError;
  List<DriverProfile> _allDrivers = [];
  String _search = '';

  @override
  void initState() {
    super.initState();
    _manageAllDrivers = widget.initialManageAll;
    _selectedDriverIds = Set<String>.from(widget.initialSelectedDriverIds);
    _loadAllDrivers();
  }

  Future<void> _loadAllDrivers() async {
    try {
      final repo = ref.read(adminDriversRepositoryProvider);
      final res = await repo.getDrivers(limit: 100);
      if (res is Map && mounted) {
        final list = res['drivers'] is List ? (res['drivers'] as List) : [];
        setState(() {
          _allDrivers = list.map((j) => DriverProfile.fromJson(j as Map<String, dynamic>)).toList();
          _isLoadingDrivers = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = ErrorUtils.translate(context, e);
          _isLoadingDrivers = false;
        });
      }
    }
  }

  bool get _isAr => Localizations.localeOf(context).languageCode == 'ar';

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _submitError = null;
    });
    try {
      final repo = ref.read(adminDriversRepositoryProvider);
      await repo.assignDriversToManager(
        driverManagerUserId: widget.managerUserId,
        manageAllDrivers: _manageAllDrivers,
        driverIds: _manageAllDrivers ? null : _selectedDriverIds.toList(),
      );
      if (mounted) {
        ref.invalidate(driversProvider);
        Navigator.pop(context);
        widget.onSaved();
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              _isAr ? 'تم تحديث تعيين السائقين بنجاح' : 'Driver assignments updated successfully',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _submitError = ErrorUtils.translate(context, e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isMobile = AppDialogStyles.isMobile(context);

    final filteredDrivers = _allDrivers.where((d) {
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return d.name.toLowerCase().contains(q) ||
          (d.nationalId ?? '').toLowerCase().contains(q) ||
          (d.vehiclePlate ?? '').toLowerCase().contains(q);
    }).toList();

    final secondaryTextColor = theme.colorScheme.onSurfaceVariant;
    final horizontalPad = isMobile ? 16.0 : 24.0;

    return AppDialog(
      maxWidth: 660,
      maxHeight: 760,
      canPop: !_isSaving,
      scrollableBody: false,
      expandBody: !_manageAllDrivers,
      bodyPadding: EdgeInsets.fromLTRB(horizontalPad, 16, horizontalPad, 16),
      header: AppDialogHeader(
        icon: LucideIcons.userPlus,
        title: _isAr
            ? 'تعيين السائقين للمدير: ${widget.managerName}'
            : 'Assign Drivers to: ${widget.managerName}',
        subtitle: _isAr
            ? 'حدد السائقين الذين يتبعون هذا المدير للحصول على العمولات وإدارة الحسابات'
            : 'Select drivers under this manager to route commissions and management',
        isCloseDisabled: _isSaving,
        onClose: () => Navigator.pop(context),
      ),
      body: Column(
        mainAxisSize: _manageAllDrivers ? MainAxisSize.min : MainAxisSize.max,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_submitError != null) ...[
            AppDialogErrorBanner(message: _submitError!),
            const SizedBox(height: 12),
          ],
          AppDialogSectionCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: SwitchListTile(
              value: _manageAllDrivers,
              onChanged: _isSaving ? null : (val) => setState(() => _manageAllDrivers = val),
              contentPadding: EdgeInsets.zero,
              activeThumbColor: AppColors.primary,
              title: Text(
                _isAr ? 'إدارة جميع السائقين تلقائياً' : 'Manage All Drivers Automatically',
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              subtitle: Text(
                _isAr
                    ? 'عند التفعيل، سيتم ربط جميع سائقي المنصة بهذا المدير دون الحاجة لتحديدهم يدوياً'
                    : 'When enabled, this manager oversees all drivers across the platform',
                style: TextStyle(fontSize: 12, color: secondaryTextColor),
              ),
            ),
          ),
          if (!_manageAllDrivers) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v.trim()),
                    decoration: AppDialogStyles.inputDecoration(
                      context,
                      hintText: _isAr ? 'بحث عن سائق...' : 'Search driver...',
                      icon: LucideIcons.search,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                AppBadgePill(
                  text: _isAr
                      ? 'المحدد: ${_selectedDriverIds.length}'
                      : 'Selected: ${_selectedDriverIds.length}',
                  accentColor: AppColors.primary,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: AppDialogStyles.subtleSurfaceColor(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppDialogStyles.borderColor(context)),
                ),
                child: _isLoadingDrivers
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: AppDialogErrorBanner(
                                message: ErrorUtils.translate(context, _error),
                              ),
                            ),
                          )
                        : filteredDrivers.isEmpty
                            ? Center(
                                child: Text(
                                  _isAr ? 'لم يتم العثور على سائقين' : 'No drivers found',
                                  style: TextStyle(color: secondaryTextColor),
                                ),
                              )
                            : ListView.separated(
                                itemCount: filteredDrivers.length,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  color: AppDialogStyles.borderColor(context),
                                ),
                                itemBuilder: (ctx, i) {
                                  final d = filteredDrivers[i];
                                  final isSelected = _selectedDriverIds.contains(d.id);
                                  final otherManager = d.driverManagerName;
                                  final isCurrentManager = d.driverManagerUserId == widget.managerUserId;

                                  return CheckboxListTile(
                                    value: isSelected,
                                    activeColor: AppColors.primary,
                                    checkColor: AppColors.onPrimary,
                                    onChanged: _isSaving
                                        ? null
                                        : (val) {
                                            setState(() {
                                              if (val == true) {
                                                _selectedDriverIds.add(d.id);
                                              } else {
                                                _selectedDriverIds.remove(d.id);
                                              }
                                            });
                                          },
                                    title: Row(
                                      children: [
                                        AppNetworkAvatar(
                                          imageUrl: ImageUtils.formatImageUrl(d.avatar),
                                          size: 26,
                                          fallbackIcon: LucideIcons.user,
                                          fallbackIconSize: 13,
                                        ),
                                        const SizedBox(width: 8),
                                        Flexible(
                                          child: Text(
                                            d.name,
                                            style: const TextStyle(fontWeight: FontWeight.w600),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        AppBadgePill(
                                          text: d.status,
                                          accentColor: d.status == 'ONLINE'
                                              ? AppColors.success
                                              : theme.colorScheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    subtitle: (otherManager != null && !isCurrentManager) || d.vehiclePlate != null
                                        ? Text(
                                            otherManager != null && !isCurrentManager
                                                ? (_isAr
                                                    ? 'معين حالياً للمدير: $otherManager (سيتم نقله لهذا المدير)'
                                                    : 'Currently assigned to: $otherManager (will be reassigned)')
                                                : '${_isAr ? 'لوحة' : 'Plate'}: ${d.vehiclePlate}',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: otherManager != null && !isCurrentManager
                                                  ? AppColors.warning
                                                  : secondaryTextColor,
                                            ),
                                          )
                                        : null,
                                    controlAffinity: ListTileControlAffinity.leading,
                                  );
                                },
                              ),
              ),
            ),
          ],
        ],
      ),
      footer: AppDialogFooter(
        cancelLabel: _isAr ? 'إلغاء' : 'Cancel',
        onCancel: () => Navigator.pop(context),
        confirmLabel: _isAr ? 'حفظ التعيينات' : 'Save Assignments',
        confirmIcon: LucideIcons.check,
        isLoading: _isSaving,
        onConfirm: _save,
      ),
    );
  }
}

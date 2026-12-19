import 'package:api/api.dart';
import 'package:data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/utils/error_utils.dart';

import '../../chat/presentation/pages/admin_chat_screen.dart';

/// Live count of PENDING partner registration requests for the Super Admin badge.
final pendingPartnerRequestsCountProvider =
    FutureProvider.autoDispose<int>((ref) async {
  try {
    final repo = ref.read(sharedPartnerRequestsRepositoryProvider);
    final res = await repo.listAllRequests(
      status: PartnerRequestStatus.PENDING,
      page: 1,
      limit: 1,
    );
    return res.pendingCount.toInt();
  } catch (_) {
    return 0;
  }
});

class PartnerRequestsScreen extends ConsumerStatefulWidget {
  final String? initialRequestId;

  const PartnerRequestsScreen({
    super.key,
    this.initialRequestId,
  });

  @override
  ConsumerState<PartnerRequestsScreen> createState() =>
      _PartnerRequestsScreenState();
}

class _PartnerRequestsScreenState extends ConsumerState<PartnerRequestsScreen> {
  final List<PartnerRequestItemDto> _items = [];
  PartnerRequestStatus? _selectedStatus;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  int _page = 1;
  int _totalPages = 1;
  int _pendingCount = 0;
  String? _chatOpeningId;
  String? _handledInitialRequestId;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadInitial);
  }

  @override
  void didUpdateWidget(covariant PartnerRequestsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialRequestId != null &&
        widget.initialRequestId!.isNotEmpty &&
        widget.initialRequestId != _handledInitialRequestId) {
      Future.microtask(() => _openRequestById(widget.initialRequestId!));
    }
  }

  Future<void> _loadInitial() async {
    await _fetchPage(reset: true);
    if (widget.initialRequestId != null &&
        widget.initialRequestId!.isNotEmpty &&
        widget.initialRequestId != _handledInitialRequestId) {
      await _openRequestById(widget.initialRequestId!);
    }
  }

  Future<void> _openRequestById(String requestId) async {
    _handledInitialRequestId = requestId;
    PartnerRequestItemDto? match;
    for (final item in _items) {
      if (item.id == requestId) {
        match = item;
        break;
      }
    }
    if (match == null) {
      try {
        match = await ref
            .read(sharedPartnerRequestsRepositoryProvider)
            .getRequestById(requestId);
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
        return;
      }
    }
    if (!mounted) return;
    await showPartnerRequestDetailsSheet(
      context,
      ref,
      request: match,
      onUpdated: (updated) {
        _replaceItem(updated);
        ref.invalidate(pendingPartnerRequestsCountProvider);
      },
    );
  }

  Future<void> _fetchPage({bool reset = false}) async {
    if (!mounted) return;
    if (reset) {
      setState(() {
        _isLoading = true;
        _error = null;
        _page = 1;
      });
    } else {
      if (_isLoadingMore || _page >= _totalPages) return;
      setState(() => _isLoadingMore = true);
    }

    try {
      final nextPage = reset ? 1 : _page + 1;
      final res = await ref
          .read(sharedPartnerRequestsRepositoryProvider)
          .listAllRequests(
            status: _selectedStatus,
            page: nextPage,
            limit: 20,
          );
      if (!mounted) return;
      setState(() {
        if (reset) {
          _items
            ..clear()
            ..addAll(res.items);
        } else {
          _items.addAll(res.items);
        }
        _page = res.page.toInt();
        _totalPages = res.totalPages.toInt();
        _pendingCount = res.pendingCount.toInt();
        _isLoading = false;
        _isLoadingMore = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = ErrorUtils.translate(context, e);
        _isLoading = false;
        _isLoadingMore = false;
      });
    }
  }

  void _replaceItem(PartnerRequestItemDto updated) {
    if (!mounted) return;
    setState(() {
      final idx = _items.indexWhere((e) => e.id == updated.id);
      if (idx >= 0) {
        if (_selectedStatus != null && updated.status != _selectedStatus) {
          _items.removeAt(idx);
        } else {
          _items[idx] = updated;
        }
      }
    });
    _fetchPage(reset: true);
  }

  Future<void> _startChatWithApplicant(PartnerRequestItemDto item) async {
    if (_chatOpeningId != null) return;
    setState(() => _chatOpeningId = item.id);
    try {
      await openDirectChatForPartnerRequest(context, ref, item);
    } finally {
      if (mounted) {
        setState(() => _chatOpeningId = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top Header + Status Filters
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                isAr
                                    ? 'طلبات الانضمام كشريك'
                                    : 'Partner Registration Requests',
                                style: const TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (_pendingCount > 0) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  isAr
                                      ? '$_pendingCount جديد'
                                      : '$_pendingCount Pending',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12,
                                    fontFeatures: [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAr
                              ? 'تواصل مع أصحاب المتاجر عبر المحادثة أو الهاتف أو واتساب مباشرة'
                              : 'Review incoming merchant applications and contact them via chat, call, or WhatsApp',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white60 : Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isAr ? 'تحديث' : 'Refresh',
                    onPressed: _isLoading ? null : () => _fetchPage(reset: true),
                    icon: const Icon(LucideIcons.refreshCw, size: 18),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(
                      label: isAr ? 'الكل' : 'All',
                      selected: _selectedStatus == null,
                      onSelected: () {
                        setState(() => _selectedStatus = null);
                        _fetchPage(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: isAr ? 'قيد المراجعة' : 'Pending',
                      selected: _selectedStatus == PartnerRequestStatus.PENDING,
                      accentColor: AppColors.primary,
                      onSelected: () {
                        setState(
                            () => _selectedStatus = PartnerRequestStatus.PENDING);
                        _fetchPage(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: isAr ? 'تم التواصل' : 'Contacted',
                      selected:
                          _selectedStatus == PartnerRequestStatus.CONTACTED,
                      accentColor: const Color(0xFF2563EB),
                      onSelected: () {
                        setState(() =>
                            _selectedStatus = PartnerRequestStatus.CONTACTED);
                        _fetchPage(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: isAr ? 'مقبول' : 'Approved',
                      selected: _selectedStatus == PartnerRequestStatus.APPROVED,
                      accentColor: AppColors.success,
                      onSelected: () {
                        setState(() =>
                            _selectedStatus = PartnerRequestStatus.APPROVED);
                        _fetchPage(reset: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      label: isAr ? 'مرفوض' : 'Rejected',
                      selected: _selectedStatus == PartnerRequestStatus.REJECTED,
                      accentColor: AppColors.error,
                      onSelected: () {
                        setState(() =>
                            _selectedStatus = PartnerRequestStatus.REJECTED);
                        _fetchPage(reset: true);
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // List Body
        Expanded(
          child: AppRefreshIndicator(
            onRefresh: () async {
              await _fetchPage(reset: true);
              ref.invalidate(pendingPartnerRequestsCountProvider);
            },
            child: _buildListBody(isAr, isDark),
          ),
        ),
      ],
    );
  }

  Widget _filterChip({
    required String label,
    required bool selected,
    required VoidCallback onSelected,
    Color? accentColor,
  }) {
    final color = accentColor ?? AppColors.primary;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          fontSize: 12.5,
          color: selected ? color : null,
        ),
      ),
      selected: selected,
      selectedColor: color.withValues(alpha: 0.16),
      side: BorderSide(
        color: selected ? color : Colors.grey.withValues(alpha: 0.25),
      ),
      onSelected: (_) => onSelected(),
    );
  }

  Widget _buildListBody(bool isAr, bool isDark) {
    if (_isLoading && _items.isEmpty) {
      return const PullToRefreshStateBox(
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && _items.isEmpty) {
      return PullToRefreshStateBox(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.alertCircle,
                  size: 44,
                  color: AppColors.error,
                ),
                const SizedBox(height: 12),
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => _fetchPage(reset: true),
                  child: Text(isAr ? 'إعادة المحاولة' : 'Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (_items.isEmpty) {
      return PullToRefreshStateBox(
        child: Center(
          child: EmptyStateWidget(
            icon: LucideIcons.store,
            title: isAr ? 'لا توجد طلبات شراكة' : 'No Partner Requests',
            subtitle: isAr
                ? 'عندما يقدم أي عميل طلب انضمام كشريك سيظهر هنا فوراً مع إشعار فوري.'
                : 'When a customer submits a partner application, it will appear here immediately.',
          ),
        ),
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(
        top: 4,
        bottom: 24 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: _items.length + (_page < _totalPages ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Center(
            child: TextButton.icon(
              onPressed: _isLoadingMore ? null : () => _fetchPage(reset: false),
              icon: _isLoadingMore
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.chevronsDown, size: 16),
              label: Text(isAr ? 'تحميل المزيد' : 'Load More'),
            ),
          );
        }

        final item = _items[index];
        return _PartnerRequestCard(
          item: item,
          isAr: isAr,
          isDark: isDark,
          isOpeningChat: _chatOpeningId == item.id,
          onTap: () => showPartnerRequestDetailsSheet(
            context,
            ref,
            request: item,
            onUpdated: (updated) {
              _replaceItem(updated);
              ref.invalidate(pendingPartnerRequestsCountProvider);
            },
          ),
          onStartChat: () => _startChatWithApplicant(item),
          onCopyPhone: () => _copyValue(
            context,
            item.mobileNumber,
            isAr ? 'تم نسخ رقم الهاتف' : 'Phone number copied',
          ),
          onCall: () =>
              ExternalActionLauncher.callPhone(item.mobileNumber, context: context),
          onWhatsApp: () => _openWhatsApp(context, item.mobileNumber),
        );
      },
    );
  }
}

class _PartnerRequestCard extends StatelessWidget {
  final PartnerRequestItemDto item;
  final bool isAr;
  final bool isDark;
  final bool isOpeningChat;
  final VoidCallback onTap;
  final VoidCallback onStartChat;
  final VoidCallback onCopyPhone;
  final VoidCallback onCall;
  final VoidCallback onWhatsApp;

  const _PartnerRequestCard({
    required this.item,
    required this.isAr,
    required this.isDark,
    required this.isOpeningChat,
    required this.onTap,
    required this.onStartChat,
    required this.onCopyPhone,
    required this.onCall,
    required this.onWhatsApp,
  });

  @override
  Widget build(BuildContext context) {
    final (statusLabel, statusColor, _) = _partnerStatusMeta(item.status, isAr);
    final fullName = '${item.firstName} ${item.lastName}'.trim();
    final dateStr =
        DateFormat('yyyy/MM/dd • hh:mm a').format(item.createdAt.toLocal());
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);

    return Material(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: item.status == PartnerRequestStatus.PENDING
                  ? AppColors.primary.withValues(alpha: 0.4)
                  : borderColor,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Store Name + Status Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      LucideIcons.store,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.businessName,
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$fullName • ${_partnerRoleLabel(item.roleInBusiness, isAr)}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? Colors.white70 : Colors.black54,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        color: statusColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Row 2: Business & Contact Meta Chips
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _metaPill(LucideIcons.tag, item.businessType, isDark),
                  _metaPill(
                    LucideIcons.building2,
                    isAr
                        ? '${item.branchesCount} فرع'
                        : '${item.branchesCount} branch(es)',
                    isDark,
                  ),
                  _metaPill(
                    item.hasTradeLicense
                        ? LucideIcons.badgeCheck
                        : LucideIcons.fileWarning,
                    item.hasTradeLicense
                        ? (isAr ? 'سجل تجاري' : 'Licensed')
                        : (isAr ? 'بدون سجل' : 'No License'),
                    isDark,
                    accent: item.hasTradeLicense
                        ? AppColors.success
                        : Colors.orange,
                  ),
                  _metaPill(
                    LucideIcons.phone,
                    item.mobileNumber,
                    isDark,
                    forceLtr: true,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                dateStr,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white54 : Colors.black45,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 10),

              // Row 3: Direct Action Bar (Start Chat, Copy Number, Call, WhatsApp)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: ValueKey('partner_chat_btn_${item.id}'),
                    onPressed: isOpeningChat ? null : onStartChat,
                    icon: isOpeningChat
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.black,
                            ),
                          )
                        : const Icon(LucideIcons.messageSquare, size: 15),
                    label: Text(
                      isAr ? 'بدء محادثة' : 'Start Chat',
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.black,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    key: ValueKey('partner_copy_btn_${item.id}'),
                    onPressed: onCopyPhone,
                    icon: const Icon(LucideIcons.copy, size: 14),
                    label: Text(
                      isAr ? 'نسخ الرقم' : 'Copy Number',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: onCall,
                    icon: const Icon(LucideIcons.phoneCall, size: 14),
                    label: Text(
                      isAr ? 'اتصال' : 'Call',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                    ),
                  ),
                  if (item.whatsappUpdates)
                    OutlinedButton.icon(
                      onPressed: onWhatsApp,
                      icon: const Icon(
                        LucideIcons.messageCircle,
                        size: 14,
                        color: Color(0xFF16A34A),
                      ),
                      label: Text(
                        isAr ? 'واتساب' : 'WhatsApp',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF16A34A),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(
                          color:
                              const Color(0xFF16A34A).withValues(alpha: 0.45),
                        ),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 8,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _metaPill(
    IconData icon,
    String text,
    bool isDark, {
    Color? accent,
    bool forceLtr = false,
  }) {
    final color = accent ?? (isDark ? Colors.white70 : Colors.black87);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent != null
            ? accent.withValues(alpha: 0.12)
            : (isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.05)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accent ?? AppColors.primary),
          const SizedBox(width: 5),
          Text(
            text,
            textDirection: forceLtr ? TextDirection.ltr : null,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a direct chat conversation with the partner request applicant.
Future<void> openDirectChatForPartnerRequest(
  BuildContext context,
  WidgetRef ref,
  PartnerRequestItemDto request,
) async {
  try {
    final res = await ref
        .read(sharedChatRepositoryProvider)
        .createDirectConversation(request.userId);
    final convoId = (res is Map ? res['id'] : null)?.toString() ?? '';
    final convoType =
        (res is Map ? res['type'] : null)?.toString().toUpperCase() ??
            'SUPPORT';
    if (convoId.isEmpty) {
      throw Exception('Failed to open direct conversation');
    }
    ref.read(sharedInboxProvider.notifier).refresh();
    if (!context.mounted) return;
    final applicantName = '${request.firstName} ${request.lastName}'.trim();
    final title = applicantName.isNotEmpty
        ? '$applicantName (${request.businessName})'
        : request.businessName;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminChatScreen(
          conversationId: convoId,
          title: title,
          avatar: request.applicant?.avatar,
          phoneNumber: request.mobileNumber,
          type: convoType,
        ),
      ),
    );
    if (context.mounted) {
      ref.read(sharedInboxProvider.notifier).refresh();
      ref.read(inboxCountsProvider.notifier).refresh();
    }
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ErrorUtils.translate(context, e)),
        backgroundColor: AppColors.error,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }
}

Future<void> showPartnerRequestDetailsSheet(
  BuildContext context,
  WidgetRef ref, {
  required PartnerRequestItemDto request,
  ValueChanged<PartnerRequestItemDto>? onUpdated,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) => _PartnerRequestDetailsSheet(
      request: request,
      onUpdated: onUpdated,
    ),
  );
}

class _PartnerRequestDetailsSheet extends ConsumerStatefulWidget {
  final PartnerRequestItemDto request;
  final ValueChanged<PartnerRequestItemDto>? onUpdated;

  const _PartnerRequestDetailsSheet({
    required this.request,
    this.onUpdated,
  });

  @override
  ConsumerState<_PartnerRequestDetailsSheet> createState() =>
      _PartnerRequestDetailsSheetState();
}

class _PartnerRequestDetailsSheetState
    extends ConsumerState<_PartnerRequestDetailsSheet> {
  late PartnerRequestItemDto _request;
  late final TextEditingController _adminNotesCtrl;
  bool _updating = false;
  bool _openingChat = false;

  @override
  void initState() {
    super.initState();
    _request = widget.request;
    _adminNotesCtrl = TextEditingController(text: _request.adminNotes ?? '');
  }

  @override
  void dispose() {
    _adminNotesCtrl.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(PartnerRequestStatus newStatus) async {
    if (_updating) return;
    setState(() => _updating = true);
    try {
      final updated = await ref
          .read(sharedPartnerRequestsRepositoryProvider)
          .updateStatus(
            _request.id,
            status: newStatus,
            adminNotes: _adminNotesCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _request = updated;
        _updating = false;
      });
      widget.onUpdated?.call(updated);
      final isAr = Localizations.localeOf(context).languageCode == 'ar';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr ? 'تم تحديث حالة الطلب بنجاح' : 'Partner request status updated',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _updating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(ErrorUtils.translate(context, e)),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (statusLabel, statusColor, _) =
        _partnerStatusMeta(_request.status, isAr);
    final fullName = '${_request.firstName} ${_request.lastName}'.trim();
    final createdStr = DateFormat('yyyy/MM/dd • hh:mm a')
        .format(_request.createdAt.toLocal());

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.84,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (context, scrollController) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  // Header
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _request.businessName,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${_request.businessType} • $createdStr',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark ? Colors.white60 : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            color: statusColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Primary Contact Actions
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('sheet_start_chat_btn'),
                        onPressed: _openingChat
                            ? null
                            : () async {
                                setState(() => _openingChat = true);
                                try {
                                  await openDirectChatForPartnerRequest(
                                    context,
                                    ref,
                                    _request,
                                  );
                                } finally {
                                  if (mounted) {
                                    setState(() => _openingChat = false);
                                  }
                                }
                              },
                        icon: _openingChat
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.black,
                                ),
                              )
                            : const Icon(LucideIcons.messageSquare, size: 16),
                        label: Text(
                          isAr ? 'بدء محادثة' : 'Start Chat',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.black,
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sheet_copy_phone_btn'),
                        onPressed: () => _copyValue(
                          context,
                          _request.mobileNumber,
                          isAr ? 'تم نسخ رقم الموبايل' : 'Mobile number copied',
                        ),
                        icon: const Icon(LucideIcons.copy, size: 15),
                        label: Text(isAr ? 'نسخ الرقم' : 'Copy Number'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => ExternalActionLauncher.callPhone(
                          _request.mobileNumber,
                          context: context,
                        ),
                        icon: const Icon(LucideIcons.phoneCall, size: 15),
                        label: Text(isAr ? 'اتصال' : 'Call'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _openWhatsApp(context, _request.mobileNumber),
                        icon: const Icon(
                          LucideIcons.messageCircle,
                          size: 15,
                          color: Color(0xFF16A34A),
                        ),
                        label: Text(
                          isAr ? 'واتساب' : 'WhatsApp',
                          style: const TextStyle(color: Color(0xFF16A34A)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Details Table
                  _infoTile(
                    icon: LucideIcons.user,
                    label: isAr ? 'مقدم الطلب' : 'Applicant',
                    value:
                        '$fullName (${_partnerRoleLabel(_request.roleInBusiness, isAr)})',
                  ),
                  _infoTile(
                    icon: LucideIcons.phone,
                    label: isAr ? 'رقم الموبايل' : 'Mobile Number',
                    value: _request.mobileNumber,
                    forceLtr: true,
                    onCopy: () => _copyValue(
                      context,
                      _request.mobileNumber,
                      isAr ? 'تم نسخ الرقم' : 'Number copied',
                    ),
                  ),
                  if (_request.storeLandline != null &&
                      _request.storeLandline!.trim().isNotEmpty)
                    _infoTile(
                      icon: LucideIcons.phoneForwarded,
                      label: isAr ? 'تليفون المتجر الأرضي' : 'Store Landline',
                      value: _request.storeLandline!,
                      forceLtr: true,
                      onCopy: () => _copyValue(
                        context,
                        _request.storeLandline!,
                        isAr ? 'تم نسخ الرقم الأرضي' : 'Landline copied',
                      ),
                    ),
                  _infoTile(
                    icon: LucideIcons.mail,
                    label: isAr ? 'البريد الإلكتروني' : 'Email',
                    value: _request.email,
                    forceLtr: true,
                    onCopy: () => _copyValue(
                      context,
                      _request.email,
                      isAr ? 'تم نسخ البريد الإلكتروني' : 'Email copied',
                    ),
                  ),
                  _infoTile(
                    icon: LucideIcons.building2,
                    label: isAr ? 'عدد الفروع' : 'Branches Count',
                    value: '${_request.branchesCount}',
                  ),
                  _infoTile(
                    icon: LucideIcons.badgeCheck,
                    label: isAr ? 'سجل تجاري / رخصة' : 'Trade License',
                    value: _request.hasTradeLicense
                        ? (isAr ? 'نعم' : 'Yes')
                        : (isAr ? 'لا' : 'No'),
                  ),
                  _infoTile(
                    icon: LucideIcons.messageCircle,
                    label: isAr ? 'التواصل عبر واتساب' : 'WhatsApp Updates',
                    value: _request.whatsappUpdates
                        ? (isAr ? 'موافق' : 'Opted in')
                        : (isAr ? 'غير مفعل' : 'No'),
                  ),
                  if (_request.notes != null &&
                      _request.notes!.trim().isNotEmpty)
                    _infoTile(
                      icon: LucideIcons.stickyNote,
                      label: isAr ? 'ملاحظات مقدم الطلب' : 'Applicant Notes',
                      value: _request.notes!,
                    ),

                  const SizedBox(height: 18),
                  const Divider(),
                  const SizedBox(height: 14),

                  Text(
                    isAr ? 'تحديث حالة الطلب' : 'Update Request Status',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _adminNotesCtrl,
                    maxLines: 2,
                    decoration: InputDecoration(
                      labelText: isAr
                          ? 'ملاحظات الإدارة (اختياري)'
                          : 'Admin Notes (Optional)',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('sheet_mark_contacted_btn'),
                        onPressed: _updating
                            ? null
                            : () =>
                                _updateStatus(PartnerRequestStatus.CONTACTED),
                        icon: const Icon(
                          LucideIcons.phoneOutgoing,
                          size: 15,
                          color: Color(0xFF2563EB),
                        ),
                        label: Text(
                          isAr ? 'تم التواصل' : 'Mark Contacted',
                          style: const TextStyle(color: Color(0xFF2563EB)),
                        ),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('sheet_approve_btn'),
                        onPressed: _updating
                            ? null
                            : () =>
                                _updateStatus(PartnerRequestStatus.APPROVED),
                        icon: const Icon(LucideIcons.checkCircle2, size: 15),
                        label: Text(isAr ? 'موافقة' : 'Approve'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sheet_reject_btn'),
                        onPressed: _updating
                            ? null
                            : () =>
                                _updateStatus(PartnerRequestStatus.REJECTED),
                        icon: const Icon(
                          LucideIcons.xCircle,
                          size: 15,
                          color: AppColors.error,
                        ),
                        label: Text(
                          isAr ? 'رفض' : 'Reject',
                          style: const TextStyle(color: AppColors.error),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: AppColors.error.withValues(alpha: 0.45),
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
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String label,
    required String value,
    bool forceLtr = false,
    VoidCallback? onCopy,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: isDark ? Colors.white54 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  textDirection: forceLtr ? TextDirection.ltr : null,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (onCopy != null)
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onCopy,
              icon: const Icon(LucideIcons.copy, size: 16),
            ),
        ],
      ),
    );
  }
}

void _copyValue(BuildContext context, String value, String message) {
  Clipboard.setData(ClipboardData(text: value));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('$message: $value'),
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 2),
    ),
  );
}

Future<void> _openWhatsApp(BuildContext context, String rawPhone) async {
  final sanitized = ExternalActionLauncher.sanitizePhone(rawPhone);
  final digits = sanitized.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return;
  await ExternalActionLauncher.openWebUrl(
    'https://wa.me/$digits',
    context: context,
  );
}

String _partnerRoleLabel(PartnerBusinessRole role, bool isAr) {
  if (role == PartnerBusinessRole.OWNER) {
    return isAr ? 'مالك النشاط' : 'Owner';
  }
  if (role == PartnerBusinessRole.MANAGER) {
    return isAr ? 'مدير' : 'Manager';
  }
  if (role == PartnerBusinessRole.OPERATIONS) {
    return isAr ? 'التشغيل' : 'Operations';
  }
  if (role == PartnerBusinessRole.MARKETING) {
    return isAr ? 'تسويق ومبيعات' : 'Marketing';
  }
  return isAr ? 'أخرى' : 'Other';
}

(String, Color, IconData) _partnerStatusMeta(
  PartnerRequestStatus status,
  bool isAr,
) {
  if (status == PartnerRequestStatus.APPROVED) {
    return (
      isAr ? 'مقبول' : 'Approved',
      AppColors.success,
      Icons.verified_rounded,
    );
  }
  if (status == PartnerRequestStatus.CONTACTED) {
    return (
      isAr ? 'تم التواصل' : 'Contacted',
      const Color(0xFF2563EB),
      Icons.phone_in_talk_rounded,
    );
  }
  if (status == PartnerRequestStatus.REJECTED) {
    return (
      isAr ? 'مرفوض' : 'Rejected',
      AppColors.error,
      Icons.cancel_rounded,
    );
  }
  return (
    isAr ? 'قيد المراجعة' : 'Pending',
    AppColors.primary,
    Icons.hourglass_top_rounded,
  );
}

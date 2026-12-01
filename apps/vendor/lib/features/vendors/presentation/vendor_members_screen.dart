import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/core/providers.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:vendor/features/vendors/presentation/vendor_members_provider.dart';
import 'package:vendor/core/utils/error_utils.dart';

class VendorMembersScreen extends ConsumerStatefulWidget {
  final String vendorId;
  final String vendorName;
  final String? userRole;
  final String? vendorRole;

  const VendorMembersScreen({
    super.key,
    required this.vendorId,
    required this.vendorName,
    this.userRole,
    this.vendorRole,
  });

  @override
  ConsumerState<VendorMembersScreen> createState() =>
      _VendorMembersScreenState();
}

class _VendorMembersScreenState extends ConsumerState<VendorMembersScreen> {
  List<dynamic> _branches = [];
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final String _selectedRoleFilter = 'ALL';
  String? _resolvedUserRole;
  String? _resolvedVendorRole;

  String? get _effectiveUserRole => widget.userRole ?? _resolvedUserRole;
  String? get _effectiveVendorRole => widget.vendorRole ?? _resolvedVendorRole;

  bool get _canManageMembers {
    final userRole = _effectiveUserRole?.toUpperCase();
    if (userRole != 'VENDOR_MEMBER') return true;
    final vendorRole = _effectiveVendorRole?.toUpperCase();
    return vendorRole == 'OWNER' || vendorRole == 'MANAGER';
  }

  bool get _canManageOwners {
    final userRole = _effectiveUserRole?.toUpperCase();
    if (userRole != 'VENDOR_MEMBER') return true;
    return _effectiveVendorRole?.toUpperCase() == 'OWNER';
  }

  bool _canEditOrRemoveMember(String memberRole) {
    if (!_canManageMembers) return false;
    if (memberRole.toUpperCase() == 'OWNER' && !_canManageOwners) {
      return false;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    _loadBranches();
    if (widget.userRole == null || widget.vendorRole == null) {
      _loadActorRoles();
    }
  }

  Future<void> _loadActorRoles() async {
    try {
      final authRepo = ref.read(sharedAuthRepositoryProvider);
      final role = await authRepo.getUserRole();
      String? vendorRole;
      if (role == 'VENDOR_MEMBER') {
        final memberships = await authRepo.getVendorMemberships();
        for (final m in memberships) {
          if (m is Map && m['vendorId']?.toString() == widget.vendorId) {
            vendorRole = m['role']?.toString();
            break;
          }
        }
      }
      if (mounted) {
        setState(() {
          _resolvedUserRole = role;
          _resolvedVendorRole = vendorRole;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBranches() async {
    try {
      final branches = await ref
          .read(adminVendorsRepositoryProvider)
          .getBranches(widget.vendorId);
      if (mounted && branches is List) {
        setState(() {
          _branches = branches;
        });
      }
    } catch (_) {}
  }

  String? _resolveBranchName(dynamic member, bool isAr) {
    final branchObj = member['branch'] ?? member['vendorBranch'];
    if (branchObj is Map) {
      final name = isAr
          ? (branchObj['nameAr'] ?? branchObj['name'])
          : (branchObj['name'] ?? branchObj['nameAr']);
      if (name != null && name.toString().trim().isNotEmpty) {
        return name.toString().trim();
      }
    }
    final branchId = member['branchId']?.toString();
    if (branchId != null && branchId.isNotEmpty) {
      for (final b in _branches) {
        if (b is Map && b['id']?.toString() == branchId) {
          final name = isAr
              ? (b['nameAr'] ?? b['name'])
              : (b['name'] ?? b['nameAr']);
          if (name != null && name.toString().trim().isNotEmpty) {
            return name.toString().trim();
          }
        }
      }
      return branchId;
    }
    return null;
  }

  Color _getRoleColor(String role) {
    switch (role.toUpperCase()) {
      case 'OWNER':
        return const Color(0xFFD97706); // Amber
      case 'MANAGER':
        return const Color(0xFF8B5CF6); // Purple
      case 'STAFF':
      default:
        return AppColors.info; // Blue
    }
  }

  IconData _getRoleIcon(String role) {
    switch (role.toUpperCase()) {
      case 'OWNER':
        return LucideIcons.crown;
      case 'MANAGER':
        return LucideIcons.shieldCheck;
      case 'STAFF':
      default:
        return LucideIcons.userCheck;
    }
  }

  String _getRoleLabel(String role, AppLocalizations l10n, bool isAr) {
    switch (role.toUpperCase()) {
      case 'OWNER':
        return isAr ? 'مالك المتجر' : l10n.owner;
      case 'MANAGER':
        return isAr ? 'مدير' : l10n.manager;
      case 'STAFF':
      default:
        return isAr ? 'عضو طاقم' : l10n.staff;
    }
  }

  Future<void> _showAddMemberDialog() async {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final emailController = TextEditingController();
    final phoneController = TextEditingController();
    final titleController = TextEditingController();
    final titleArController = TextEditingController();
    String selectedRole = 'STAFF';
    String? selectedBranchId;
    String? errorMessage;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AppDialog(
          maxWidth: 480,
          canPop: !isSubmitting,
          header: AppDialogHeader(
            icon: LucideIcons.userPlus,
            title: isAr ? 'إضافة عضو جديد' : 'Add Team Member',
            subtitle: widget.vendorName,
            isCloseDisabled: isSubmitting,
            onClose: () => Navigator.pop(dialogCtx),
          ),
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFieldLabel(
                label: l10n.emailAddress,
                isRequired: true,
              ),
              TextField(
                key: const ValueKey('add_member_email'),
                controller: emailController,
                enabled: !isSubmitting,
                autofocus: true,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.emailAddress,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  hintText: 'user@example.com',
                  icon: LucideIcons.mail,
                ),
              ),
              const SizedBox(height: 16),
              AppFieldLabel(
                label: l10n.phone,
                isRequired: true,
              ),
              TextField(
                key: const ValueKey('add_member_phone'),
                controller: phoneController,
                enabled: !isSubmitting,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.phone,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  hintText: '+201012345678',
                  icon: LucideIcons.phone,
                ),
              ),
              const SizedBox(height: 16),
              AppFieldLabel(
                label: isAr ? 'المسمى الوظيفي' : 'Job Title',
                languageTag: 'EN',
              ),
              TextField(
                key: const ValueKey('add_member_title_en'),
                controller: titleController,
                enabled: !isSubmitting,
                textDirection: TextDirection.ltr,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  hintText: 'e.g. Branch Supervisor',
                  icon: LucideIcons.briefcase,
                ),
              ),
              const SizedBox(height: 16),
              AppFieldLabel(
                label: isAr ? 'المسمى الوظيفي' : 'Job Title',
                languageTag: 'عربي',
                languageTagColor: AppColors.info,
              ),
              TextField(
                key: const ValueKey('add_member_title_ar'),
                controller: titleArController,
                enabled: !isSubmitting,
                textDirection: TextDirection.rtl,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  hintText: 'مثال: مشرف فرع',
                  icon: LucideIcons.briefcase,
                ),
              ),
              const SizedBox(height: 16),
              AppFieldLabel(
                label: isAr ? 'الدور الوظيفي' : 'Role',
                isRequired: true,
              ),
              DropdownButtonFormField<String>(
                initialValue: selectedRole,
                dropdownColor: AppDialogStyles.dropdownColor(ctx),
                isExpanded: true,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  icon: LucideIcons.shield,
                ),
                items: [
                  if (_canManageOwners)
                    DropdownMenuItem(
                      value: 'OWNER',
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.crown,
                            size: 16,
                            color: Color(0xFFD97706),
                          ),
                          const SizedBox(width: 8),
                          Text(isAr ? 'مالك المتجر' : l10n.owner),
                        ],
                      ),
                    ),
                  DropdownMenuItem(
                    value: 'MANAGER',
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.shieldCheck,
                          size: 16,
                          color: Color(0xFF8B5CF6),
                        ),
                        const SizedBox(width: 8),
                        Text(isAr ? 'مدير' : l10n.manager),
                      ],
                    ),
                  ),
                  DropdownMenuItem(
                    value: 'STAFF',
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.userCheck,
                          size: 16,
                          color: AppColors.info,
                        ),
                        const SizedBox(width: 8),
                        Text(isAr ? 'عضو طاقم' : l10n.staff),
                      ],
                    ),
                  ),
                ],
                onChanged: isSubmitting
                    ? null
                    : (val) {
                        if (val != null) {
                          setDialogState(() => selectedRole = val);
                        }
                      },
              ),
              const SizedBox(height: 16),
              AppFieldLabel(
                label: isAr
                    ? 'الفرع المخصص (اختياري)'
                    : 'Assigned Branch (Optional)',
              ),
              DropdownButtonFormField<String?>(
                initialValue: selectedBranchId,
                dropdownColor: AppDialogStyles.dropdownColor(ctx),
                isExpanded: true,
                decoration: AppDialogStyles.inputDecoration(
                  ctx,
                  icon: LucideIcons.mapPin,
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(isAr ? 'جميع الفروع' : 'All Branches'),
                  ),
                  ..._branches.whereType<Map>().map((b) {
                    final id = b['id']?.toString();
                    final name = (isAr
                                ? (b['nameAr'] ?? b['name'])
                                : (b['name'] ?? b['nameAr']))
                            ?.toString() ??
                        '';
                    return DropdownMenuItem<String?>(
                      value: id,
                      child: Text(name),
                    );
                  }),
                ],
                onChanged: isSubmitting
                    ? null
                    : (val) {
                        setDialogState(() => selectedBranchId = val);
                      },
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 16),
                AppDialogErrorBanner(message: errorMessage!),
              ],
            ],
          ),
          footer: AppDialogFooter(
            cancelLabel: l10n.cancel,
            onCancel: () => Navigator.pop(dialogCtx),
            confirmLabel: isAr ? 'إضافة' : l10n.create,
            confirmIcon: LucideIcons.userPlus,
            isLoading: isSubmitting,
            onConfirm: () async {
              final email = emailController.text.trim();
              final phone = phoneController.text.trim();
              if (email.isEmpty || phone.isEmpty) {
                setDialogState(() {
                  errorMessage = isAr
                      ? 'يرجى إدخال البريد الإلكتروني ورقم الهاتف'
                      : 'Please enter both email address and phone number';
                });
                return;
              }
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
                setDialogState(() {
                  errorMessage = isAr
                      ? 'يرجى إدخال بريد إلكتروني صحيح'
                      : 'Please enter a valid email address';
                });
                return;
              }
              setDialogState(() {
                isSubmitting = true;
                errorMessage = null;
              });
              try {
                await ref
                    .read(vendorMembersProvider(widget.vendorId).notifier)
                    .addMember(
                      email: email,
                      phone: phone,
                      role: selectedRole,
                      branchId: selectedBranchId,
                      title: titleController.text.trim(),
                      titleAr: titleArController.text.trim(),
                    );
                if (dialogCtx.mounted) {
                  Navigator.pop(dialogCtx);
                }
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.common_success_resource_created),
                      backgroundColor: AppColors.success,
                    ),
                  );
                }
              } catch (e) {
                if (dialogCtx.mounted) {
                  setDialogState(() {
                    isSubmitting = false;
                    errorMessage = ErrorUtils.translate(context, e);
                  });
                }
              }
            },
          ),
        ),
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        emailController.dispose();
        phoneController.dispose();
        titleController.dispose();
        titleArController.dispose();
      });
    });
  }

  Future<void> _showEditMemberDialog(dynamic member) async {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final memberId = member['id']?.toString() ?? '';
    final user = member['user'] ?? {};
    final userName = (user['name'] ?? l10n.unknown).toString();
    final userEmail = (user['email'] ?? '').toString();
    final titleController = TextEditingController(
      text: (user['title'] ?? '').toString(),
    );
    final titleArController = TextEditingController(
      text: (user['titleAr'] ?? '').toString(),
    );
    String selectedRole = (member['role'] ?? 'STAFF').toString();
    final initialBranchId =
        (member['branchId'] ??
                (member['branch'] is Map ? member['branch']['id'] : null))
            ?.toString();
    final hasMatchingBranch = initialBranchId != null &&
        _branches.any(
          (b) => b is Map && b['id']?.toString() == initialBranchId,
        );
    String? selectedBranchId = hasMatchingBranch ? initialBranchId : null;
    String? errorMessage;
    bool isSubmitting = false;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          return AppDialog(
            maxWidth: 480,
            canPop: !isSubmitting,
            header: AppDialogHeader(
              icon: LucideIcons.pencil,
              accentColor: AppColors.info,
              title: isAr ? 'تعديل عضو الفريق' : 'Edit Team Member',
              subtitle: userName,
              isCloseDisabled: isSubmitting,
              onClose: () => Navigator.pop(dialogCtx),
            ),
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (userEmail.isNotEmpty) ...[
                  AppDialogSectionCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.mail,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            userEmail,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                AppFieldLabel(
                  label: isAr ? 'المسمى الوظيفي' : 'Job Title',
                  languageTag: 'EN',
                ),
                TextField(
                  key: const ValueKey('edit_member_title_en'),
                  controller: titleController,
                  enabled: !isSubmitting,
                  textDirection: TextDirection.ltr,
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    hintText: 'e.g. Branch Supervisor',
                    icon: LucideIcons.briefcase,
                  ),
                ),
                const SizedBox(height: 16),
                AppFieldLabel(
                  label: isAr ? 'المسمى الوظيفي' : 'Job Title',
                  languageTag: 'عربي',
                  languageTagColor: AppColors.info,
                ),
                TextField(
                  key: const ValueKey('edit_member_title_ar'),
                  controller: titleArController,
                  enabled: !isSubmitting,
                  textDirection: TextDirection.rtl,
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    hintText: 'مثال: مشرف فرع',
                    icon: LucideIcons.briefcase,
                  ),
                ),
                const SizedBox(height: 16),
                AppFieldLabel(
                  label: isAr ? 'الدور الوظيفي' : 'Role',
                  isRequired: true,
                ),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  dropdownColor: AppDialogStyles.dropdownColor(ctx),
                  isExpanded: true,
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    icon: LucideIcons.shield,
                  ),
                  items: [
                    if (_canManageOwners || selectedRole == 'OWNER')
                      DropdownMenuItem(
                        value: 'OWNER',
                        child: Row(
                          children: [
                            const Icon(
                              LucideIcons.crown,
                              size: 16,
                              color: Color(0xFFD97706),
                            ),
                            const SizedBox(width: 8),
                            Text(isAr ? 'مالك المتجر' : l10n.owner),
                          ],
                        ),
                      ),
                    DropdownMenuItem(
                      value: 'MANAGER',
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.shieldCheck,
                            size: 16,
                            color: Color(0xFF8B5CF6),
                          ),
                          const SizedBox(width: 8),
                          Text(isAr ? 'مدير' : l10n.manager),
                        ],
                      ),
                    ),
                    DropdownMenuItem(
                      value: 'STAFF',
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.userCheck,
                            size: 16,
                            color: AppColors.info,
                          ),
                          const SizedBox(width: 8),
                          Text(isAr ? 'عضو طاقم' : l10n.staff),
                        ],
                      ),
                    ),
                  ],
                  onChanged: isSubmitting
                      ? null
                      : (val) {
                          if (val != null) {
                            setDialogState(() => selectedRole = val);
                          }
                        },
                ),
                const SizedBox(height: 16),
                AppFieldLabel(
                  label: isAr ? 'الفرع المخصص' : 'Assigned Branch',
                ),
                DropdownButtonFormField<String?>(
                  initialValue: selectedBranchId,
                  dropdownColor: AppDialogStyles.dropdownColor(ctx),
                  isExpanded: true,
                  decoration: AppDialogStyles.inputDecoration(
                    ctx,
                    icon: LucideIcons.mapPin,
                  ),
                  items: [
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text(isAr ? 'جميع الفروع' : 'All Branches'),
                    ),
                    ..._branches.whereType<Map>().map((b) {
                      final id = b['id']?.toString();
                      final name = (isAr
                                  ? (b['nameAr'] ?? b['name'])
                                  : (b['name'] ?? b['nameAr']))
                              ?.toString() ??
                          '';
                      return DropdownMenuItem<String?>(
                        value: id,
                        child: Text(name),
                      );
                    }),
                  ],
                  onChanged: isSubmitting
                      ? null
                      : (val) {
                          setDialogState(() => selectedBranchId = val);
                        },
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 16),
                  AppDialogErrorBanner(message: errorMessage!),
                ],
              ],
            ),
            footer: AppDialogFooter(
              cancelLabel: l10n.cancel,
              onCancel: () => Navigator.pop(dialogCtx),
              confirmLabel: l10n.update,
              confirmIcon: LucideIcons.save,
              isLoading: isSubmitting,
              onConfirm: () async {
                setDialogState(() {
                  isSubmitting = true;
                  errorMessage = null;
                });
                try {
                  await ref
                      .read(vendorMembersProvider(widget.vendorId).notifier)
                      .updateRole(
                        memberId,
                        selectedRole,
                        branchId: selectedBranchId,
                        updateBranch: true,
                        title: titleController.text.trim(),
                        titleAr: titleArController.text.trim(),
                        updateTitle: true,
                      );
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
                  }
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.roleUpdatedSuccessfully),
                        backgroundColor: AppColors.success,
                      ),
                    );
                  }
                } catch (e) {
                  if (dialogCtx.mounted) {
                    setDialogState(() {
                      isSubmitting = false;
                      errorMessage = ErrorUtils.translate(context, e);
                    });
                  }
                }
              },
            ),
          );
        },
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 350), () {
        titleController.dispose();
        titleArController.dispose();
      });
    });
  }

  Future<void> _confirmRemoveMember(dynamic member) async {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final memberId = member['id']?.toString() ?? '';
    final userName = (member['user']?['name'] ?? l10n.unknown).toString();

    final confirmed = await AppConfirmDialog.show(
      context,
      title: isAr ? 'إزالة العضو' : 'Remove Member',
      subtitle: widget.vendorName,
      message: isAr
          ? 'هل أنت متأكد من إزالة "$userName" من طاقم عمل "${widget.vendorName}"؟'
          : 'Are you sure you want to remove "$userName" from the team of "${widget.vendorName}"?',
      confirmLabel: l10n.delete,
      cancelLabel: l10n.cancel,
      icon: LucideIcons.userMinus,
      confirmIcon: LucideIcons.userMinus,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;
    try {
      await ref
          .read(vendorMembersProvider(widget.vendorId).notifier)
          .removeMember(memberId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.common_success_resource_deleted),
            backgroundColor: AppColors.success,
          ),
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final isMobile = size.width < 600;
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final state = ref.watch(vendorMembersProvider(widget.vendorId));

    return Scaffold(
      backgroundColor: isDark
          ? theme.colorScheme.surface
          : theme.scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 1,
        backgroundColor: isDark ? theme.colorScheme.surface : Colors.white,
        leading: IconButton(
          icon: Icon(
            isAr ? LucideIcons.arrowRight : LucideIcons.arrowLeft,
          ),
          tooltip: isAr ? 'رجوع' : 'Back',
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              isAr ? 'فريق العمل' : 'Team Members',
              style: TextStyle(
                fontSize: isMobile ? 18 : 20,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  LucideIcons.store,
                  size: 13,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    widget.vendorName,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: l10n.refresh,
            onPressed: () {
              _loadBranches();
              ref
                  .read(vendorMembersProvider(widget.vendorId).notifier)
                  .fetchMembers();
            },
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
          if (!isMobile && _canManageMembers) ...[
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: ElevatedButton.icon(
                onPressed: _showAddMemberDialog,
                icon: const Icon(LucideIcons.userPlus, size: 16),
                label: Text(isAr ? 'إضافة عضو جديد' : 'Add Team Member'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
          ],
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Top action & stats bar
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: isMobile ? 16 : 24,
                vertical: 12,
              ),
              decoration: BoxDecoration(
                color: isDark ? theme.colorScheme.surface : Colors.white,
                border: Border(
                  bottom: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.1),
                  ),
                ),
              ),
              child: Row(
                children: [
                  // Team members badge count
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: state.maybeWhen(
                        data: (members) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: theme.colorScheme.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.users,
                                size: 14,
                                color: theme.colorScheme.primary,
                              ),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  isAr
                                      ? (members.length == 1
                                          ? 'عضو واحد في الفريق'
                                          : (members.length == 2
                                              ? 'عضوان في الفريق'
                                              : '${members.length} ${members.length <= 10 ? "أعضاء في الفريق" : "عضو في الفريق"}'))
                                      : (members.length == 1
                                          ? '1 member'
                                          : '${members.length} members'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        orElse: () => const SizedBox.shrink(),
                      ),
                    ),
                  ),
                  if (isMobile && _canManageMembers) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _showAddMemberDialog,
                      icon: const Icon(LucideIcons.userPlus, size: 16),
                      label: Text(isAr ? 'إضافة عضو' : 'Add Member'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Members Content
            Expanded(
              child: AppRefreshIndicator(
                onRefresh: () => Future.wait([
                  _loadBranches(),
                  ref
                      .read(vendorMembersProvider(widget.vendorId).notifier)
                      .fetchMembers(),
                ]),
                child: state.when(
                  data: (members) {
                    if (members.isEmpty) {
                      return PullToRefreshStateBox(
                        child: EmptyStateWidget(
                          icon: LucideIcons.users,
                          title: isAr
                              ? 'لا يوجد أعضاء في الفريق حالياً'
                              : 'No Team Members Yet',
                          subtitle: isAr
                              ? 'قم بإضافة مدراء وموظفين للمساعدة في استلام وإدارة طلبات "${widget.vendorName}"'
                              : 'Add managers and staff to help operate and manage orders for "${widget.vendorName}"',
                          actionLabel: _canManageMembers
                              ? (isAr ? 'إضافة عضو جديد' : 'Add First Member')
                              : null,
                          onActionPressed:
                              _canManageMembers ? _showAddMemberDialog : null,
                        ),
                      );
                    }

                  // Filter members if search query exists
                  final filteredMembers = members.where((m) {
                    final role = (m['role'] ?? '').toString();
                    if (_selectedRoleFilter != 'ALL' &&
                        role.toUpperCase() != _selectedRoleFilter) {
                      return false;
                    }
                    if (_searchQuery.trim().isEmpty) return true;
                    final q = _searchQuery.trim().toLowerCase();
                    final user = m['user'];
                    final name = (user?['name'] ?? '').toString().toLowerCase();
                    final email = (user?['email'] ?? '').toString().toLowerCase();
                    final phone = (user?['phone'] ?? '').toString().toLowerCase();
                    final title = (user?['title'] ?? '').toString().toLowerCase();
                    final titleAr = (user?['titleAr'] ?? '').toString().toLowerCase();
                    final branchName = (_resolveBranchName(m, isAr) ?? '').toLowerCase();
                    return name.contains(q) ||
                        email.contains(q) ||
                        phone.contains(q) ||
                        title.contains(q) ||
                        titleAr.contains(q) ||
                        branchName.contains(q);
                  }).toList();

                  return Column(
                    children: [
                      // Search field & Role filter bar
                      if (members.length > 2) ...[
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            isMobile ? 16 : 24,
                            12,
                            isMobile ? 16 : 24,
                            8,
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (val) {
                              setState(() => _searchQuery = val);
                            },
                            decoration: InputDecoration(
                              hintText: isAr
                                  ? 'البحث بالاسم أو البريد أو الهاتف...'
                                  : 'Search by name, email, or phone...',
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
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              filled: true,
                              fillColor: isDark
                                  ? theme.colorScheme.surface
                                  : Colors.white,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: theme.dividerColor.withValues(alpha: 0.12),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                  color: theme.dividerColor.withValues(alpha: 0.12),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],

                      // Filter results
                      Expanded(
                        child: filteredMembers.isEmpty
                            ? PullToRefreshStateBox(
                                padding: const EdgeInsets.all(AppSpacing.xl),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      LucideIcons.searchX,
                                      size: 48,
                                      color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.4),
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      isAr ? 'لم نجد أي عضو يطابق البحث' : 'No matching members found',
                                      style: theme.textTheme.titleMedium?.copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      isAr
                                          ? 'جرّب البحث بكلمات أخرى أو امسح البحث'
                                          : 'Try searching with different keywords',
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    OutlinedButton(
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                      child: Text(isAr ? 'مسح البحث' : 'Clear search'),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: EdgeInsets.all(isMobile ? 16 : 24),
                                itemCount: filteredMembers.length,
                                itemBuilder: (context, index) {
                                  final member = filteredMembers[index];
                                  final user = member['user'];
                                  if (user == null) return const SizedBox.shrink();

                                  final currentRole = (member['role'] ?? 'STAFF').toString();
                                  final branchName = _resolveBranchName(member, isAr);
                                  final userName = (user['name'] ?? l10n.unknown).toString();
                                  final userEmail = (user['email'] ?? '').toString();
                                  final userPhone = (user['phone'] ?? '').toString();
                                  final roleColor = _getRoleColor(currentRole);
                                  final roleIcon = _getRoleIcon(currentRole);
                                  final roleLabel = _getRoleLabel(currentRole, l10n, isAr);

                                  return Container(
                                    margin: const EdgeInsets.only(bottom: 12),
                                    decoration: BoxDecoration(
                                      color: isDark ? theme.colorScheme.surface : Colors.white,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: theme.dividerColor.withValues(alpha: 0.12),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withValues(alpha: 0.02),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              // Avatar with role accent border
                                              AppNetworkAvatar(
                                                imageUrl: ImageUtils.formatImageUrl(
                                                  user['avatar']?.toString(),
                                                ),
                                                size: 44,
                                                fallbackIcon: Icons.person,
                                                fallbackText: userName,
                                                preferInitialFallback: true,
                                                backgroundColor: roleColor.withValues(alpha: 0.12),
                                                foregroundColor: roleColor,
                                                border: Border.all(
                                                  color: roleColor.withValues(alpha: 0.3),
                                                  width: 1.5,
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      userName,
                                                      style: theme.textTheme.titleMedium?.copyWith(
                                                        fontWeight: FontWeight.bold,
                                                      ),
                                                      softWrap: true,
                                                    ),
                                                    if (userEmail.isNotEmpty) ...[
                                                      const SizedBox(height: 2),
                                                      Row(
                                                        children: [
                                                          Icon(
                                                            LucideIcons.mail,
                                                            size: 13,
                                                            color: theme.colorScheme.onSurfaceVariant,
                                                          ),
                                                          const SizedBox(width: 5),
                                                          Expanded(
                                                            child: Text(
                                                              userEmail,
                                                              style: theme.textTheme.bodySmall?.copyWith(
                                                                color: theme.colorScheme.onSurfaceVariant,
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                    if (userPhone.isNotEmpty) ...[
                                                      const SizedBox(height: 2),
                                                      InkWell(
                                                        onTap: () => ExternalActionLauncher.callPhone(
                                                          userPhone,
                                                          context: context,
                                                        ),
                                                        borderRadius: BorderRadius.circular(6),
                                                        child: Row(
                                                          mainAxisSize: MainAxisSize.min,
                                                          children: [
                                                            const Icon(
                                                              LucideIcons.phone,
                                                              size: 13,
                                                              color: AppColors.info,
                                                            ),
                                                            const SizedBox(width: 5),
                                                            Flexible(
                                                              child: Directionality(
                                                                textDirection: TextDirection.ltr,
                                                                child: Text(
                                                                  userPhone,
                                                                  style: theme.textTheme.bodySmall?.copyWith(
                                                                    color: AppColors.info,
                                                                    fontWeight: FontWeight.w600,
                                                                    fontFeatures: const [
                                                                      FontFeature.tabularFigures(),
                                                                    ],
                                                                  ),
                                                                  maxLines: 1,
                                                                  overflow: TextOverflow.ellipsis,
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                              ),
                                              // Edit & Delete actions
                                              if (_canEditOrRemoveMember(currentRole))
                                                Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    IconButton(
                                                      tooltip: l10n.edit,
                                                      icon: const Icon(LucideIcons.pencil, size: 17),
                                                      onPressed: () => _showEditMemberDialog(member),
                                                      visualDensity: VisualDensity.compact,
                                                    ),
                                                    IconButton(
                                                      tooltip: l10n.delete,
                                                      icon: const Icon(
                                                        LucideIcons.trash2,
                                                        size: 17,
                                                        color: AppColors.error,
                                                      ),
                                                      onPressed: () => _confirmRemoveMember(member),
                                                      visualDensity: VisualDensity.compact,
                                                    ),
                                                  ],
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Divider(
                                            height: 1,
                                            color: theme.dividerColor.withValues(alpha: 0.08),
                                          ),
                                          const SizedBox(height: 10),
                                          // Bottom chips: Role, Activation Status, Job Title & Branch
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 6,
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            children: [
                                              // Role Badge
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: roleColor.withValues(alpha: 0.1),
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: roleColor.withValues(alpha: 0.25),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(roleIcon, size: 13, color: roleColor),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      roleLabel,
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.bold,
                                                        color: roleColor,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (user['isEmailVerified'] == false)
                                                Container(
                                                  padding: const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 4,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: AppColors.warning.withValues(alpha: 0.12),
                                                    borderRadius: BorderRadius.circular(8),
                                                    border: Border.all(
                                                      color: AppColors.warning.withValues(alpha: 0.3),
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize: MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        LucideIcons.clock,
                                                        size: 13,
                                                        color: AppColors.warning,
                                                      ),
                                                      const SizedBox(width: 5),
                                                      Text(
                                                        isAr
                                                            ? 'بانتظار التفعيل'
                                                            : 'Pending Activation',
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          fontWeight: FontWeight.w600,
                                                          color: AppColors.warning,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              // Job Title Badge (when assigned)
                                              ...(() {
                                                final titleEn = (user['title'] ?? '').toString().trim();
                                                final titleAr = (user['titleAr'] ?? '').toString().trim();
                                                final jobTitle = isAr
                                                    ? (titleAr.isNotEmpty ? titleAr : titleEn)
                                                    : (titleEn.isNotEmpty ? titleEn : titleAr);
                                                if (jobTitle.isEmpty) return const <Widget>[];
                                                return <Widget>[
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(
                                                      horizontal: 10,
                                                      vertical: 4,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primary.withValues(alpha: 0.1),
                                                      borderRadius: BorderRadius.circular(8),
                                                      border: Border.all(
                                                        color: AppColors.primary.withValues(alpha: 0.25),
                                                      ),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Icon(
                                                          LucideIcons.briefcase,
                                                          size: 13,
                                                          color: AppColors.primary,
                                                        ),
                                                        const SizedBox(width: 5),
                                                        Flexible(
                                                          child: Text(
                                                            jobTitle,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: const TextStyle(
                                                              fontSize: 12,
                                                              fontWeight: FontWeight.w600,
                                                              color: AppColors.primary,
                                                            ),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ];
                                              })(),
                                              // Branch Badge
                                              Container(
                                                padding: const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isDark
                                                      ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.3)
                                                      : theme.scaffoldBackgroundColor,
                                                  borderRadius: BorderRadius.circular(8),
                                                  border: Border.all(
                                                    color: theme.dividerColor.withValues(alpha: 0.1),
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      branchName != null
                                                          ? LucideIcons.mapPin
                                                          : LucideIcons.store,
                                                      size: 13,
                                                      color: theme.colorScheme.onSurfaceVariant,
                                                    ),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      branchName ?? (isAr ? 'جميع الفروع' : 'All Branches'),
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w500,
                                                        color: theme.colorScheme.onSurfaceVariant,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  );
                },
                loading: () => const PullToRefreshStateBox(
                  child: CircularProgressIndicator(),
                ),
                error: (e, s) => PullToRefreshStateBox(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.alertTriangle, size: 48, color: AppColors.error),
                      const SizedBox(height: 12),
                      Text(
                        ErrorUtils.translate(context, e),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () {
                          ref
                              .read(vendorMembersProvider(widget.vendorId).notifier)
                              .fetchMembers();
                        },
                        icon: const Icon(LucideIcons.refreshCw, size: 16),
                        label: Text(l10n.retry),
                      ),
                    ],
                  ),
                ),
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:api/api.dart';
import 'package:data/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/error_utils.dart';
import '../providers/profile_controller.dart';

class _VerticalOption {
  final String? id;
  final String name;
  final String nameAr;

  const _VerticalOption({
    required this.id,
    required this.name,
    required this.nameAr,
  });

  String label(bool isArabic) =>
      isArabic ? (nameAr.isNotEmpty ? nameAr : name) : name;
}

class RegisterPartnerScreen extends ConsumerStatefulWidget {
  const RegisterPartnerScreen({super.key});

  @override
  ConsumerState<RegisterPartnerScreen> createState() =>
      _RegisterPartnerScreenState();
}

class _RegisterPartnerScreenState extends ConsumerState<RegisterPartnerScreen> {
  static const String _otherVerticalKey = '__other__';

  final _formKey = GlobalKey<FormState>();
  final _businessNameCtrl = TextEditingController();
  final _firstNameCtrl = TextEditingController();
  final _lastNameCtrl = TextEditingController();
  final _customBusinessTypeCtrl = TextEditingController();
  final _branchesCtrl = TextEditingController(text: '1');
  final _emailCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _landlineCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  List<_VerticalOption> _verticals = const [];
  List<PartnerRequestItemDto> _myRequests = const [];
  bool _loadingInitial = true;
  bool _isSubmitting = false;

  String? _selectedVerticalKey;
  PartnerBusinessRole? _selectedRole = PartnerBusinessRole.OWNER;
  bool? _hasTradeLicense;
  bool _tradeLicenseError = false;
  bool _whatsappUpdates = true;
  bool _didPrefillProfile = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadInitialData);
  }

  @override
  void dispose() {
    _businessNameCtrl.dispose();
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _customBusinessTypeCtrl.dispose();
    _branchesCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _landlineCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  void _prefillFromProfile(ProfileState profile) {
    if (_didPrefillProfile) return;
    _didPrefillProfile = true;

    final fullName = profile.name.trim();
    if (fullName.isNotEmpty) {
      final parts = fullName.split(RegExp(r'\s+'));
      if (_firstNameCtrl.text.isEmpty && parts.isNotEmpty) {
        _firstNameCtrl.text = parts.first;
      }
      if (_lastNameCtrl.text.isEmpty && parts.length > 1) {
        _lastNameCtrl.text = parts.sublist(1).join(' ');
      }
    }
    if (_emailCtrl.text.isEmpty && profile.email.trim().isNotEmpty) {
      _emailCtrl.text = profile.email.trim();
    }
    if (_mobileCtrl.text.isEmpty && profile.phone.trim().isNotEmpty) {
      _mobileCtrl.text = _stripEgyptPrefix(profile.phone.trim());
    }
  }

  String _stripEgyptPrefix(String raw) {
    var cleaned = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.startsWith('+20')) {
      cleaned = cleaned.substring(3);
    } else if (cleaned.startsWith('0020')) {
      cleaned = cleaned.substring(4);
    } else if (cleaned.startsWith('20') && cleaned.length >= 12) {
      cleaned = cleaned.substring(2);
    }
    return cleaned;
  }

  String _formatEgyptPhone(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[\s\-()]'), '');
    if (cleaned.isEmpty) return '';
    if (cleaned.startsWith('+')) return cleaned;
    if (cleaned.startsWith('00')) return '+${cleaned.substring(2)}';
    if (cleaned.startsWith('20') && cleaned.length >= 12) return '+$cleaned';
    if (cleaned.startsWith('0')) return '+2$cleaned';
    return '+20$cleaned';
  }

  Future<void> _loadInitialData() async {
    if (!mounted) return;
    setState(() => _loadingInitial = true);

    final verticalsRepo = ref.read(sharedVerticalsRepositoryProvider);
    final partnerRepo = ref.read(sharedPartnerRequestsRepositoryProvider);

    List<_VerticalOption> loadedVerticals = const [];
    List<PartnerRequestItemDto> loadedRequests = const [];

    try {
      final rawVerticals = await verticalsRepo.getActiveVerticals();
      loadedVerticals = rawVerticals
          .whereType<Map>()
          .map((item) {
            final map = Map<String, dynamic>.from(item);
            return _VerticalOption(
              id: map['id']?.toString(),
              name: (map['name'] ?? '').toString().trim(),
              nameAr: (map['nameAr'] ?? '').toString().trim(),
            );
          })
          .where((v) => v.name.isNotEmpty || v.nameAr.isNotEmpty)
          .toList(growable: false);
    } catch (_) {
      // Non-fatal: user can still choose "Other" and type their business type.
    }

    try {
      loadedRequests = await partnerRepo.getMyRequests();
    } catch (_) {
      // Non-fatal: form still usable even if history fetch fails.
    }

    if (!mounted) return;
    setState(() {
      _verticals = loadedVerticals;
      _myRequests = loadedRequests;
      _loadingInitial = false;
    });
  }

  bool get _hasPendingRequest =>
      _myRequests.any((r) => r.status == PartnerRequestStatus.PENDING);

  void _stepBranches(int delta) {
    final current = int.tryParse(_branchesCtrl.text.trim()) ?? 1;
    final next = (current + delta).clamp(1, 100);
    setState(() {
      _branchesCtrl.text = '$next';
    });
  }

  Future<void> _submit(AppStrings s) async {
    final isAr = s.isArabic;
    final formValid = _formKey.currentState?.validate() ?? false;
    final hasLicenseSelected = _hasTradeLicense != null;

    if (!hasLicenseSelected) {
      setState(() => _tradeLicenseError = true);
    }

    if (!formValid || !hasLicenseSelected || _selectedRole == null) {
      return;
    }

    String resolvedBusinessType;
    String? resolvedVerticalId;

    if (_selectedVerticalKey == _otherVerticalKey || _selectedVerticalKey == null) {
      resolvedBusinessType = _customBusinessTypeCtrl.text.trim();
      resolvedVerticalId = null;
    } else {
      final matched = _verticals.firstWhere(
        (v) => v.id == _selectedVerticalKey,
        orElse: () => const _VerticalOption(id: null, name: '', nameAr: ''),
      );
      resolvedVerticalId = matched.id;
      resolvedBusinessType = matched.label(isAr).isNotEmpty
          ? matched.label(isAr)
          : matched.name;
    }

    if (resolvedBusinessType.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr ? 'يرجى اختيار أو إدخال نوع النشاط' : 'Please select or enter your business type',
          ),
          backgroundColor: AppColors.error,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final branches = (int.tryParse(_branchesCtrl.text.trim()) ?? 1).clamp(1, 100);
    final mobileFormatted = _formatEgyptPhone(_mobileCtrl.text);
    final landlineRaw = _landlineCtrl.text.trim();
    final landlineFormatted =
        landlineRaw.isNotEmpty ? _formatEgyptPhone(landlineRaw) : null;
    final notesTrimmed = _notesCtrl.text.trim();

    setState(() => _isSubmitting = true);
    try {
      final dto = CreatePartnerRequestDto((b) {
        b.businessName = _businessNameCtrl.text.trim();
        b.firstName = _firstNameCtrl.text.trim();
        b.lastName = _lastNameCtrl.text.trim();
        b.businessType = resolvedBusinessType;
        if (resolvedVerticalId != null && resolvedVerticalId.isNotEmpty) {
          b.verticalId = resolvedVerticalId;
        }
        b.branchesCount = branches;
        b.roleInBusiness = _selectedRole!;
        b.hasTradeLicense = _hasTradeLicense!;
        b.email = _emailCtrl.text.trim();
        b.mobileNumber = mobileFormatted;
        if (landlineFormatted != null && landlineFormatted.isNotEmpty) {
          b.storeLandline = landlineFormatted;
        }
        b.whatsappUpdates = _whatsappUpdates;
        if (notesTrimmed.isNotEmpty) {
          b.notes = notesTrimmed;
        }
      });

      final created = await ref
          .read(sharedPartnerRequestsRepositoryProvider)
          .submitRequest(dto);

      if (!mounted) return;
      setState(() {
        _myRequests = [created, ..._myRequests];
        _isSubmitting = false;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isAr
                ? 'تم إرسال طلب الشراكة بنجاح! تم إشعار الإدارة وسنتواصل معك قريباً.'
                : 'Partner request submitted! Our management team has been notified and will reach out soon.',
          ),
          backgroundColor: AppColors.success,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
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
    final s = AppStrings.of(context);
    final isAr = s.isArabic;
    final profile = ref.watch(profileProvider);
    _prefillFromProfile(profile);

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final surfaceColor = theme.cardColor;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.08);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _buildHeroHeader(context, isAr),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              32 + MediaQuery.paddingOf(context).bottom,
            ),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                if (_loadingInitial)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (_myRequests.isNotEmpty) ...[
                    _buildLatestRequestCard(
                      context,
                      _myRequests.first,
                      isAr: isAr,
                      isDark: isDark,
                      surfaceColor: surfaceColor,
                      borderColor: borderColor,
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_hasPendingRequest)
                    _buildPendingNotice(context, isAr: isAr, isDark: isDark)
                  else
                    _buildRegistrationFormCard(
                      context,
                      s: s,
                      isAr: isAr,
                      isDark: isDark,
                      surfaceColor: surfaceColor,
                      borderColor: borderColor,
                    ),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroHeader(BuildContext context, bool isAr) {
    final topPad = MediaQuery.paddingOf(context).top;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 26),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF0F172A),
            Color(0xFF1E293B),
            Color(0xFF332610),
          ],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Material(
                color: Colors.white.withValues(alpha: 0.12),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(
                    Icons.arrow_back_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.store,
                      color: AppColors.primary,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isAr ? 'شركاء أطلب' : 'Otlob Partner',
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            isAr
                ? 'نمّي نشاطك التجاري مع أطلب!'
                : 'Grow your business with Otlob!',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            isAr
                ? 'انضم لشبكة شركاء أطلب ووصل طلباتك لآلاف العملاء بسرعة وسهولة من خلال لوحة تحكم متكاملة لإدارة متجرك ومبيعاتك.'
                : 'Partner with us to reach more customers through fast delivery and an all-in-one platform to manage orders, menus, and growth.',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.84),
              fontSize: 13.5,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLatestRequestCard(
    BuildContext context,
    PartnerRequestItemDto request, {
    required bool isAr,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
  }) {
    final (statusLabel, statusColor, statusIcon) =
        _statusMeta(request.status, isAr);
    final dateStr = DateFormat('yyyy/MM/dd • hh:mm a')
        .format(request.createdAt.toLocal());

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: statusColor.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(statusIcon, color: statusColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAr ? 'آخر طلب شراكة مقدم' : 'Latest Partner Application',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? Colors.white60 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      request.businessName,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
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
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: borderColor),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _miniMeta(LucideIcons.tag, request.businessType, isDark),
              _miniMeta(
                LucideIcons.building2,
                isAr
                    ? '${request.branchesCount} فرع'
                    : '${request.branchesCount} branch(es)',
                isDark,
              ),
              _miniMeta(LucideIcons.phone, request.mobileNumber, isDark,
                  forceLtr: true),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            dateStr,
            style: TextStyle(
              fontSize: 11.5,
              color: isDark ? Colors.white54 : Colors.black45,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (request.adminNotes != null &&
              request.adminNotes!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${isAr ? 'ملاحظة الإدارة:' : 'Management note:'} ${request.adminNotes}',
                style: const TextStyle(fontSize: 12.5, height: 1.4),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _miniMeta(
    IconData icon,
    String text,
    bool isDark, {
    bool forceLtr = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13.5, color: AppColors.primary),
        const SizedBox(width: 5),
        Text(
          text,
          textDirection: forceLtr ? TextDirection.ltr : null,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white70 : Colors.black87,
          ),
        ),
      ],
    );
  }

  Widget _buildPendingNotice(
    BuildContext context, {
    required bool isAr,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            color: AppColors.primary,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isAr
                      ? 'طلبك قيد المراجعة حالياً'
                      : 'Your application is under review',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isAr
                      ? 'تم إرسال بياناتك لإدارة أطلب بنجاح. سيتواصل معك فريقنا قريباً عبر الهاتف أو المحادثة داخل التطبيق.'
                      : 'Your details have been sent to Otlob management. Our onboarding team will contact you soon via phone or in-app chat.',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRegistrationFormCard(
    BuildContext context, {
    required AppStrings s,
    required bool isAr,
    required bool isDark,
    required Color surfaceColor,
    required Color borderColor,
  }) {
    final inputFill = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);

    InputDecoration fieldDecoration({
      required String label,
      String? hint,
      Widget? prefixIcon,
      Widget? suffixIcon,
    }) {
      return InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: inputFill,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.error),
        ),
      );
    }

    final verticalDropdownItems = <DropdownMenuItem<String>>[
      ..._verticals.where((v) => v.id != null).map(
            (v) => DropdownMenuItem<String>(
              value: v.id!,
              child: Text(v.label(isAr)),
            ),
          ),
      DropdownMenuItem<String>(
        value: _otherVerticalKey,
        child: Text(isAr ? 'نشاط آخر' : 'Other'),
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _sectionHeading(
              isAr ? 'بيانات النشاط التجاري' : 'Business Information',
              LucideIcons.store,
            ),
            const SizedBox(height: 14),

            // 1. Business Name
            TextFormField(
              key: const ValueKey('partner_business_name_field'),
              controller: _businessNameCtrl,
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                label: isAr ? 'اسم النشاط التجاري *' : 'Your Business Name *',
                hint: isAr ? 'مثال: مطعم النيل' : 'e.g. Nile Grill Restaurant',
                prefixIcon: const Icon(LucideIcons.store, size: 18),
              ),
              validator: (v) {
                if (v == null || v.trim().length < 2) {
                  return isAr
                      ? 'يرجى إدخال اسم النشاط التجاري'
                      : 'Please enter your business name';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // 2. First Name & Last Name
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('partner_first_name_field'),
                    controller: _firstNameCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: fieldDecoration(
                      label: isAr ? 'الاسم الأول *' : 'First Name *',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return isAr ? 'مطلوب' : 'Required';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('partner_last_name_field'),
                    controller: _lastNameCtrl,
                    textInputAction: TextInputAction.next,
                    decoration: fieldDecoration(
                      label: isAr ? 'اسم العائلة *' : 'Last Name *',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return isAr ? 'مطلوب' : 'Required';
                      }
                      return null;
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 3. Business Type (Dynamic verticals from backend + Other)
            DropdownButtonFormField<String>(
              key: const ValueKey('partner_business_type_dropdown'),
              initialValue: _selectedVerticalKey,
              isExpanded: true,
              decoration: fieldDecoration(
                label: isAr ? 'نوع النشاط *' : 'Business Type *',
                prefixIcon: const Icon(LucideIcons.layoutGrid, size: 18),
              ),
              items: verticalDropdownItems,
              onChanged: (val) {
                setState(() => _selectedVerticalKey = val);
              },
              validator: (v) {
                if (v == null || v.isEmpty) {
                  return isAr
                      ? 'يرجى اختيار نوع النشاط'
                      : 'Please select a business type';
                }
                return null;
              },
            ),
            if (_selectedVerticalKey == _otherVerticalKey) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const ValueKey('partner_custom_type_field'),
                controller: _customBusinessTypeCtrl,
                textInputAction: TextInputAction.next,
                decoration: fieldDecoration(
                  label: isAr ? 'اذكر نوع النشاط *' : 'Specify Business Type *',
                  hint: isAr ? 'مثال: مخبوزات، زهور...' : 'e.g. Bakery, Flowers...',
                ),
                validator: (v) {
                  if (_selectedVerticalKey == _otherVerticalKey &&
                      (v == null || v.trim().isEmpty)) {
                    return isAr
                        ? 'يرجى كتابة نوع النشاط'
                        : 'Please enter your business type';
                  }
                  return null;
                },
              ),
            ],
            const SizedBox(height: 12),

            // 4. Number of Branches
            TextFormField(
              key: const ValueKey('partner_branches_field'),
              controller: _branchesCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                label: isAr ? 'عدد الفروع *' : 'Number of Branches *',
                prefixIcon: const Icon(LucideIcons.building2, size: 18),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _stepBranches(-1),
                      icon: const Icon(
                        Icons.remove_circle_outline_rounded,
                        size: 20,
                      ),
                    ),
                    IconButton(
                      constraints: const BoxConstraints(
                        minWidth: 36,
                        minHeight: 36,
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _stepBranches(1),
                      icon: const Icon(
                        Icons.add_circle_outline_rounded,
                        size: 20,
                      ),
                    ),
                  ],
                ),
              ),
              validator: (v) {
                final parsed = int.tryParse((v ?? '').trim());
                if (parsed == null || parsed < 1 || parsed > 100) {
                  return isAr
                      ? 'أدخل رقم بين 1 و 100'
                      : 'Enter a number between 1 and 100';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // 5. Role in Business
            DropdownButtonFormField<PartnerBusinessRole>(
              key: const ValueKey('partner_role_dropdown'),
              initialValue: _selectedRole,
              isExpanded: true,
              decoration: fieldDecoration(
                label: isAr
                    ? 'دورك في النشاط التجاري *'
                    : 'Your Role in Your Business *',
                prefixIcon: const Icon(LucideIcons.briefcase, size: 18),
              ),
              items: PartnerBusinessRole.values
                  .map(
                    (role) => DropdownMenuItem<PartnerBusinessRole>(
                      value: role,
                      child: Text(_roleLabel(role, isAr)),
                    ),
                  )
                  .toList(),
              onChanged: (val) => setState(() => _selectedRole = val),
              validator: (v) => v == null
                  ? (isAr ? 'يرجى اختيار دورك' : 'Please select your role')
                  : null,
            ),
            const SizedBox(height: 16),

            // 6. Trade License Yes/No
            Text(
              isAr
                  ? 'هل لديك سجل تجاري / رخصة نشاط؟ *'
                  : 'Do you have a trade license? *',
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildChoiceTile(
                    key: const ValueKey('partner_license_yes'),
                    label: isAr ? 'نعم' : 'Yes',
                    selected: _hasTradeLicense == true,
                    isDark: isDark,
                    borderColor: borderColor,
                    onTap: () => setState(() {
                      _hasTradeLicense = true;
                      _tradeLicenseError = false;
                    }),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildChoiceTile(
                    key: const ValueKey('partner_license_no'),
                    label: isAr ? 'لا' : 'No',
                    selected: _hasTradeLicense == false,
                    isDark: isDark,
                    borderColor: borderColor,
                    onTap: () => setState(() {
                      _hasTradeLicense = false;
                      _tradeLicenseError = false;
                    }),
                  ),
                ),
              ],
            ),
            if (_tradeLicenseError) ...[
              const SizedBox(height: 6),
              Text(
                isAr
                    ? 'يرجى تحديد ما إذا كان لديك سجل تجاري'
                    : 'Please select whether you have a trade license',
                style: const TextStyle(color: AppColors.error, fontSize: 12),
              ),
            ],

            const SizedBox(height: 20),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 18),

            _sectionHeading(
              isAr ? 'بيانات التواصل' : 'Contact Details',
              LucideIcons.phoneCall,
            ),
            const SizedBox(height: 14),

            // 7. Email
            TextFormField(
              key: const ValueKey('partner_email_field'),
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                label: isAr ? 'البريد الإلكتروني *' : 'Email *',
                hint: 'partner@store.com',
                prefixIcon: const Icon(LucideIcons.mail, size: 18),
              ),
              validator: (v) {
                final trimmed = (v ?? '').trim();
                final emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
                if (!emailRegex.hasMatch(trimmed)) {
                  return isAr
                      ? 'يرجى إدخال بريد إلكتروني صحيح'
                      : 'Please enter a valid email address';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),

            // 8. Mobile Number (+20)
            TextFormField(
              key: const ValueKey('partner_mobile_field'),
              controller: _mobileCtrl,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                label: isAr ? 'رقم الموبايل *' : 'Mobile Number *',
                hint: '010XXXXXXXX',
                prefixIcon: _egyptPrefixBadge(isDark),
              ),
              validator: (v) {
                final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                if (digits.length < 9) {
                  return isAr
                      ? 'يرجى إدخال رقم موبايل صحيح'
                      : 'Please enter a valid mobile number';
                }
                return null;
              },
            ),
            const SizedBox(height: 10),

            // Info Callout
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.blueAccent.withValues(alpha: 0.12)
                    : const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Colors.blueAccent.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isAr
                          ? 'سيتم إشعار الإدارة تلقائياً فور الإرسال، وسيتواصل معك فريق أطلب عبر هذا الرقم أو عبر المحادثة داخل التطبيق لاستكمال التفعيل.'
                          : 'Management is notified automatically upon submission and will contact you via this number or in-app chat to complete onboarding.',
                      style: TextStyle(
                        fontSize: 12.2,
                        height: 1.45,
                        color: isDark ? Colors.white70 : const Color(0xFF1E3A8A),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 9. Optional Store Landline
            TextFormField(
              key: const ValueKey('partner_landline_field'),
              controller: _landlineCtrl,
              keyboardType: TextInputType.phone,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: fieldDecoration(
                label: isAr
                    ? 'تليفون المتجر الأرضي (اختياري)'
                    : 'Store Landline (Optional)',
                hint: '050XXXXXXX',
                prefixIcon: _egyptPrefixBadge(isDark),
              ),
            ),
            const SizedBox(height: 12),

            // 10. Optional Notes
            TextFormField(
              key: const ValueKey('partner_notes_field'),
              controller: _notesCtrl,
              maxLines: 3,
              maxLength: 500,
              decoration: fieldDecoration(
                label: isAr ? 'ملاحظات إضافية (اختياري)' : 'Additional Notes (Optional)',
                hint: isAr
                    ? 'العنوان، المدينة، أو أنسب وقت للتواصل...'
                    : 'City, address, or best time to reach you...',
              ),
            ),
            const SizedBox(height: 6),

            // 11. WhatsApp Updates Checkbox
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _whatsappUpdates = !_whatsappUpdates),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Checkbox(
                      value: _whatsappUpdates,
                      activeColor: AppColors.primary,
                      onChanged: (v) =>
                          setState(() => _whatsappUpdates = v ?? false),
                    ),
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Text(
                            isAr
                                ? 'أرغب في استلام التحديثات والتواصل عبر'
                                : "I'd like to get updates & onboarding via",
                            style: const TextStyle(fontSize: 13),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF25D366)
                                  .withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              isAr ? 'واتساب' : 'WhatsApp',
                              style: const TextStyle(
                                color: Color(0xFF16A34A),
                                fontWeight: FontWeight.w700,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),

            // Submit Button
            SizedBox(
              height: 52,
              child: ElevatedButton.icon(
                key: const ValueKey('partner_submit_button'),
                onPressed: _isSubmitting ? null : () => _submit(s),
                icon: _isSubmitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(
                        LucideIcons.send,
                        size: 18,
                        color: Colors.black,
                      ),
                label: Text(
                  isAr ? 'تسجيل كشريك' : 'Register as a Partner',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.black,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor:
                      AppColors.primary.withValues(alpha: 0.55),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeading(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
  }

  Widget _egyptPrefixBadge(bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.08)
            : Colors.black.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text(
        '+20',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 13,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  Widget _buildChoiceTile({
    Key? key,
    required String label,
    required bool selected,
    required bool isDark,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primary.withValues(alpha: isDark ? 0.16 : 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primary : borderColor,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 19,
              color: selected
                  ? AppColors.primary
                  : (isDark ? Colors.white54 : Colors.black45),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _roleLabel(PartnerBusinessRole role, bool isAr) {
    if (role == PartnerBusinessRole.OWNER) {
      return isAr ? 'مالك النشاط' : 'Business Owner';
    }
    if (role == PartnerBusinessRole.MANAGER) {
      return isAr ? 'مدير عام / مدير فرع' : 'General / Branch Manager';
    }
    if (role == PartnerBusinessRole.OPERATIONS) {
      return isAr ? 'مسؤول التشغيل' : 'Operations Manager';
    }
    if (role == PartnerBusinessRole.MARKETING) {
      return isAr ? 'مسؤول التسويق والمبيعات' : 'Marketing / Sales';
    }
    return isAr ? 'أخرى' : 'Other';
  }

  (String, Color, IconData) _statusMeta(
    PartnerRequestStatus status,
    bool isAr,
  ) {
    if (status == PartnerRequestStatus.APPROVED) {
      return (
        isAr ? 'تمت الموافقة' : 'Approved',
        AppColors.success,
        Icons.verified_rounded,
      );
    }
    if (status == PartnerRequestStatus.CONTACTED) {
      return (
        isAr ? 'جاري المتابعة' : 'Contacted',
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
      isAr ? 'قيد المراجعة' : 'Pending Review',
      AppColors.primary,
      Icons.hourglass_top_rounded,
    );
  }
}

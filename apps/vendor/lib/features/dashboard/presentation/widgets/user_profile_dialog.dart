import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:dio/dio.dart' as dio;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:api/api.dart';
import 'package:data/data.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:vendor/core/utils/error_utils.dart';
import 'package:core/core.dart';

class UserProfileDialog extends ConsumerStatefulWidget {
  final VoidCallback? onProfileUpdated;

  const UserProfileDialog({
    super.key,
    this.onProfileUpdated,
  });

  @override
  ConsumerState<UserProfileDialog> createState() => _UserProfileDialogState();
}

class _UserProfileDialogState extends ConsumerState<UserProfileDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _currentPasswordController = TextEditingController();
  final _phoneController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingAvatar = false;
  bool _obscureCurrentPassword = true;
  bool _hasPassword = true;

  bool get _isEmailChanged {
    final newEmail = _emailController.text.trim();
    return newEmail.isNotEmpty &&
        newEmail.toLowerCase() != _initialEmail.trim().toLowerCase();
  }
  List<String> _linkedProviders = const [];
  String _initialName = '';
  String _initialEmail = '';
  String _initialPhone = '';
  String? _avatarUrl;
  String? _role;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _fetchProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _currentPasswordController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _fetchProfile() async {
    try {
      final userRepo = ref.read(sharedUserRepositoryProvider);
      final response = await userRepo.getUser();
      final data = response is Map && response.containsKey('data') && response['data'] is Map
          ? response['data']
          : (response is Map ? response : {});

      if (mounted) {
        setState(() {
          _initialName = data['name']?.toString() ?? '';
          _initialEmail = data['email']?.toString() ?? '';
          _initialPhone = data['phone']?.toString() ?? '';
          _nameController.text = _initialName;
          _emailController.text = _initialEmail;
          _phoneController.text = _initialPhone;
          _avatarUrl = data['avatar']?.toString();
          _role = data['role']?.toString();
          if (data['hasPassword'] is bool) {
            _hasPassword = data['hasPassword'] as bool;
          }
          if (data['linkedProviders'] is Iterable) {
            _linkedProviders = (data['linkedProviders'] as Iterable)
                .map((p) => p.toString().trim().toUpperCase())
                .where((p) => p.isNotEmpty)
                .toList();
          }
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ApiErrorMapper.fromError(e);
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = ImagePicker();
    final XFile? image;
    try {
      image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
    } catch (e) {
      MediaPermissionHelper.handlePickerError(
        e,
        context: mounted ? context : null,
      );
      return;
    }
    if (image == null) return;

    XFile? finalFile;
    try {
      final cropped = await ImageCropper().cropImage(
        sourcePath: image.path,
        aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
        compressQuality: 85,
        maxWidth: 1024,
        maxHeight: 1024,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Avatar',
            toolbarColor: const Color(0xFFD4920E),
            toolbarWidgetColor: Colors.white,
            activeControlsWidgetColor: const Color(0xFFD4920E),
            initAspectRatio: CropAspectRatioPreset.square,
            lockAspectRatio: true,
            cropStyle: CropStyle.circle,
          ),
          IOSUiSettings(
            title: 'Crop Avatar',
            aspectRatioLockEnabled: true,
            resetAspectRatioEnabled: false,
            cropStyle: CropStyle.circle,
          ),
        ],
      );
      if (cropped == null) {
        return;
      }
      finalFile = XFile(cropped.path);
    } catch (cropErr) {
      debugPrint('ImageCropper failed or not available, using original image: $cropErr');
      finalFile = image;
    }

    if (!mounted) return;
    setState(() {
      _isUploadingAvatar = true;
      _errorMessage = null;
    });

    try {
      final bytes = await finalFile.readAsBytes();
      final multipartFile = dio.MultipartFile.fromBytes(bytes, filename: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg');
      final userRepo = ref.read(sharedUserRepositoryProvider);
      final response = await userRepo.uploadAvatar(multipartFile);

      final data = response is Map && response.containsKey('data') && response['data'] is Map
          ? response['data']
          : (response is Map ? response : {});

      final newAvatar = data['avatar']?.toString() ?? data['url']?.toString();

      if (mounted) {
        setState(() {
          if (newAvatar != null && newAvatar.isNotEmpty) {
            _avatarUrl = newAvatar;
          }
          _isUploadingAvatar = false;
        });
        widget.onProfileUpdated?.call();
        final isAr = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(isAr ? 'تم تحديث الصورة الشخصية بنجاح' : 'Avatar updated successfully'),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
          _errorMessage = ApiErrorMapper.fromError(e);
        });
      }
    }
  }

  Future<void> _handleAvatarAction() async {
    final hasAvatar = _avatarUrl != null && _avatarUrl!.trim().isNotEmpty;
    final action = await AvatarActionsSheet.show(
      context,
      hasAvatar: hasAvatar,
    );
    if (action == null || !mounted) return;
    if (action == AvatarAction.upload) {
      await _pickAndUploadAvatar();
    } else {
      await _removeAvatar();
    }
  }

  Future<void> _removeAvatar() async {
    if (!mounted) return;
    setState(() {
      _isUploadingAvatar = true;
      _errorMessage = null;
    });
    try {
      await ref.read(sharedUserRepositoryProvider).deleteAvatar();
      if (mounted) {
        setState(() {
          _avatarUrl = null;
          _isUploadingAvatar = false;
        });
        widget.onProfileUpdated?.call();
        final isAr = Localizations.localeOf(context).languageCode == 'ar';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr
                  ? 'تمت إزالة الصورة الشخصية بنجاح'
                  : 'Profile picture removed successfully',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploadingAvatar = false;
          _errorMessage = ApiErrorMapper.fromError(e);
        });
      }
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) return;

    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final newName = _nameController.text.trim();
    final newEmail = _emailController.text.trim();
    final newPhone = _phoneController.text.trim();
    final emailChanged = newEmail.isNotEmpty &&
        newEmail.toLowerCase() != _initialEmail.trim().toLowerCase();

    if (emailChanged &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(newEmail)) {
      setState(() {
        _errorMessage = isAr
            ? 'يرجى إدخال بريد إلكتروني صالح.'
            : 'Please enter a valid email address.';
      });
      return;
    }

    final currentPassword = _currentPasswordController.text;
    if (emailChanged && _hasPassword && currentPassword.isEmpty) {
      setState(() {
        _errorMessage = isAr
            ? 'يرجى إدخال كلمة المرور الحالية لتأكيد تغيير البريد الإلكتروني.'
            : 'Please enter your current password to confirm changing your email.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final userRepo = ref.read(sharedUserRepositoryProvider);
      final nameOrPhoneChanged = newName != _initialName.trim() ||
          newPhone != _initialPhone.trim();

      if (!emailChanged || nameOrPhoneChanged) {
        final dto = UpdateUserDto((b) {
          b.name = newName;
          if (newPhone.isNotEmpty) {
            b.phone = newPhone;
          }
        });
        await userRepo.updateUser(dto);
        _initialName = newName;
        _initialPhone = newPhone;
      }

      if (emailChanged) {
        final rawReq = await userRepo.requestEmailChange(
          newEmail,
          currentPassword: _hasPassword ? currentPassword : null,
        );
        final reqData = rawReq is Map
            ? Map<String, dynamic>.from(rawReq)
            : <String, dynamic>{};
        final pendingEmail =
            reqData['pendingEmail']?.toString().trim().isNotEmpty == true
                ? reqData['pendingEmail'].toString().trim()
                : newEmail;
        final willUnlinkGoogle = reqData['willUnlinkGoogle'] is bool
            ? reqData['willUnlinkGoogle'] as bool
            : _linkedProviders.contains('GOOGLE');
        final hasPassword = reqData['hasPassword'] is bool
            ? reqData['hasPassword'] as bool
            : _hasPassword;

        if (!mounted) return;
        setState(() => _isSaving = false);

        bool googleUnlinked = false;
        final verified = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (dialogCtx) => VerifyEmailChangeDialog(
            newEmail: pendingEmail,
            willUnlinkGoogle: willUnlinkGoogle,
            hasPassword: hasPassword,
            errorFormatter: ErrorUtils.translate,
            onVerify: (code) async {
              final rawVerify = await userRepo.verifyEmailChange(
                newEmail: pendingEmail,
                code: code,
              );
              final verifyData = rawVerify is Map
                  ? Map<String, dynamic>.from(rawVerify)
                  : <String, dynamic>{};
              googleUnlinked = verifyData['googleUnlinked'] == true;
              if (googleUnlinked) {
                try {
                  await GoogleSignInService.signOut();
                } catch (_) {}
              }
              if (mounted) {
                setState(() {
                  _initialEmail =
                      verifyData['email']?.toString().trim().isNotEmpty == true
                          ? verifyData['email'].toString().trim()
                          : pendingEmail;
                  _emailController.text = _initialEmail;
                  if (verifyData['linkedProviders'] is Iterable) {
                    _linkedProviders = (verifyData['linkedProviders'] as Iterable)
                        .map((p) => p.toString().trim().toUpperCase())
                        .where((p) => p.isNotEmpty)
                        .toList();
                  } else if (googleUnlinked) {
                    _linkedProviders = _linkedProviders
                        .where((p) => p.toUpperCase() != 'GOOGLE')
                        .toList();
                  }
                });
              }
            },
            onResend: () async {
              await userRepo.requestEmailChange(pendingEmail);
            },
          ),
        );

        if (verified == true && mounted) {
          widget.onProfileUpdated?.call();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                googleUnlinked
                    ? (isAr
                        ? 'تم تأكيد بريدك الإلكتروني الجديد وفك ربط حساب Google تلقائياً.'
                        : 'New email verified and your Google account was automatically unlinked.')
                    : (isAr
                        ? 'تم تأكيد وتحديث بريدك الإلكتروني بنجاح.'
                        : 'Your email has been verified and updated successfully.'),
              ),
              backgroundColor: AppColors.success,
            ),
          );
          Navigator.of(context).pop();
        }
        return;
      }

      if (mounted) {
        setState(() {
          _isSaving = false;
        });
        widget.onProfileUpdated?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isAr ? 'تم حفظ البيانات بنجاح' : 'Profile updated successfully',
            ),
            backgroundColor: AppColors.success,
          ),
        );
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = ApiErrorMapper.fromError(e);
        });
      }
    }
  }

  void _showChangePassword() {
    showDialog(
      context: context,
      builder: (dialogCtx) => ChangePasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (currentPassword, newPassword) async {
          final userRepo = ref.read(sharedUserRepositoryProvider);
          await userRepo.changePassword(currentPassword, newPassword);
          if (dialogCtx.mounted) {
            final isAr = Localizations.localeOf(dialogCtx).languageCode == 'ar';
            ScaffoldMessenger.of(dialogCtx).showSnackBar(
              SnackBar(
                content: Text(isAr ? 'تم تغيير كلمة المرور بنجاح' : 'Password changed successfully'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  void _showSetPassword() {
    showDialog(
      context: context,
      builder: (dialogCtx) => SetPasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (newPassword) async {
          await ref.read(sharedUserRepositoryProvider).setPassword(newPassword);
          if (mounted) {
            setState(() => _hasPassword = true);
          }
          if (dialogCtx.mounted) {
            final isAr = Localizations.localeOf(dialogCtx).languageCode == 'ar';
            ScaffoldMessenger.of(dialogCtx).showSnackBar(
              SnackBar(
                content: Text(
                  isAr
                      ? 'تم تعيين كلمة المرور بنجاح'
                      : 'Password set successfully',
                ),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  void _showLinkedAccounts() {
    showDialog(
      context: context,
      builder: (dialogCtx) => LinkedAccountsDialog(
        initialLinkedProviders: _linkedProviders,
        initialHasPassword: _hasPassword,
        userEmail: _emailController.text.trim(),
        errorFormatter: ErrorUtils.translate,
        onLinkProvider: (provider) async {
          final normalized = provider.trim().toUpperCase();
          if (normalized != 'GOOGLE') {
            throw Exception('auth.error.unsupported_social_provider');
          }
          final idToken = await GoogleSignInService.getIdToken();
          final dto = SocialLoginDto(
            (b) => b
              ..provider = SocialLoginDtoProviderEnum.GOOGLE
              ..idToken = idToken
              ..app = SocialLoginDtoAppEnum.vendor,
          );
          await ref.read(sharedAuthRepositoryProvider).linkSocialAccount(dto);
          if (mounted) {
            setState(() {
              _linkedProviders = {..._linkedProviders, normalized}.toList();
            });
          }
          await _fetchProfile();
        },
        onUnlinkProvider: (provider) async {
          final normalized = provider.trim().toUpperCase();
          await ref
              .read(sharedAuthRepositoryProvider)
              .unlinkSocialAccount(normalized);
          if (normalized == 'GOOGLE') {
            await GoogleSignInService.signOut();
          }
          if (mounted) {
            setState(() {
              _linkedProviders = _linkedProviders
                  .where((p) => p.toUpperCase() != normalized)
                  .toList();
            });
          }
          await _fetchProfile();
        },
        onSetPassword: (newPassword) async {
          await ref.read(sharedUserRepositoryProvider).setPassword(newPassword);
          if (mounted) {
            setState(() => _hasPassword = true);
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final busy = _isSaving || _isUploadingAvatar;

    return AppDialog(
      maxWidth: 520,
      canPop: !busy,
      header: AppDialogHeader(
        icon: LucideIcons.user,
        title: l10n.editUserProfile,
        subtitleWidget: _role != null
            ? Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  AppBadgePill(
                    text: _role!.replaceAll('_', ' '),
                    accentColor: AppColors.primary,
                  ),
                ],
              )
            : null,
        isCloseDisabled: busy,
        onClose: () => Navigator.of(context).pop(),
      ),
      body: _isLoading
          ? const SizedBox(
              height: 220,
              child: Center(child: CircularProgressIndicator()),
            )
          : Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_errorMessage != null &&
                      _errorMessage!.trim().isNotEmpty) ...[
                    AppDialogErrorBanner(
                      message: ErrorUtils.translate(context, _errorMessage),
                    ),
                    const SizedBox(height: 16),
                  ],

                  // Avatar Section
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CircleAvatar(
                          radius: 48,
                          backgroundColor:
                              AppColors.primary.withValues(alpha: 0.12),
                          // Backend returns a relative path — resolve it
                          // or the image silently fails to load even
                          // though the upload reported success.
                          backgroundImage:
                              _avatarUrl != null && _avatarUrl!.isNotEmpty
                                  ? CachedNetworkImageProvider(
                                      ImageUtils.formatImageUrl(_avatarUrl),
                                    )
                                  : null,
                          child: _avatarUrl == null || _avatarUrl!.isEmpty
                              ? const Icon(
                                  LucideIcons.user,
                                  size: 46,
                                  color: AppColors.primary,
                                )
                              : null,
                        ),
                        if (_isUploadingAvatar)
                          Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Center(
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            ),
                          ),
                        PositionedDirectional(
                          bottom: 0,
                          end: 0,
                          child: InkWell(
                            onTap: busy ? null : _handleAvatarAction,
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: AppDialogStyles.backgroundColor(context),
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                LucideIcons.camera,
                                size: 15,
                                color: AppColors.onPrimary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_avatarUrl != null && _avatarUrl!.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Center(
                      child: TextButton.icon(
                        onPressed: busy
                            ? null
                            : () async {
                                final confirmed = await AppConfirmDialog.show(
                                  context,
                                  title: isAr
                                      ? 'إزالة الصورة الشخصية'
                                      : 'Remove Profile Picture',
                                  message: isAr
                                      ? 'هل أنت متأكد من رغبتك في إزالة صورتك الشخصية؟'
                                      : 'Are you sure you want to remove your profile picture?',
                                  confirmLabel: isAr ? 'إزالة' : 'Remove',
                                  cancelLabel: isAr ? 'إلغاء' : 'Cancel',
                                  icon: LucideIcons.trash2,
                                  confirmIcon: LucideIcons.trash2,
                                  isDestructive: true,
                                );
                                if (confirmed == true && mounted) {
                                  await _removeAvatar();
                                }
                              },
                        icon: const Icon(
                          LucideIcons.trash2,
                          size: 14,
                          color: AppColors.error,
                        ),
                        label: Text(
                          isAr ? 'إزالة الصورة الشخصية' : 'Remove Profile Picture',
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),

                  // Form Fields
                  AppFieldLabel(label: l10n.name, isRequired: true),
                  TextFormField(
                    controller: _nameController,
                    enabled: !_isSaving,
                    textInputAction: TextInputAction.next,
                    decoration: AppDialogStyles.inputDecoration(
                      context,
                      hintText: l10n.name,
                      icon: LucideIcons.user,
                    ),
                    validator: (val) => (val == null || val.trim().isEmpty)
                        ? l10n.requiredField
                        : null,
                  ),
                  const SizedBox(height: 16),

                  AppFieldLabel(label: l10n.emailAddress),
                  TextFormField(
                    key: const ValueKey('vendor_profile_email_field'),
                    controller: _emailController,
                    enabled: !_isSaving,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.next,
                    keyboardType: TextInputType.emailAddress,
                    onChanged: (_) => setState(() {}),
                    decoration: AppDialogStyles.inputDecoration(
                      context,
                      hintText: l10n.emailAddress,
                      icon: LucideIcons.mail,
                    ),
                  ),
                  if (_hasPassword && _isEmailChanged) ...[
                    const SizedBox(height: 16),
                    AppFieldLabel(
                      label: isAr ? 'كلمة المرور الحالية' : 'Current Password',
                      isRequired: true,
                    ),
                    TextFormField(
                      key: const ValueKey(
                        'vendor_profile_current_password_field',
                      ),
                      controller: _currentPasswordController,
                      enabled: !_isSaving,
                      obscureText: _obscureCurrentPassword,
                      textInputAction: TextInputAction.next,
                      decoration: AppDialogStyles.inputDecoration(
                        context,
                        hintText: isAr
                            ? 'أدخل كلمة المرور الحالية لتأكيد تغيير البريد'
                            : 'Enter current password to confirm email change',
                        icon: LucideIcons.lock,
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscureCurrentPassword
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 18,
                          ),
                          onPressed: () => setState(
                            () => _obscureCurrentPassword =
                                !_obscureCurrentPassword,
                          ),
                        ),
                      ),
                      validator: (val) =>
                          (_hasPassword &&
                              _isEmailChanged &&
                              (val == null || val.isEmpty))
                          ? l10n.requiredField
                          : null,
                    ),
                  ],
                  const SizedBox(height: 10),
                  EmailChangeNoticeBanner(
                    hasGoogleLinked: _linkedProviders.contains('GOOGLE'),
                    hasPassword: _hasPassword,
                    compact: true,
                  ),
                  const SizedBox(height: 16),

                  AppFieldLabel(label: l10n.phone),
                  TextFormField(
                    controller: _phoneController,
                    enabled: !_isSaving,
                    textDirection: TextDirection.ltr,
                    textInputAction: TextInputAction.done,
                    keyboardType: TextInputType.phone,
                    decoration: AppDialogStyles.inputDecoration(
                      context,
                      hintText: l10n.phone,
                      icon: LucideIcons.phone,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Security Section
                  // NOTE: no self-delete here — users cannot delete their
                  // own account. Admins remove other users from the
                  // Users page (which already blocks self-deletion).
                  AppDialogSectionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          isAr ? 'الأمان والحساب' : 'Security & Account',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _isSaving
                              ? null
                              : (_hasPassword
                                    ? _showChangePassword
                                    : _showSetPassword),
                          icon: const Icon(LucideIcons.keyRound, size: 16),
                          label: Text(
                            _hasPassword
                                ? (isAr ? 'تغيير كلمة المرور' : 'Change Password')
                                : (isAr ? 'تعيين كلمة مرور' : 'Set Password'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(44),
                            foregroundColor: theme.colorScheme.onSurface,
                            side: BorderSide(
                              color: AppDialogStyles.borderColor(context),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _isSaving ? null : _showLinkedAccounts,
                          icon: const Icon(LucideIcons.link2, size: 16),
                          label: Text(
                            _linkedProviders.isEmpty
                                ? (isAr ? 'الحسابات المرتبطة' : 'Linked Accounts')
                                : (isAr
                                      ? 'الحسابات المرتبطة (${_linkedProviders.map((p) => p == 'GOOGLE' ? 'Google' : (p == 'APPLE' ? 'Apple' : p)).join(' • ')})'
                                      : 'Linked Accounts (${_linkedProviders.map((p) => p == 'GOOGLE' ? 'Google' : (p == 'APPLE' ? 'Apple' : p)).join(' • ')})'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(44),
                            foregroundColor: theme.colorScheme.onSurface,
                            side: BorderSide(
                              color: AppDialogStyles.borderColor(context),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
      footer: _isLoading
          ? null
          : AppDialogFooter(
              cancelLabel: l10n.cancel,
              onCancel: () => Navigator.of(context).pop(),
              confirmLabel: l10n.save,
              confirmIcon: LucideIcons.save,
              isLoading: _isSaving,
              onConfirm: _isSaving ? null : _saveProfile,
            ),
    );
  }
}

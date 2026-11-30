import 'package:api/api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:driver/core/utils/error_utils.dart';
import 'package:driver/features/dashboard/presentation/driver_profile_provider.dart';
import 'package:driver/l10n/app_localizations.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:data/data.dart';

class IdentityScreen extends ConsumerStatefulWidget {
  const IdentityScreen({super.key});

  @override
  ConsumerState<IdentityScreen> createState() => _IdentityScreenState();
}

class _IdentityScreenState extends ConsumerState<IdentityScreen> {
  bool _hasPassword = true;
  List<String> _linkedProviders = const [];
  String? _accountEmail;

  @override
  void initState() {
    super.initState();
    Future.microtask(_fetchAccountSecurity);
  }

  Future<void> _fetchAccountSecurity() async {
    try {
      final raw = await ref.read(sharedUserRepositoryProvider).getUser();
      if (!mounted) return;
      final data = raw is Map && raw['data'] is Map
          ? Map<String, dynamic>.from(raw['data'] as Map)
          : (raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{});
      setState(() {
        if (data['hasPassword'] is bool) {
          _hasPassword = data['hasPassword'] as bool;
        }
        if (data['linkedProviders'] is Iterable) {
          _linkedProviders = (data['linkedProviders'] as Iterable)
              .map((p) => p.toString().trim().toUpperCase())
              .where((p) => p.isNotEmpty)
              .toList();
        }
        _accountEmail = data['email']?.toString();
      });
    } catch (_) {}
  }

  void _showChangePassword(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => ChangePasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (currentPassword, newPassword) async {
          final userRepo = ref.read(sharedUserRepositoryProvider);
          await userRepo.changePassword(currentPassword, newPassword);
          if (context.mounted) {
            final isAr = Localizations.localeOf(context).languageCode == 'ar';
            ScaffoldMessenger.of(context).showSnackBar(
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

  void _showSetPassword(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => SetPasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (newPassword) async {
          await ref.read(sharedUserRepositoryProvider).setPassword(newPassword);
          if (mounted) {
            setState(() => _hasPassword = true);
          }
          if (context.mounted) {
            final isAr = Localizations.localeOf(context).languageCode == 'ar';
            ScaffoldMessenger.of(context).showSnackBar(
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

  void _showLinkedAccounts(BuildContext context, String? fallbackEmail) {
    showDialog(
      context: context,
      builder: (ctx) => LinkedAccountsDialog(
        initialLinkedProviders: _linkedProviders,
        initialHasPassword: _hasPassword,
        userEmail: (_accountEmail?.isNotEmpty == true)
            ? _accountEmail
            : fallbackEmail,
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
              ..app = SocialLoginDtoAppEnum.driver,
          );
          await ref.read(sharedAuthRepositoryProvider).linkSocialAccount(dto);
          if (mounted) {
            setState(() {
              _linkedProviders = {..._linkedProviders, normalized}.toList();
            });
          }
          await _fetchAccountSecurity();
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
          await _fetchAccountSecurity();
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
    final profileState = ref.watch(driverProfileProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.personalInformation),
      ),
      body: profileState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ErrorUtils.translate(context, err),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(driverProfileProvider),
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
        data: (profileData) {
          if (profileData == null) {
            return Center(child: Text(l10n.noDataAvailable));
          }

          final data = profileData is Map && profileData.containsKey('data') && profileData['data'] is Map
              ? profileData['data']
              : (profileData ?? {});
          final user = data['user'] ?? {};
          // Full name is read-only: drivers cannot edit it (managed by admin).
          final fullName = (data['name'] ?? user['name'] ?? '').toString();
          final userEmail = user['email']?.toString();

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24.0,
              24.0,
              24.0,
              24.0 + MediaQuery.paddingOf(context).bottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildReadOnlyField(
                  l10n.fullName,
                  fullName.isEmpty ? l10n.notProvided : fullName,
                  LucideIcons.user,
                ),
                const SizedBox(height: 16),
                _buildReadOnlyField(l10n.emailAddress, userEmail ?? l10n.notProvided, LucideIcons.mail),
                const SizedBox(height: 16),
                _buildReadOnlyField(l10n.phone, user['phone'] ?? l10n.notProvided, LucideIcons.phone),
                const SizedBox(height: 16),
                // National ID explicitly read-only based on user request
                _buildReadOnlyField(l10n.nationalId, data['nationalId'] ?? l10n.notProvided, LucideIcons.creditCard),
                const SizedBox(height: 32),
                Text(
                  isAr ? 'الأمان والحساب' : 'Security & Account',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () => _hasPassword
                      ? _showChangePassword(context)
                      : _showSetPassword(context),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.keyRound, color: Theme.of(context).colorScheme.primary, size: 20),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            _hasPassword
                                ? (isAr ? 'تغيير كلمة المرور' : 'Change Password')
                                : (isAr ? 'تعيين كلمة مرور' : 'Set Password'),
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () => _showLinkedAccounts(context, userEmail),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Theme.of(context).dividerColor),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.link2, color: Theme.of(context).colorScheme.primary, size: 20),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text(
                            isAr ? 'الحسابات المرتبطة' : 'Linked Accounts',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        ),
                        if (_linkedProviders.isNotEmpty) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.success.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _linkedProviders
                                  .map((p) => p == 'GOOGLE'
                                      ? 'Google'
                                      : (p == 'APPLE' ? 'Apple' : p))
                                  .join(' • '),
                              style: const TextStyle(
                                color: AppColors.success,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4)),
                      ],
                    ),
                  ),
                ),
                // NOTE: no self-delete — drivers cannot delete their own
                // account. (Admins manage driver accounts.)
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildReadOnlyField(String title, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: Row(
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.5), size: 24),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                  color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Theme.of(context).colorScheme.onSurface),
                ),
              ],
            ),
          ),
          Icon(LucideIcons.lock, size: 16, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.3)),
        ],
      ),
    );
  }
}

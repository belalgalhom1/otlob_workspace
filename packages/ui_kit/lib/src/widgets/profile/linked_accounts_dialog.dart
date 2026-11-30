import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../theme/app_colors.dart';
import '../dialogs/app_dialog.dart';
import 'set_password_dialog.dart';

/// Presentation-only dialog for managing linked social sign-in providers
/// (Google / Apple) and password fallback status from a user's profile.
class LinkedAccountsDialog extends StatefulWidget {
  final List<String> initialLinkedProviders;
  final bool initialHasPassword;
  final String? userEmail;
  final Future<void> Function(String provider) onLinkProvider;
  final Future<void> Function(String provider) onUnlinkProvider;
  final Future<void> Function(String newPassword)? onSetPassword;
  final String Function(BuildContext context, Object error)? errorFormatter;
  final bool supportsAppleLink;

  const LinkedAccountsDialog({
    super.key,
    required this.initialLinkedProviders,
    required this.initialHasPassword,
    this.userEmail,
    required this.onLinkProvider,
    required this.onUnlinkProvider,
    this.onSetPassword,
    this.errorFormatter,
    this.supportsAppleLink = false,
  });

  @override
  State<LinkedAccountsDialog> createState() => _LinkedAccountsDialogState();
}

class _LinkedAccountsDialogState extends State<LinkedAccountsDialog> {
  late Set<String> _linkedProviders;
  late bool _hasPassword;
  String? _busyProvider;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _linkedProviders = widget.initialLinkedProviders
        .map((p) => p.trim().toUpperCase())
        .where((p) => p.isNotEmpty)
        .toSet();
    _hasPassword = widget.initialHasPassword;
  }

  bool get _hasUsableEmail => (widget.userEmail?.trim().isNotEmpty ?? false);

  bool _isLastSignInMethod(String provider) {
    if (!_linkedProviders.contains(provider)) return false;
    final hasPasswordFallback = _hasPassword && _hasUsableEmail;
    return _linkedProviders.length <= 1 && !hasPasswordFallback;
  }

  String _formatError(BuildContext context, Object error, bool isAr) {
    if (widget.errorFormatter != null) {
      return widget.errorFormatter!(context, error);
    }
    final raw = error.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty ||
        raw.startsWith('DioException') ||
        RegExp(r'^[a-z0-9_]+([.\-][a-z0-9_]+)+$').hasMatch(raw)) {
      return isAr
          ? 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.'
          : 'An unexpected error occurred. Please try again.';
    }
    return raw;
  }

  Future<void> _handleLink(String provider) async {
    if (_busyProvider != null) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    setState(() {
      _busyProvider = provider;
      _errorMessage = null;
      _successMessage = null;
    });
    try {
      await widget.onLinkProvider(provider);
      if (!mounted) return;
      final label = _providerDisplayName(provider);
      setState(() {
        _linkedProviders = {..._linkedProviders, provider};
        _busyProvider = null;
        _successMessage = isAr
            ? 'تم ربط حساب $label بنجاح.'
            : '$label account linked successfully.';
      });
    } catch (e) {
      if (!mounted) return;
      final raw = e.toString();
      // Quietly reset if the user simply cancelled the Google account chooser.
      if (raw.contains('google.sign_in.no_token')) {
        setState(() => _busyProvider = null);
        return;
      }
      setState(() {
        _busyProvider = null;
        _errorMessage = _formatError(context, e, isAr);
      });
    }
  }

  Future<void> _handleUnlink(String provider) async {
    if (_busyProvider != null) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final label = _providerDisplayName(provider);

    final confirmed = await AppConfirmDialog.show(
      context,
      title: isAr ? 'إلغاء ربط حساب $label' : 'Unlink $label Account',
      message: isAr
          ? 'هل أنت متأكد من رغبتك في إلغاء ربط حساب $label من حسابك؟ لن تتمكن من تسجيل الدخول عبر $label حتى تقوم بربطه مجدداً.'
          : 'Are you sure you want to unlink your $label account? You will no longer be able to sign in with $label until you link it again.',
      confirmLabel: isAr ? 'إلغاء الربط' : 'Unlink',
      cancelLabel: isAr ? 'إلغاء' : 'Cancel',
      icon: LucideIcons.unlink,
      confirmIcon: LucideIcons.unlink,
      isDestructive: true,
    );

    if (confirmed != true || !mounted) return;

    setState(() {
      _busyProvider = provider;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      await widget.onUnlinkProvider(provider);
      if (!mounted) return;
      setState(() {
        _linkedProviders = {..._linkedProviders}..remove(provider);
        _busyProvider = null;
        _successMessage = isAr
            ? 'تم إلغاء ربط حساب $label بنجاح.'
            : '$label account unlinked successfully.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busyProvider = null;
        _errorMessage = _formatError(context, e, isAr);
      });
    }
  }

  Future<void> _handleSetPassword() async {
    if (widget.onSetPassword == null || _busyProvider != null) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => SetPasswordDialog(
        errorFormatter: widget.errorFormatter,
        onSubmit: widget.onSetPassword!,
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _hasPassword = true;
        _errorMessage = null;
        _successMessage = isAr
            ? 'تم تعيين كلمة المرور بنجاح. يمكنك الآن إلغاء ربط حسابات التواصل عند الحاجة.'
            : 'Password set successfully. You can now safely unlink your social accounts.';
      });
    }
  }

  String _providerDisplayName(String provider) {
    switch (provider.toUpperCase()) {
      case 'GOOGLE':
        return 'Google';
      case 'APPLE':
        return 'Apple';
      default:
        return provider;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final googleLinked = _linkedProviders.contains('GOOGLE');
    final appleLinked = _linkedProviders.contains('APPLE');
    final needsPasswordWarning =
        !_hasPassword && _linkedProviders.length == 1;

    return AppDialog(
      maxWidth: 460,
      canPop: _busyProvider == null,
      header: AppDialogHeader(
        icon: LucideIcons.link2,
        title: isAr ? 'الحسابات المرتبطة' : 'Linked Accounts',
        subtitle: isAr
            ? 'إدارة طرق تسجيل الدخول المرتبطة بحسابك'
            : 'Manage sign-in methods connected to your account',
        isCloseDisabled: _busyProvider != null,
        onClose: () => Navigator.of(context).pop(),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_errorMessage != null) ...[
            AppDialogErrorBanner(message: _errorMessage!),
            const SizedBox(height: 14),
          ],
          if (_successMessage != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.success.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 1),
                    child: Icon(
                      LucideIcons.circleCheck,
                      size: 16,
                      color: AppColors.success,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _successMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.success,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Google Provider Row
          _buildProviderCard(
            context: context,
            provider: 'GOOGLE',
            title: 'Google',
            iconWidget: _buildGoogleBadge(context),
            isLinked: googleLinked,
            isBusy: _busyProvider == 'GOOGLE',
            canLink: true,
            isAr: isAr,
          ),
          const SizedBox(height: 10),

          // Apple Provider Row (unlinkable if linked, linkable if supported)
          _buildProviderCard(
            context: context,
            provider: 'APPLE',
            title: 'Apple',
            iconWidget: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.apple,
                size: 22,
                color: theme.colorScheme.onSurface,
              ),
            ),
            isLinked: appleLinked,
            isBusy: _busyProvider == 'APPLE',
            canLink: widget.supportsAppleLink,
            isAr: isAr,
          ),

          if (needsPasswordWarning) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warning.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.warning.withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(
                          LucideIcons.shieldAlert,
                          size: 16,
                          color: AppColors.warning,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isAr
                              ? 'لا يمكن إلغاء ربط وسيلة تسجيل الدخول الوحيدة قبل تعيين كلمة مرور لحسابك.'
                              : 'Set a password before unlinking your only connected sign-in method.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface,
                            fontWeight: FontWeight.w500,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (widget.onSetPassword != null) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: OutlinedButton.icon(
                        onPressed:
                            _busyProvider == null ? _handleSetPassword : null,
                        icon: const Icon(LucideIcons.keyRound, size: 15),
                        label: Text(
                          isAr ? 'تعيين كلمة مرور' : 'Set Password',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
      footer: AppDialogFooter(
        cancelLabel: isAr ? 'إغلاق' : 'Close',
        onCancel: _busyProvider == null
            ? () => Navigator.of(context).pop()
            : () {},
      ),
    );
  }

  Widget _buildGoogleBadge(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.10) : const Color(0xFFF3F4F6),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: const Text(
        'G',
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w900,
          color: Color(0xFF4285F4),
          height: 1.0,
        ),
      ),
    );
  }

  Widget _buildProviderCard({
    required BuildContext context,
    required String provider,
    required String title,
    required Widget iconWidget,
    required bool isLinked,
    required bool isBusy,
    required bool canLink,
    required bool isAr,
  }) {
    final theme = Theme.of(context);
    final isLastMethod = _isLastSignInMethod(provider);
    final statusColor = isLinked
        ? AppColors.success
        : theme.colorScheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppDialogStyles.subtleSurfaceColor(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isLinked
              ? AppColors.success.withValues(alpha: 0.35)
              : AppDialogStyles.borderColor(context),
        ),
      ),
      child: Row(
        children: [
          iconWidget,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        isLinked
                            ? (isAr ? 'مرتبط' : 'Connected')
                            : (isAr ? 'غير مرتبط' : 'Not linked'),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (isBusy)
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (isLinked)
            OutlinedButton(
              key: ValueKey('unlink_${provider.toLowerCase()}_btn'),
              onPressed: _busyProvider != null
                  ? null
                  : () => _handleUnlink(provider),
              style: OutlinedButton.styleFrom(
                foregroundColor: isLastMethod
                    ? theme.colorScheme.onSurfaceVariant
                    : AppColors.error,
                side: BorderSide(
                  color: (isLastMethod
                          ? theme.colorScheme.outline
                          : AppColors.error)
                      .withValues(alpha: 0.55),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                isAr ? 'إلغاء الربط' : 'Unlink',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else if (canLink)
            FilledButton(
              key: ValueKey('link_${provider.toLowerCase()}_btn'),
              onPressed: _busyProvider != null
                  ? null
                  : () => _handleLink(provider),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                visualDensity: VisualDensity.compact,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                isAr ? 'ربط' : 'Link',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                isAr ? 'قريباً' : 'Soon',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

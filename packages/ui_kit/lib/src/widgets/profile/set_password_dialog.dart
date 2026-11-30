import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../dialogs/app_dialog.dart';

/// Dialog allowing social-only accounts (users without a password yet) to set
/// an initial password so they can sign in with email + password or safely
/// unlink their social provider.
class SetPasswordDialog extends StatefulWidget {
  final Future<void> Function(String newPassword) onSubmit;
  final String Function(BuildContext context, Object error)? errorFormatter;
  final String? title;
  final String? subtitle;
  final String? newPasswordLabel;
  final String? confirmPasswordLabel;
  final String? cancelText;
  final String? confirmText;

  const SetPasswordDialog({
    super.key,
    required this.onSubmit,
    this.errorFormatter,
    this.title,
    this.subtitle,
    this.newPasswordLabel,
    this.confirmPasswordLabel,
    this.cancelText,
    this.confirmText,
  });

  @override
  State<SetPasswordDialog> createState() => _SetPasswordDialogState();
}

class _SetPasswordDialogState extends State<SetPasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await widget.onSubmit(_newPasswordController.text);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        final formatted = widget.errorFormatter != null
            ? widget.errorFormatter!(context, e)
            : _fallbackError(e, isAr);
        setState(() {
          _errorMessage = formatted;
          _isLoading = false;
        });
      }
    }
  }

  static String _fallbackError(Object e, bool isAr) {
    final raw = e.toString().replaceFirst('Exception: ', '').trim();
    final isTechnical = raw.isEmpty ||
        raw.startsWith('DioException') ||
        raw.startsWith('SocketException') ||
        raw.startsWith('ClientException') ||
        raw.startsWith('FormatException') ||
        raw.startsWith('StateError') ||
        RegExp(r'^[a-z0-9_]+([.\-][a-z0-9_]+)+$').hasMatch(raw);
    if (isTechnical) {
      return isAr
          ? 'حدث خطأ غير متوقع. يرجى المحاولة مرة أخرى.'
          : 'An unexpected error occurred. Please try again.';
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final newLabel =
        widget.newPasswordLabel ?? (isAr ? 'كلمة المرور الجديدة' : 'New Password');
    final confirmLabel = widget.confirmPasswordLabel ??
        (isAr ? 'تأكيد كلمة المرور الجديدة' : 'Confirm New Password');

    return AppDialog(
      maxWidth: 440,
      canPop: !_isLoading,
      header: AppDialogHeader(
        icon: LucideIcons.keyRound,
        title: widget.title ?? (isAr ? 'تعيين كلمة مرور' : 'Set Password'),
        subtitle: widget.subtitle ??
            (isAr
                ? 'قم بتعيين كلمة مرور لتتمكن من تسجيل الدخول بالبريد الإلكتروني أو إلغاء ربط حسابات التواصل.'
                : 'Set a password to sign in with email or unlink your social accounts.'),
        isCloseDisabled: _isLoading,
        onClose: () => Navigator.of(context).pop(false),
      ),
      body: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_errorMessage != null) ...[
              AppDialogErrorBanner(message: _errorMessage!),
              const SizedBox(height: 16),
            ],
            AppFieldLabel(label: newLabel, isRequired: true),
            TextFormField(
              controller: _newPasswordController,
              obscureText: _obscureNew,
              enabled: !_isLoading,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.next,
              decoration: AppDialogStyles.inputDecoration(
                context,
                hintText: newLabel,
                icon: LucideIcons.lockKeyhole,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureNew ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () => setState(() => _obscureNew = !_obscureNew),
                ),
              ),
              validator: (val) {
                if (val == null || val.isEmpty) {
                  return isAr ? 'هذا الحقل مطلوب' : 'This field is required';
                }
                if (val.length < 8) {
                  return isAr
                      ? 'يجب أن تتكون كلمة المرور من 8 أحرف على الأقل'
                      : 'Password must be at least 8 characters';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            AppFieldLabel(label: confirmLabel, isRequired: true),
            TextFormField(
              controller: _confirmPasswordController,
              obscureText: _obscureConfirm,
              enabled: !_isLoading,
              textDirection: TextDirection.ltr,
              textInputAction: TextInputAction.done,
              onFieldSubmitted: (_) => _isLoading ? null : _handleSubmit(),
              decoration: AppDialogStyles.inputDecoration(
                context,
                hintText: confirmLabel,
                icon: LucideIcons.shieldCheck,
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscureConfirm ? LucideIcons.eyeOff : LucideIcons.eye,
                    size: 18,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                ),
              ),
              validator: (val) {
                if (val == null || val.isEmpty) {
                  return isAr ? 'هذا الحقل مطلوب' : 'This field is required';
                }
                if (val != _newPasswordController.text) {
                  return isAr
                      ? 'كلمتا المرور غير متطابقتين'
                      : 'Passwords do not match';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      footer: AppDialogFooter(
        cancelLabel: widget.cancelText ?? (isAr ? 'إلغاء' : 'Cancel'),
        onCancel: () => Navigator.of(context).pop(false),
        confirmLabel:
            widget.confirmText ?? (isAr ? 'حفظ كلمة المرور' : 'Save Password'),
        confirmIcon: LucideIcons.check,
        isLoading: _isLoading,
        onConfirm: _isLoading ? null : _handleSubmit,
      ),
    );
  }
}

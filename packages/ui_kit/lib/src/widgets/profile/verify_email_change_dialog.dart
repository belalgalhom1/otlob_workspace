import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../dialogs/app_dialog.dart';
import '../otp_input.dart';

/// Reusable, presentation-only 6-digit OTP verification dialog for confirming
/// an email address change.
///
/// Displays the destination email, a 6-digit LTR OTP field, inline error
/// feedback, and a 60-second resend countdown.
class VerifyEmailChangeDialog extends StatefulWidget {
  final String newEmail;
  final Future<void> Function(String code) onVerify;
  final Future<void> Function() onResend;
  final String Function(BuildContext context, Object error)? errorFormatter;

  const VerifyEmailChangeDialog({
    super.key,
    required this.newEmail,
    required this.onVerify,
    required this.onResend,
    this.errorFormatter,
  });

  @override
  State<VerifyEmailChangeDialog> createState() =>
      _VerifyEmailChangeDialogState();
}

class _VerifyEmailChangeDialogState extends State<VerifyEmailChangeDialog> {
  String _code = '';
  bool _isVerifying = false;
  bool _isResending = false;
  String? _errorMessage;
  String? _infoMessage;
  int _resendCountdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startResendTimer();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    _timer?.cancel();
    _resendCountdown = 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCountdown <= 1) {
        setState(() => _resendCountdown = 0);
        timer.cancel();
      } else {
        setState(() => _resendCountdown--);
      }
    });
  }

  String _formatError(Object e, bool isAr) {
    if (widget.errorFormatter != null) {
      return widget.errorFormatter!(context, e);
    }
    final raw = e.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty) {
      return isAr
          ? 'رمز التحقق غير صحيح أو منتهي الصلاحية.'
          : 'Invalid or expired verification code.';
    }
    return raw;
  }

  Future<void> _handleVerify() async {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final trimmed = _code.trim();
    if (trimmed.length != 6) {
      setState(() {
        _errorMessage = isAr
            ? 'يرجى إدخال رمز التحقق المكوّن من 6 أرقام.'
            : 'Please enter the 6-digit verification code.';
      });
      return;
    }

    setState(() {
      _isVerifying = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await widget.onVerify(trimmed);
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isVerifying = false;
          _errorMessage = _formatError(e, isAr);
        });
      }
    }
  }

  Future<void> _handleResend() async {
    if (_resendCountdown > 0 || _isResending || _isVerifying) return;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';

    setState(() {
      _isResending = true;
      _errorMessage = null;
      _infoMessage = null;
    });

    try {
      await widget.onResend();
      if (mounted) {
        setState(() {
          _isResending = false;
          _infoMessage = isAr
              ? 'تم إرسال رمز تحقق جديد إلى بريدك الإلكتروني.'
              : 'A new verification code has been sent to your email.';
        });
        _startResendTimer();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isResending = false;
          _errorMessage = _formatError(e, isAr);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final busy = _isVerifying || _isResending;

    return AppDialog(
      maxWidth: 460,
      canPop: !busy,
      header: AppDialogHeader(
        icon: LucideIcons.mailCheck,
        title: isAr ? 'تأكيد البريد الإلكتروني الجديد' : 'Verify New Email',
        subtitle: isAr
            ? 'تم إرسال رمز تحقق مكوّن من 6 أرقام تلقائياً إلى:'
            : 'A 6-digit verification code was automatically sent to:',
        isCloseDisabled: busy,
        onClose: () => Navigator.of(context).pop(false),
      ),
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(
                alpha: isDark ? 0.14 : 0.08,
              ),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  LucideIcons.mail,
                  size: 16,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      widget.newEmail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_errorMessage != null && _errorMessage!.trim().isNotEmpty) ...[
            const SizedBox(height: 14),
            AppDialogErrorBanner(message: _errorMessage!),
          ],
          if (_infoMessage != null && _infoMessage!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFF16A34A).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.30),
                ),
              ),
              child: Text(
                _infoMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFF16A34A),
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          const SizedBox(height: 18),
          Text(
            isAr ? 'أدخل رمز التحقق (6 أرقام)' : 'Enter 6-digit verification code',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.85)
                  : const Color(0xFF374151),
            ),
          ),
          const SizedBox(height: 12),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: OtpInputWidget(
                  key: const ValueKey('verify_email_change_otp_input'),
                  length: 6,
                  autofocus: true,
                  hasError: _errorMessage != null,
                  onChanged: (val) {
                    setState(() {
                      _code = val;
                      if (_errorMessage != null) _errorMessage = null;
                    });
                  },
                  onCompleted: (val) {
                    _code = val;
                    if (!_isVerifying) {
                      _handleVerify();
                    }
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton.icon(
              key: const ValueKey('verify_email_change_resend_btn'),
              onPressed: (_resendCountdown > 0 || busy) ? null : _handleResend,
              icon: _isResending
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(LucideIcons.refreshCw, size: 15),
              label: Text(
                _resendCountdown > 0
                    ? (isAr
                        ? 'إعادة إرسال الرمز بعد $_resendCountdown ثانية'
                        : 'Resend code in ${_resendCountdown}s')
                    : (isAr ? 'إعادة إرسال الرمز' : 'Resend Code'),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
      footer: AppDialogFooter(
        cancelLabel: isAr ? 'إلغاء' : 'Cancel',
        onCancel: () => Navigator.of(context).pop(false),
        confirmLabel: isAr ? 'تأكيد وتحديث البريد' : 'Verify & Update',
        confirmIcon: LucideIcons.check,
        isLoading: _isVerifying,
        loadingLabel: isAr ? 'جارٍ التحقق...' : 'Verifying...',
        onConfirm: _handleVerify,
      ),
    );
  }
}

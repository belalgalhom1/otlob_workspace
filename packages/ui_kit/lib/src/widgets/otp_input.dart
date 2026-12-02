import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';
import '../theme/app_radius.dart';

class OtpInputWidget extends StatelessWidget {
  final int length;
  final ValueChanged<String>? onCompleted;
  final ValueChanged<String>? onChanged;
  final bool obscureText;
  final bool hasError;
  final bool autofocus;

  const OtpInputWidget({
    super.key,
    this.length = 6,
    this.onCompleted,
    this.onChanged,
    this.obscureText = false,
    this.hasError = false,
    this.autofocus = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final errorColor = theme.colorScheme.error;

    final defaultFill = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFF3F4F6);
    final defaultBorderColor = hasError
        ? errorColor
        : (isDark
            ? Colors.white.withValues(alpha: 0.26)
            : Colors.black.withValues(alpha: 0.18));

    final defaultPinTheme = PinTheme(
      width: 48,
      height: 54,
      textStyle: theme.textTheme.titleLarge?.copyWith(
        color: isDark ? Colors.white : theme.colorScheme.onSurface,
        fontWeight: FontWeight.w700,
        fontSize: 20,
      ),
      decoration: BoxDecoration(
        color: hasError
            ? errorColor.withValues(alpha: isDark ? 0.14 : 0.08)
            : defaultFill,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: defaultBorderColor,
          width: hasError ? 1.6 : 1.3,
        ),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyWith(
      decoration: defaultPinTheme.decoration?.copyWith(
        color: isDark
            ? primary.withValues(alpha: 0.14)
            : Colors.white,
        border: Border.all(
          color: hasError ? errorColor : primary,
          width: 2,
        ),
      ),
    );

    final submittedPinTheme = defaultPinTheme.copyWith(
      decoration: defaultPinTheme.decoration?.copyWith(
        color: isDark
            ? Colors.white.withValues(alpha: 0.13)
            : primary.withValues(alpha: 0.08),
        border: Border.all(
          color: hasError ? errorColor : primary.withValues(alpha: 0.60),
          width: 1.5,
        ),
      ),
    );

    return Pinput(
      length: length,
      autofocus: autofocus,
      defaultPinTheme: defaultPinTheme,
      focusedPinTheme: focusedPinTheme,
      submittedPinTheme: submittedPinTheme,
      separatorBuilder: (_) => const SizedBox(width: 8),
      obscureText: obscureText,
      onCompleted: onCompleted,
      onChanged: onChanged,
      showCursor: true,
      cursor: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            width: 20,
            height: 2.2,
            decoration: BoxDecoration(
              color: primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

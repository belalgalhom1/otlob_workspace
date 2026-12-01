import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ui_kit/ui_kit.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:vendor/features/auth/presentation/auth_provider.dart';
import 'package:vendor/generated/l10n/app_localizations.dart';
import 'package:core/core.dart';
import 'package:vendor/core/utils/error_utils.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _onAppleSignInPressed(BuildContext context, AppLocalizations l10n) {
    // UI-only placeholder until Sign in with Apple authentication is enabled.
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(l10n.appleSignInComingSoon)),
      );
  }

  Future<void> _showActivateStaffDialog(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final isAr = Localizations.localeOf(context).languageCode == 'ar';
    final emailController = TextEditingController(
      text: _emailController.text.trim(),
    );
    final codeController = TextEditingController();
    final nameController = TextEditingController();
    final passwordController = TextEditingController();
    final confirmPasswordController = TextEditingController();

    int step = 0; // 0 = enter email, 1 = verify OTP & set name/password
    bool isSubmitting = false;
    bool isResending = false;
    bool obscurePassword = true;
    bool obscureConfirmPassword = true;
    String? errorMessage;
    String? infoMessage;

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final theme = Theme.of(ctx);
          final isStepTwo = step == 1;

          return AppDialog(
            maxWidth: 460,
            canPop: !isSubmitting && !isResending,
            header: AppDialogHeader(
              icon: isStepTwo ? LucideIcons.shieldCheck : LucideIcons.mailCheck,
              title: isAr ? 'تفعيل حساب موظف' : 'Activate Team Account',
              subtitle: isStepTwo
                  ? (isAr
                      ? 'أدخل رمز التحقق وأكمل بيانات حسابك'
                      : 'Enter your verification code and set your password')
                  : (isAr
                      ? 'للموظفين المضافين عبر مالك أو مدير المتجر'
                      : 'For staff added by a store owner or manager'),
              isCloseDisabled: isSubmitting || isResending,
              onClose: () => Navigator.pop(dialogCtx),
            ),
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isStepTwo) ...[
                  AppDialogSectionCard(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          LucideIcons.info,
                          size: 16,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            isAr
                                ? 'أدخل البريد الإلكتروني الذي أضافه مالك أو مدير المتجر لنرسل لك رمز التحقق.'
                                : 'Enter the email address added by your store owner or manager to receive a verification code.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  AppFieldLabel(
                    label: l10n.emailAddress,
                    isRequired: true,
                  ),
                  TextField(
                    key: const ValueKey('activate_staff_email'),
                    controller: emailController,
                    enabled: !isSubmitting,
                    autofocus: true,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.emailAddress,
                    decoration: AppDialogStyles.inputDecoration(
                      ctx,
                      hintText: l10n.emailHint,
                      icon: LucideIcons.mail,
                    ),
                  ),
                ] else ...[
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
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            emailController.text.trim().toLowerCase(),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        TextButton(
                          onPressed: (isSubmitting || isResending)
                              ? null
                              : () {
                                  setDialogState(() {
                                    step = 0;
                                    errorMessage = null;
                                    infoMessage = null;
                                  });
                                },
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: Text(isAr ? 'تغيير' : 'Change'),
                        ),
                      ],
                    ),
                  ),
                  if (infoMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            LucideIcons.checkCircle2,
                            size: 16,
                            color: AppColors.success,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              infoMessage!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.success,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: AppFieldLabel(
                          label: isAr ? 'رمز التحقق' : 'Verification Code',
                          isRequired: true,
                        ),
                      ),
                      TextButton(
                        onPressed: (isSubmitting || isResending)
                            ? null
                            : () async {
                                setDialogState(() {
                                  isResending = true;
                                  errorMessage = null;
                                });
                                try {
                                  await ref
                                      .read(authProvider.notifier)
                                      .requestVendorMemberActivation(
                                        emailController.text.trim(),
                                      );
                                  if (dialogCtx.mounted) {
                                    setDialogState(() {
                                      isResending = false;
                                      infoMessage = isAr
                                          ? 'تم إعادة إرسال رمز التحقق إلى بريدك الإلكتروني.'
                                          : 'A new verification code has been sent to your email.';
                                    });
                                  }
                                } catch (e) {
                                  if (dialogCtx.mounted) {
                                    setDialogState(() {
                                      isResending = false;
                                      errorMessage =
                                          ErrorUtils.translate(context, e);
                                    });
                                  }
                                }
                              },
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                        ),
                        child: Text(
                          isResending
                              ? (isAr ? 'جاري الإرسال...' : 'Sending...')
                              : (isAr ? 'إعادة إرسال الرمز' : 'Resend Code'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    key: const ValueKey('activate_staff_code'),
                    controller: codeController,
                    enabled: !isSubmitting,
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.number,
                    decoration: AppDialogStyles.inputDecoration(
                      ctx,
                      hintText: '123456',
                      icon: LucideIcons.keyRound,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppFieldLabel(
                    label: isAr ? 'الاسم الكامل' : 'Full Name',
                    isRequired: true,
                  ),
                  TextField(
                    key: const ValueKey('activate_staff_name'),
                    controller: nameController,
                    enabled: !isSubmitting,
                    textInputAction: TextInputAction.next,
                    decoration: AppDialogStyles.inputDecoration(
                      ctx,
                      hintText: isAr ? 'أدخل اسمك الكامل' : 'Enter your full name',
                      icon: LucideIcons.user,
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppFieldLabel(
                    label: l10n.password,
                    isRequired: true,
                  ),
                  TextField(
                    key: const ValueKey('activate_staff_password'),
                    controller: passwordController,
                    enabled: !isSubmitting,
                    obscureText: obscurePassword,
                    textInputAction: TextInputAction.next,
                    decoration: AppDialogStyles.inputDecoration(
                      ctx,
                      hintText: '********',
                      icon: LucideIcons.lock,
                    ).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscurePassword
                              ? LucideIcons.eye
                              : LucideIcons.eyeOff,
                          size: 18,
                        ),
                        onPressed: () => setDialogState(
                          () => obscurePassword = !obscurePassword,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  AppFieldLabel(
                    label: isAr ? 'تأكيد كلمة المرور' : 'Confirm Password',
                    isRequired: true,
                  ),
                  TextField(
                    key: const ValueKey('activate_staff_confirm_password'),
                    controller: confirmPasswordController,
                    enabled: !isSubmitting,
                    obscureText: obscureConfirmPassword,
                    decoration: AppDialogStyles.inputDecoration(
                      ctx,
                      hintText: '********',
                      icon: LucideIcons.lock,
                    ).copyWith(
                      suffixIcon: IconButton(
                        icon: Icon(
                          obscureConfirmPassword
                              ? LucideIcons.eye
                              : LucideIcons.eyeOff,
                          size: 18,
                        ),
                        onPressed: () => setDialogState(
                          () =>
                              obscureConfirmPassword = !obscureConfirmPassword,
                        ),
                      ),
                    ),
                  ),
                ],
                if (errorMessage != null) ...[
                  const SizedBox(height: 14),
                  AppDialogErrorBanner(message: errorMessage!),
                ],
              ],
            ),
            footer: AppDialogFooter(
              cancelLabel: l10n.cancel,
              onCancel: () => Navigator.pop(dialogCtx),
              confirmLabel: isStepTwo
                  ? (isAr ? 'تفعيل وتسجيل الدخول' : 'Verify & Sign In')
                  : (isAr ? 'إرسال رمز التحقق' : 'Send Code'),
              confirmIcon:
                  isStepTwo ? LucideIcons.checkCircle2 : LucideIcons.send,
              isLoading: isSubmitting,
              onConfirm: () async {
                final email = emailController.text.trim().toLowerCase();
                if (!isStepTwo) {
                  if (email.isEmpty ||
                      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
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
                        .read(authProvider.notifier)
                        .requestVendorMemberActivation(email);
                    if (dialogCtx.mounted) {
                      setDialogState(() {
                        isSubmitting = false;
                        step = 1;
                        infoMessage = isAr
                            ? 'تم إرسال رمز التحقق إلى بريدك الإلكتروني.'
                            : 'Verification code sent to your email.';
                      });
                    }
                  } catch (e) {
                    if (dialogCtx.mounted) {
                      setDialogState(() {
                        isSubmitting = false;
                        errorMessage = ErrorUtils.translate(context, e);
                      });
                    }
                  }
                  return;
                }

                final code = codeController.text.trim();
                final name = nameController.text.trim();
                final password = passwordController.text;
                final confirmPassword = confirmPasswordController.text;

                if (code.isEmpty) {
                  setDialogState(() {
                    errorMessage = isAr
                        ? 'يرجى إدخال رمز التحقق'
                        : 'Please enter the verification code';
                  });
                  return;
                }
                if (name.isEmpty) {
                  setDialogState(() {
                    errorMessage = isAr
                        ? 'يرجى إدخال الاسم الكامل'
                        : 'Please enter your full name';
                  });
                  return;
                }
                if (password.length < 6) {
                  setDialogState(() {
                    errorMessage = isAr
                        ? 'يجب أن تتكون كلمة المرور من 6 أحرف على الأقل'
                        : 'Password must be at least 6 characters';
                  });
                  return;
                }
                if (password != confirmPassword) {
                  setDialogState(() {
                    errorMessage = isAr
                        ? 'كلمتا المرور غير متطابقتين'
                        : 'Passwords do not match';
                  });
                  return;
                }

                setDialogState(() {
                  isSubmitting = true;
                  errorMessage = null;
                });
                try {
                  await ref
                      .read(authProvider.notifier)
                      .completeVendorMemberActivation(
                        email: email,
                        code: code,
                        name: name,
                        password: password,
                      );
                  if (dialogCtx.mounted) {
                    Navigator.pop(dialogCtx);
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
        emailController.dispose();
        codeController.dispose();
        nameController.dispose();
        passwordController.dispose();
        confirmPasswordController.dispose();
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    ref.listen<AsyncValue<bool>>(authProvider, (previous, state) {
      if (!state.isLoading && state.hasValue && state.value == true) {
        if (context.mounted) {
          context.go(ref.read(vendorPostAuthRouteProvider));
        }
      } else if (state.hasError && state.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ErrorUtils.translate(context, state.error),
            ),
            backgroundColor: AppColors.error,
          ),
        );
      }
    });

    final isDark = Theme.of(context).brightness == Brightness.dark;
    const signTopOffset = 4.0;
    final topClearance = OtlobLoginWelcomeOverlay.recommendedTopClearance(
      context,
      signTopOffset: signTopOffset,
      gap: 18.0,
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 16.0),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildThemeToggle(context),
                const SizedBox(width: 8),
                _buildLanguageToggle(context),
              ],
            ),
          ),
        ],
      ),
      body: OtlobLoginWelcomeOverlay(
        signTopOffset: signTopOffset,
        child: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(24.0, topClearance, 24.0, 24.0),
            child: Center(
              child: Container(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: OtlobBrandHeroLogo(
                        child: Image.asset(
                          isDark
                              ? 'assets/logo_dark.png'
                              : 'assets/logo_without_background.png',
                          height: 140,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Center(
                      child: Text(
                        'Otlob Admin',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 28),

                    Text(
                      l10n.emailAddress,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: InputDecoration(
                        hintText: l10n.emailHint,
                        prefixIcon: const Icon(LucideIcons.mail, size: 20),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      l10n.password,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      decoration: InputDecoration(
                        hintText: '********',
                        prefixIcon: const Icon(LucideIcons.lock, size: 20),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? LucideIcons.eye
                                : LucideIcons.eyeOff,
                            size: 20,
                          ),
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Consumer(
                      builder: (context, ref, child) {
                        final state = ref.watch(authProvider);
                        return SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: ElevatedButton(
                            onPressed: state.isLoading
                                ? null
                                : () {
                                    ref.read(authProvider.notifier).login(
                                          _emailController.text
                                              .trim()
                                              .toLowerCase(),
                                          _passwordController.text,
                                        );
                                  },
                            child: state.isLoading
                                ? CircularProgressIndicator(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface,
                                  )
                                : Text(l10n.signIn),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            l10n.or,
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurface
                                  .withValues(alpha: 0.5),
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Consumer(
                      builder: (context, ref, child) {
                        final state = ref.watch(authProvider);
                        final isAr =
                            Localizations.localeOf(context).languageCode ==
                                'ar';
                        final theme = Theme.of(context);
                        return Column(
                          children: [
                            SocialAuthButton(
                              height: 56,
                              label: l10n.continueWithGoogle,
                              onPressed: state.isLoading
                                  ? null
                                  : () => ref
                                      .read(authProvider.notifier)
                                      .loginWithGoogle(),
                              icon: const Text(
                                'G',
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  color: Color(0xFF4285F4),
                                  height: 1.0,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SocialAuthButton(
                              height: 56,
                              label: l10n.continueWithApple,
                              onPressed: state.isLoading
                                  ? null
                                  : () => _onAppleSignInPressed(context, l10n),
                              icon: Icon(
                                Icons.apple,
                                size: 24,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 18),
                            Material(
                              color: Colors.transparent,
                              child: InkWell(
                                key: const ValueKey(
                                  'open_activate_staff_dialog',
                                ),
                                onTap: state.isLoading
                                    ? null
                                    : () => _showActivateStaffDialog(context),
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primary
                                        .withValues(alpha: isDark ? 0.12 : 0.06),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.primary
                                          .withValues(alpha: 0.25),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: AppColors.primary
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: const Icon(
                                          LucideIcons.userCheck,
                                          size: 18,
                                          color: AppColors.primary,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              isAr
                                                  ? 'موظف جديد؟ فعّل حسابك'
                                                  : 'New team member? Activate account',
                                              style: theme.textTheme.bodyMedium
                                                  ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    theme.colorScheme.onSurface,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              isAr
                                                  ? 'استلم رمز التحقق على بريدك المسجل لدى المتجر'
                                                  : 'Verify the email added by your store',
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        isAr
                                            ? LucideIcons.chevronLeft
                                            : LucideIcons.chevronRight,
                                        size: 18,
                                        color: AppColors.primary,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildThemeToggle(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return Material(
          color: Colors.transparent,
          child: InkWell(
          onTap: () => ref.read(themeProvider.notifier).toggleTheme(),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.1),
              ),
            ),
            child: Icon(
              isDark ? LucideIcons.sun : LucideIcons.moon,
              size: 16,
              color: Colors.amber,
            ),
          ),
        ));
      },
    );
  }

  Widget _buildLanguageToggle(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final locale = ref.watch(localeProvider);
        final isArabic = locale.languageCode == 'ar';
        return Material(
          color: Colors.transparent,
          child: InkWell(
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            ref.read(localeProvider.notifier).toggleLanguage();
          },
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  LucideIcons.languages,
                  size: 16,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  isArabic ? 'EN' : 'AR',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ));
      },
    );
  }
}


import 'dart:async';
import '../../../../core/router/route_paths.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:core/core.dart' show pushNotificationServiceProvider;
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:data/providers.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart' hide AppColors;

import '../../../../core/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import 'package:otlob_customer/core/utils/error_utils.dart';
import '../../../../core/providers/app_settings_provider.dart';
import '../../../../core/services/navigation_service.dart';
import '../../../../core/services/token_service.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../providers/profile_controller.dart';
import '../providers/coin_history_provider.dart';
import '../../../home/presentation/providers/favorites_provider.dart';
import '../../../../core/widgets/floating_cart_overlay.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _isLoggingOut = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref.read(profileProvider.notifier).refreshProfile();
      }
    });
  }

  void _navigateToLoginAfterLogout({
    required bool hasSeenOnboarding,
    required NavigationService navService,
  }) {
    if (mounted) {
      context.go(RoutePaths.login);
      return;
    }
    if (hasSeenOnboarding) {
      navService.go(RoutePaths.login);
    }
  }

  Future<void> _handleLogout(AppStrings s) async {
    if (_isLoggingOut) return;
    final confirmed = await AppConfirmDialog.show(
      context,
      title: s.logout,
      message: s.logoutConfirm,
      confirmLabel: s.logout,
      cancelLabel: s.cancel,
      icon: LucideIcons.logOut,
      confirmIcon: LucideIcons.logOut,
      isDestructive: true,
    );
    if (confirmed != true || !mounted) return;

    final hasSeenOnboarding = ref.read(appSettingsProvider).hasSeenOnboarding;
    final navService = ref.read(navigationServiceProvider);
    setState(() => _isLoggingOut = true);
    try {
      await ref.read(authControllerProvider.notifier).logout();
      _navigateToLoginAfterLogout(
        hasSeenOnboarding: hasSeenOnboarding,
        navService: navService,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoggingOut = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final profileState = ref.watch(profileProvider);
    final settingsState = ref.watch(appSettingsProvider);
    final notificationSettings = ref.watch(sharedNotificationSettingsProvider);
    final notificationSettingsDto =
        SharedNotificationSettings.asDto(notificationSettings.value);
    final pushEnabled = notificationSettingsDto?.pushEnabled ?? true;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _buildHeader(context, ref, s, profileState),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    _buildCard(
                      context: context,
                      children: [
                        _buildToggleTile(
                          context: context,
                          icon: Icons.language_rounded,
                          title: s.language,
                          subtitle: s.languageName,
                          value: settingsState.languageCode == 'ar',
                          onChanged: (val) async {
                            final langCode = val ? 'ar' : 'en';
                            await context.setLocale(Locale(langCode));
                            if (!mounted) return;
                            await ref
                                .read(appSettingsProvider.notifier)
                                .changeLanguage(langCode);
                            unawaited(
                              ref
                                  .read(pushNotificationServiceProvider)
                                  .saveUserLocale(langCode),
                            );
                          },
                        ),
                        _buildToggleTile(
                          context: context,
                          icon: Icons.notifications_active_rounded,
                          title: s.notifications,
                          subtitle: pushEnabled ? s.enabled : s.disabled,
                          value: pushEnabled,
                          onChanged: (val) async {
                            try {
                              await ref
                                  .read(sharedNotificationSettingsProvider.notifier)
                                  .updateNotificationSetting(pushEnabled: val);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(ErrorUtils.translate(context, e)),
                                    backgroundColor: AppColors.error,
                                  ),
                                );
                              }
                            }
                          },
                        ),
                        _buildToggleTile(
                          context: context,
                          icon: Icons.dark_mode_rounded,
                          title: s.darkMode,
                          subtitle:
                              (Theme.of(context).brightness == Brightness.dark)
                              ? s.on
                              : s.off,
                          value:
                              Theme.of(context).brightness == Brightness.dark,
                          onChanged: (val) => ref
                              .read(appSettingsProvider.notifier)
                              .changeTheme(
                                val ? ThemeMode.dark : ThemeMode.light,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildCard(
                      context: context,
                      children: [
                        _buildNavTile(
                          context: context,
                          icon: Icons.edit_rounded,
                          title: s.editProfile,
                          onTap: () =>
                              _showEditProfile(context, ref, s, profileState),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.lock_reset_rounded,
                          title: profileState.hasPassword
                              ? (s.isArabic ? 'تغيير كلمة المرور' : 'Change Password')
                              : (s.isArabic ? 'تعيين كلمة مرور' : 'Set Password'),
                          onTap: () => profileState.hasPassword
                              ? _showChangePassword(context, ref, s)
                              : _showSetPassword(context, ref, s),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.link_rounded,
                          title: s.isArabic ? 'الحسابات المرتبطة' : 'Linked Accounts',
                          trailing: profileState.linkedProviders.isNotEmpty
                              ? Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.success
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Text(
                                        profileState.linkedProviders
                                            .map((p) => p == 'GOOGLE'
                                                ? 'Google'
                                                : (p == 'APPLE' ? 'Apple' : p))
                                            .join(' • '),
                                        style: const TextStyle(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.grey.withValues(alpha: 0.1),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const AppAdaptiveChevron(
                                        color: Colors.grey,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                )
                              : null,
                          onTap: () => _showLinkedAccounts(
                            context,
                            ref,
                            profileState,
                          ),
                        ),
                        _buildNavTile(
                          key: const ValueKey('profile_favorites_tile'),
                          context: context,
                          icon: Icons.favorite_rounded,
                          iconColor: const Color(0xFFEF4444),
                          title: s.favorites,
                          trailing: Consumer(
                            builder: (context, ref, _) {
                              final favCount = ref.watch(
                                favoritesProvider.select((favs) => favs.length),
                              );
                              return Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (favCount > 0) ...[
                                    Container(
                                      key: const ValueKey(
                                        'profile_favorites_count_badge',
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444)
                                            .withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.favorite_rounded,
                                            color: Color(0xFFEF4444),
                                            size: 13,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '$favCount',
                                            style: const TextStyle(
                                              color: Color(0xFFEF4444),
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.grey.withValues(alpha: 0.1),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const AppAdaptiveChevron(
                                      color: Colors.grey,
                                      size: 20,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                          onTap: () => context.push(RoutePaths.favorites),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.location_on_rounded,
                          title: s.myAddresses,
                          onTap: () => context.push('/addresses'),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.stars_rounded,
                          leadingIcon: const OtlobGoldBullionIcon(size: 22),
                          title: s.isArabic ? 'عملاتي' : 'My Coins',
                          trailing: Consumer(
                            builder: (context, ref, _) {
                              final coinState = ref.watch(coinHistoryProvider);
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFFB300).withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const OtlobGoldBullionIcon(size: 16),
                                    const SizedBox(width: 5),
                                    Text(
                                      '${coinState.currentBalance}',
                                      style: const TextStyle(
                                        color: Color(0xFFFFB300),
                                        fontWeight: FontWeight.w900,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                          onTap: () => context.push('/coin-history'),
                        ),
                        _buildNavTile(
                          key: const ValueKey('profile_register_partner_tile'),
                          context: context,
                          icon: Icons.storefront_rounded,
                          iconColor: AppColors.primary,
                          title: s.isArabic ? 'سجل كشريك' : 'Register as a partner',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  s.isArabic ? 'انضم إلينا' : 'Partner',
                                  style: const TextStyle(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Colors.grey.withValues(alpha: 0.1),
                                  shape: BoxShape.circle,
                                ),
                                child: const AppAdaptiveChevron(
                                  color: Colors.grey,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                          onTap: () => context.push(RoutePaths.registerPartner),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.support_agent_rounded,
                          title: s.technicalSupport,
                          onTap: () => context.push('/support-menu'),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.description_outlined,
                          title: s.terms,
                          onTap: () => context.push(
                            RoutePaths.legalViewer,
                            extra: {'type': 'TERMS_OF_USE', 'title': s.terms},
                          ),
                        ),
                        _buildNavTile(
                          context: context,
                          icon: Icons.privacy_tip_outlined,
                          title: s.privacy,
                          onTap: () => context.push(
                            RoutePaths.legalViewer,
                            extra: {'type': 'PRIVACY_POLICY', 'title': s.privacy},
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _isLoggingOut ? null : () => _handleLogout(s),
                        icon: _isLoggingOut
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.logout_rounded,
                                color: Colors.white,
                              ),
                        label: Text(
                          s.logout,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.error,
                          disabledBackgroundColor:
                              AppColors.error.withValues(alpha: 0.7),
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: TextButton.icon(
                        onPressed: () => _showDeleteAccount(context, ref, s),
                        icon: const Icon(Icons.delete_forever_rounded, color: Colors.redAccent, size: 18),
                        label: Text(
                          s.isArabic ? 'حذف الحساب نهائياً' : 'Delete Account Permanently',
                          style: const TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    SizedBox(height: 32 + MediaQuery.paddingOf(context).bottom),
                  ]),
                ),
              ),
            ],
          ),
          const FloatingCartOverlay(),
        ],
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    ProfileState profileState,
  ) {
    final tokenAsync = ref.watch(accessTokenProvider);
    final token = tokenAsync.maybeWhen(data: (t) => t, orElse: () => null);

    String baseUrl = dotenv.env['API_URL'] ?? 'http://10.0.2.2:3000';
    if (baseUrl.endsWith('/')) {
      baseUrl = baseUrl.substring(0, baseUrl.length - 1);
    }

    final avatarUrl = profileState.avatar.isNotEmpty
        ? (profileState.avatar.startsWith('http')
              ? profileState.avatar
              : '$baseUrl${profileState.avatar.startsWith('/') ? '' : '/'}${profileState.avatar}')
        : null;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primary,
            AppColors.primaryVariant.withValues(alpha: 0.9),
          ],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(40)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          PositionedDirectional(
            end: -20,
            top: -20,
            child: IgnorePointer(
              child: Icon(
                Icons.person_pin_circle_rounded,
                size: 150,
                color: Colors.white.withValues(alpha: 0.1),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(
              top: MediaQuery.of(context).padding.top + 24,
              bottom: 40,
              left: 24,
              right: 24,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  Stack(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 4),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 15,
                            spreadRadius: 2,
                            offset: const Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Hero(
                        tag: 'profile_avatar',
                        child: CircleAvatar(
                          radius: 54,
                          backgroundColor: Colors.white24,
                          child: avatarUrl != null
                              ? ClipOval(
                                  child: CachedNetworkImage(
                                    key: ValueKey(avatarUrl),
                                    imageUrl: avatarUrl,
                                    httpHeaders: token != null
                                        ? {'Authorization': 'Bearer $token'}
                                        : null,
                                    width: 108,
                                    height: 108,
                                    fit: BoxFit.cover,
                                    placeholder: (context, url) =>
                                        const CircularProgressIndicator(
                                          color: Colors.white,
                                          strokeWidth: 2,
                                        ),
                                    errorWidget: (context, url, error) =>
                                        const Icon(
                                          Icons.person,
                                          size: 54,
                                          color: Colors.white,
                                        ),
                                  ),
                                )
                              : const Icon(
                                  Icons.person,
                                  size: 54,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 4,
                      end: 4,
                      child: GestureDetector(
                        onTap: () => _handleAvatarAction(
                          context,
                          ref,
                          s,
                          hasAvatar: avatarUrl != null,
                        ),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.1),
                                blurRadius: 4,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 20,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  profileState.name,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 26,
                    letterSpacing: AppStrings.of(context).isArabic ? null : 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    profileState.email,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            top: MediaQuery.paddingOf(context).top + 8,
            child: Material(
              type: MaterialType.transparency,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                onPressed: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go(RoutePaths.home);
                  }
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard({
    required BuildContext context,
    required List<Widget> children,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 4),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(24),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 15,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: Material(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    ),
  );

  Widget _buildToggleTile({
    required BuildContext context,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Icon(icon, color: AppColors.primary, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w800,
          fontSize: 16,
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white
              : Colors.black87,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: TextStyle(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white70
              : Colors.grey.shade600,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
      ),
      trailing: Switch.adaptive(
        value: value,
        activeTrackColor: AppColors.primary,
        onChanged: onChanged,
      ),
    );
  }

  Widget _buildNavTile({
    Key? key,
    required BuildContext context,
    required IconData icon,
    Widget? leadingIcon,
    Color? iconColor,
    required String title,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    final effectiveIconColor = iconColor ?? AppColors.primary;
    return ListTile(
      key: key,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      leading: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: effectiveIconColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
        ),
        child: leadingIcon ?? Icon(icon, color: effectiveIconColor, size: 22),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white
              : Colors.black87,
        ),
      ),
      trailing: trailing ?? Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.grey.withValues(alpha: 0.1),
          shape: BoxShape.circle,
        ),
        child: const AppAdaptiveChevron(
          color: Colors.grey,
          size: 20,
        ),
      ),
      onTap: onTap,
    );
  }



  Future<void> _showEditProfile(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
    ProfileState profileState,
  ) async {
    final pending = await showModalBottomSheet<Map<String, dynamic>?>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => _EditProfileSheet(
        profileState: profileState,
        s: s,
      ),
    );

    if (pending == null || !context.mounted) return;

    final pendingEmail = pending['pendingEmail']?.toString().trim() ?? '';
    if (pendingEmail.isEmpty) return;

    final verified = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => VerifyEmailChangeDialog(
        newEmail: pendingEmail,
        errorFormatter: ErrorUtils.translate,
        onVerify: (code) async {
          await ref
              .read(profileProvider.notifier)
              .verifyEmailChange(
                newEmail: pendingEmail,
                code: code,
              );
        },
        onResend: () async {
          await ref
              .read(profileProvider.notifier)
              .requestEmailChange(pendingEmail);
        },
      ),
    );

    if (verified == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.isArabic
                ? 'تم تأكيد وتحديث بريدك الإلكتروني بنجاح.'
                : 'Your email has been verified and updated successfully.',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _handleAvatarAction(
    BuildContext context,
    WidgetRef ref,
    AppStrings s, {
    required bool hasAvatar,
  }) async {
    final action = await AvatarActionsSheet.show(
      context,
      hasAvatar: hasAvatar,
    );
    if (action == null || !context.mounted) return;

    if (action == AvatarAction.upload) {
      try {
        await ref.read(profileProvider.notifier).pickAndUploadAvatar();
      } catch (e) {
        if (context.mounted) {
          MediaPermissionHelper.handlePickerError(e, context: context);
        }
      }
      return;
    }

    try {
      await ref.read(profileProvider.notifier).removeAvatar();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              s.isArabic
                  ? 'تمت إزالة الصورة الشخصية بنجاح'
                  : 'Profile picture removed successfully',
            ),
            backgroundColor: AppColors.success,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  void _showChangePassword(BuildContext context, WidgetRef ref, AppStrings s) {
    showDialog(
      context: context,
      builder: (ctx) => ChangePasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (currentPassword, newPassword) async {
          final userRepo = ref.read(sharedUserRepositoryProvider);
          await userRepo.changePassword(currentPassword, newPassword);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(s.isArabic ? 'تم تغيير كلمة المرور بنجاح' : 'Password changed successfully'),
                backgroundColor: AppColors.success,
              ),
            );
          }
        },
      ),
    );
  }

  void _showSetPassword(BuildContext context, WidgetRef ref, AppStrings s) {
    showDialog(
      context: context,
      builder: (ctx) => SetPasswordDialog(
        errorFormatter: ErrorUtils.translate,
        onSubmit: (newPassword) async {
          await ref.read(profileProvider.notifier).setPassword(newPassword);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  s.isArabic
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

  void _showLinkedAccounts(
    BuildContext context,
    WidgetRef ref,
    ProfileState profileState,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => LinkedAccountsDialog(
        initialLinkedProviders: profileState.linkedProviders,
        initialHasPassword: profileState.hasPassword,
        userEmail: profileState.email,
        errorFormatter: ErrorUtils.translate,
        onLinkProvider: (provider) =>
            ref.read(profileProvider.notifier).linkSocialAccount(provider),
        onUnlinkProvider: (provider) =>
            ref.read(profileProvider.notifier).unlinkSocialAccount(provider),
        onSetPassword: (newPassword) =>
            ref.read(profileProvider.notifier).setPassword(newPassword),
      ),
    );
  }

  void _showDeleteAccount(BuildContext context, WidgetRef ref, AppStrings s) {
    final navService = ref.read(navigationServiceProvider);
    final hasSeenOnboarding = ref.read(appSettingsProvider).hasSeenOnboarding;
    final deletedMessage =
        s.isArabic ? 'تم حذف الحساب بنجاح' : 'Account deleted successfully';
    showDialog(
      context: context,
      builder: (ctx) => DeleteAccountDialog(
        errorFormatter: ErrorUtils.translate,
        onConfirm: () async {
          final userRepo = ref.read(sharedUserRepositoryProvider);
          await userRepo.deleteAccount();
          if (!mounted) return;
          await ref.read(authControllerProvider.notifier).logout();
          _navigateToLoginAfterLogout(
            hasSeenOnboarding: hasSeenOnboarding,
            navService: navService,
          );
          final targetContext = mounted ? context : navService.context;
          if (targetContext != null && targetContext.mounted) {
            ScaffoldMessenger.maybeOf(targetContext)?.showSnackBar(
              SnackBar(content: Text(deletedMessage)),
            );
          }
        },
      ),
    );
  }
}

class _EditProfileSheet extends ConsumerStatefulWidget {
  final ProfileState profileState;
  final AppStrings s;

  const _EditProfileSheet({
    required this.profileState,
    required this.s,
  });

  @override
  ConsumerState<_EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<_EditProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _currentPasswordCtrl;
  late final TextEditingController _phoneCtrl;
  bool _isSaving = false;
  bool _obscureCurrentPassword = true;

  bool get _isEmailChanged {
    final newEmail = _emailCtrl.text.trim();
    final oldEmail = widget.profileState.email.trim();
    return newEmail.isNotEmpty &&
        newEmail.toLowerCase() != oldEmail.toLowerCase();
  }

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.profileState.name);
    _emailCtrl = TextEditingController(text: widget.profileState.email);
    _currentPasswordCtrl = TextEditingController();
    _phoneCtrl = TextEditingController(text: widget.profileState.phone);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _currentPasswordCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final s = widget.s;
    final profileState = widget.profileState;

    final newName = _nameCtrl.text.trim();
    final newEmail = _emailCtrl.text.trim();
    final newPhone = _phoneCtrl.text.trim();
    final oldEmail = profileState.email.trim();
    final emailChanged = newEmail.isNotEmpty &&
        newEmail.toLowerCase() != oldEmail.toLowerCase();

    if (emailChanged &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(newEmail)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.isArabic
                ? 'يرجى إدخال بريد إلكتروني صالح.'
                : 'Please enter a valid email address.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    final currentPassword = _currentPasswordCtrl.text;
    if (emailChanged &&
        profileState.hasPassword &&
        currentPassword.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            s.isArabic
                ? 'يرجى إدخال كلمة المرور الحالية لتأكيد تغيير البريد الإلكتروني.'
                : 'Please enter your current password to confirm changing your email.',
          ),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final nameOrPhoneChanged = newName != profileState.name.trim() ||
          newPhone != profileState.phone.trim();

      if (!emailChanged || nameOrPhoneChanged) {
        await ref.read(profileProvider.notifier).updateProfileData(
              name: newName,
              phone: newPhone,
            );
      }

      if (emailChanged) {
        final reqData =
            await ref.read(profileProvider.notifier).requestEmailChange(
                  newEmail,
                  currentPassword: profileState.hasPassword
                      ? currentPassword
                      : null,
                );
        final pendingEmail =
            reqData['pendingEmail']?.toString().trim().isNotEmpty == true
                ? reqData['pendingEmail'].toString().trim()
                : newEmail;

        if (mounted) {
          Navigator.of(context).pop(<String, dynamic>{
            'pendingEmail': pendingEmail,
          });
        }
      } else {
        if (mounted) {
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(ErrorUtils.translate(context, e)),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom +
            MediaQuery.paddingOf(context).bottom,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 20),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              s.editProfile,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 20,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : Colors.black87,
              ),
            ),
            const SizedBox(height: 24),
            TextField(
              key: const ValueKey('edit_profile_name_field'),
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: s.fullName,
                prefixIcon: const Icon(Icons.person_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('edit_profile_email_field'),
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: s.emailAddress,
                prefixIcon: const Icon(Icons.email_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            if (widget.profileState.hasPassword && _isEmailChanged) ...[
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('edit_profile_current_password_field'),
                controller: _currentPasswordCtrl,
                obscureText: _obscureCurrentPassword,
                enabled: !_isSaving,
                decoration: InputDecoration(
                  labelText: s.isArabic
                      ? 'كلمة المرور الحالية'
                      : 'Current Password',
                  helperText: s.isArabic
                      ? 'مطلوبة لتأكيد تغيير البريد الإلكتروني'
                      : 'Required to confirm your email change',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureCurrentPassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(
                      () =>
                          _obscureCurrentPassword = !_obscureCurrentPassword,
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('edit_profile_phone_field'),
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: s.phoneNumber,
                prefixIcon: const Icon(Icons.phone_outlined),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                key: const ValueKey('edit_profile_save_btn'),
                onPressed: _isSaving ? null : _handleSave,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: _isSaving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : Text(
                        s.saveChanges,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}


import 'dart:async';
import 'package:api/api.dart' show AppVersionCheckDtoAppTypeEnum;
import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:ui_kit/ui_kit.dart'
    show
        AppDialog,
        AppDialogHeader,
        AppDialogFooter,
        OtlobLoginEntranceCoordinator,
        OtlobSplashSpinLogo,
        OtlobSplashSpinLogoState;

import '../../../auth/presentation/providers/auth_controller.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_colors.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey<OtlobSplashSpinLogoState> _spinLogoKey =
      GlobalKey<OtlobSplashSpinLogoState>();
  late final AnimationController _animController;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;
  late final Animation<double> _slideAnimation;
  bool _precached = false;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );

    _scaleAnimation = Tween<double>(begin: 0.82, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutBack),
      ),
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
      ),
    );

    _slideAnimation = Tween<double>(begin: 16.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _animController,
        curve: const Interval(0.2, 0.9, curve: Curves.easeOutCubic),
      ),
    );

    _animController.forward();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeApp();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_precached) return;
    _precached = true;
    precacheImage(
      const AssetImage('assets/logo_without_background.png'),
      context,
    ).catchError((_) {});
    precacheImage(const AssetImage('assets/logo.png'), context)
        .catchError((_) {});
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  Future<void> _initializeApp() async {
    AppStatusResult? status;
    final gateCheckFuture = (() async {
      status = await checkAppStatus(
        ref.read(sharedPlatformSettingsRepositoryProvider),
        appType: AppVersionCheckDtoAppTypeEnum.customer,
      ).timeout(
        const Duration(seconds: 4),
        onTimeout: () => null,
      );
    })();

    // Perform the splash logo spin while fetching app status in parallel, then
    // settle upright at 0 degrees before transitioning seamlessly to Login/Home.
    final spinState = _spinLogoKey.currentState;
    if (spinState != null) {
      await spinState.waitForSpinAndSettle(gateCheckFuture);
    } else {
      await Future.wait([
        gateCheckFuture,
        Future.delayed(const Duration(milliseconds: 900)),
      ]);
    }
    if (!mounted) return;

    if (status != null) {
      if (status!.maintenance) {
        context.go('/maintenance');
        return;
      }
      if (status!.mustUpdate) {
        context.go('/update-required', extra: {'storeUrl': status!.storeUrl});
        return;
      }
      if (status!.shouldUpdate) {
        final s = AppStrings.of(context);
        await showDialog<void>(
          context: context,
          builder: (ctx) => AppDialog(
            maxWidth: 440,
            header: AppDialogHeader(
              icon: LucideIcons.sparkles,
              title: s.updateAvailableTitle,
              onClose: () => Navigator.pop(ctx),
            ),
            body: Text(
              s.updateAvailableMessage,
              style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    height: 1.55,
                  ),
            ),
            footer: AppDialogFooter(
              confirmLabel: s.updateLater,
              onConfirm: () => Navigator.pop(ctx),
            ),
          ),
        );
        if (!mounted) return;
      }
    }

    OtlobLoginEntranceCoordinator.markFromSplash();
    await ref.read(authControllerProvider.notifier).checkAuthStatus();
  }

  @override
  Widget build(BuildContext context) {
    final isArabic = Localizations.localeOf(context).languageCode == 'ar';

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFFFFD452),
              AppColors.primary,
              Color(0xFFEAA61E),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: AnimatedBuilder(
            animation: _animController,
            builder: (context, child) {
              return Stack(
                children: [
                  Center(
                    child: FadeTransition(
                      opacity: _fadeAnimation,
                      child: Transform.translate(
                        offset: Offset(0, _slideAnimation.value),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Continuous Hero + ~4s upright spin logo into original Login logo
                            OtlobSplashSpinLogo(
                              key: _spinLogoKey,
                              scaleAnimation: _scaleAnimation,
                              onInitialSpinCompleted: () => _spinLogoKey
                                  .currentState
                                  ?.continueSpinningWhileWaiting(),
                              child: Container(
                                width: 170,
                                height: 170,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withValues(alpha: 0.18),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.06),
                                      blurRadius: 28,
                                      offset: const Offset(0, 10),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Image.asset(
                                    'assets/logo_without_background.png',
                                    width: 130,
                                    height: 130,
                                    fit: BoxFit.contain,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            // Brand Wordmark
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'OTLOB',
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF111827),
                                    letterSpacing: 2.5,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  width: 4,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF111827).withValues(alpha: 0.35),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'اطلب',
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF111827),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            // Tagline
                            Text(
                              isArabic
                                  ? 'كل اللي تحتاجه، واصل لحد بابك'
                                  : 'Everything you crave, delivered fast',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF111827).withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Subtle loading line at the bottom
                  Positioned(
                    bottom: 24,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: SizedBox(
                        width: 36,
                        height: 3,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: const LinearProgressIndicator(
                            backgroundColor: Colors.transparent,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Color(0xFF111827),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

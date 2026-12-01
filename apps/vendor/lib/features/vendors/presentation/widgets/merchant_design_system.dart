import 'dart:ui';

import 'package:core/core.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Enterprise design tokens for the Merchants (التجار) module, supporting both
/// Dark Mode (Deep Navy + Gold) and Light Mode (Clean Slate + Crisp White).
class MerchantColors {
  MerchantColors._();

  // Dark Mode Navy Palette
  static const Color navy950 = Color(0xFF090D16);
  static const Color navy900 = Color(0xFF101726);
  static const Color navy800 = Color(0xFF182235);
  static const Color navy700 = Color(0xFF24314A);

  // Light Mode Slate Palette
  static const Color slate50 = Color(0xFFF8FAFC);
  static const Color slate100 = Color(0xFFF1F5F9);
  static const Color slate200 = Color(0xFFE2E8F0);
  static const Color slate400 = Color(0xFF94A3B8);
  static const Color slate500 = Color(0xFF64748B);
  static const Color slate700 = Color(0xFF334155);
  static const Color slate900 = Color(0xFF0F172A);

  // Brand Gold / Amber Accent
  static const Color brand300 = Color(0xFFFCD34D);
  static const Color brand400 = Color(0xFFFBBF24);
  static const Color brand500 = Color(0xFFF59E0B);
  static const Color brand600 = Color(0xFFD97706);
  static const Color brand200 = Color(0xFFFDE68A);

  // Semantic & Action Tile Category Tints
  static const Color emerald = Color(0xFF10B981);
  static const Color emeraldDarkText = Color(0xFF059669);
  static const Color amber = Color(0xFFF59E0B);
  static const Color rose = Color(0xFFF43F5E);
  static const Color teal = Color(0xFF14B8A6);
  static const Color indigo = Color(0xFF6366F1);
  static const Color cyan = Color(0xFF06B6D4);
  static const Color blue = Color(0xFF3B82F6);
  static const Color sky = Color(0xFF0EA5E9);

  static Color canvas(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? navy950 : slate50;

  static Color inputSurface(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? navy900.withValues(alpha: 0.92)
          : Colors.white;

  static Color hairlineBorder(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? Colors.white.withValues(alpha: 0.065)
          : slate900.withValues(alpha: 0.07);

  static Color mutedText(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? slate400 : slate500;

  static const List<FontFeature> tabularNums = [FontFeature.tabularFigures()];
}

/// Subtle tactile scale-down wrapper (`scale(0.97)`) for interactive cards & buttons.
class MerchantPressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double pressedScale;
  final BorderRadius? borderRadius;

  const MerchantPressable({
    super.key,
    required this.child,
    this.onTap,
    this.pressedScale = 0.97,
    this.borderRadius,
  });

  @override
  State<MerchantPressable> createState() => _MerchantPressableState();
}

class _MerchantPressableState extends State<MerchantPressable> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onTap == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? widget.pressedScale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Elevated enterprise surface card matching the Dark Navy vertical gradient +
/// hairline border + ambient shadow, or crisp Light Mode white card.
class MerchantSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? activeRingColor;
  final Color? topAccentBarColor;
  final VoidCallback? onTap;
  final Clip clipBehavior;

  const MerchantSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = 20,
    this.activeRingColor,
    this.topAccentBarColor,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final hasRing = activeRingColor != null;

    Widget card = Container(
      margin: margin,
      clipBehavior: clipBehavior,
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: isDark
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xB8182235), // rgba(24, 34, 53, 0.72)
                  Color(0xF5101726), // rgba(16, 23, 38, 0.96)
                ],
              )
            : null,
        color: isDark ? null : Colors.white,
        border: Border.all(
          color: hasRing
              ? activeRingColor!.withValues(alpha: 0.75)
              : MerchantColors.hairlineBorder(context),
          width: hasRing ? 1.8 : 1,
        ),
        boxShadow: isDark
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 28,
                  spreadRadius: -10,
                  offset: const Offset(0, 12),
                ),
              ]
            : [
                BoxShadow(
                  color: MerchantColors.slate900.withValues(alpha: 0.06),
                  blurRadius: 20,
                  spreadRadius: -4,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Stack(
        children: [
          if (isDark)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1,
              child: ColoredBox(
                color: Colors.white.withValues(alpha: 0.045),
              ),
            ),
          if (topAccentBarColor != null)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 2.5,
              child: ColoredBox(color: topAccentBarColor!),
            ),
          Padding(
            padding: padding ?? EdgeInsets.zero,
            child: child,
          ),
        ],
      ),
    );

    if (onTap != null) {
      card = MerchantPressable(
        onTap: onTap,
        borderRadius: radius,
        child: card,
      );
    }

    return card;
  }
}

/// Primary golden gradient CTA button (`+ إضافة تاجر جديد`).
class MerchantPrimaryGradientButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool fullWidth;
  final double height;
  final EdgeInsetsGeometry? padding;

  const MerchantPrimaryGradientButton({
    super.key,
    required this.label,
    this.icon = LucideIcons.plus,
    required this.onPressed,
    this.fullWidth = true,
    this.height = 48,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return MerchantPressable(
      onTap: onPressed,
      pressedScale: 0.985,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.55,
        child: Container(
          width: fullWidth ? double.infinity : null,
          height: height,
          padding: padding ?? const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: AlignmentDirectional.centerStart,
              end: AlignmentDirectional.centerEnd,
              colors: [
                MerchantColors.brand500,
                MerchantColors.brand400,
                MerchantColors.brand300,
              ],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.4),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: MerchantColors.brand400.withValues(alpha: 0.35),
                blurRadius: 24,
                spreadRadius: -6,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: fullWidth ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: MerchantColors.navy950.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 14,
                  color: MerchantColors.navy950,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: MerchantColors.navy950,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MerchantSegmentedTabItem {
  final String label;
  final IconData? icon;
  final int? count;

  const MerchantSegmentedTabItem({
    required this.label,
    this.icon,
    this.count,
  });
}

/// Segmented Tab Bar (`rounded-2xl, p-1`) with optional icons & tabular count pills.
class MerchantSegmentedTabs extends StatelessWidget {
  final List<MerchantSegmentedTabItem> tabs;
  final int selectedIndex;
  final ValueChanged<int> onChanged;
  final bool goldActiveStyle;

  const MerchantSegmentedTabs({
    super.key,
    required this.tabs,
    required this.selectedIndex,
    required this.onChanged,
    this.goldActiveStyle = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark
            ? MerchantColors.navy900.withValues(alpha: 0.92)
            : MerchantColors.slate200.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: MerchantColors.hairlineBorder(context),
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: _buildTab(context, tabs[i], i == selectedIndex, () => onChanged(i), isDark),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTab(
    BuildContext context,
    MerchantSegmentedTabItem tab,
    bool isSelected,
    VoidCallback onTap,
    bool isDark,
  ) {
    final Color activeBg = goldActiveStyle
        ? MerchantColors.brand400
        : (isDark ? MerchantColors.navy800 : Colors.white);
    final Color activeFg = goldActiveStyle
        ? MerchantColors.navy950
        : (isDark ? Colors.white : MerchantColors.slate900);
    final Color inactiveFg =
        isDark ? MerchantColors.slate400 : MerchantColors.slate500;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: isSelected && !goldActiveStyle
              ? Border.all(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.1)
                      : Colors.black.withValues(alpha: 0.05),
                )
              : null,
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tab.icon != null) ...[
              Icon(
                tab.icon,
                size: 15,
                color: isSelected
                    ? (goldActiveStyle
                        ? MerchantColors.navy950
                        : MerchantColors.brand500)
                    : inactiveFg,
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: isSelected ? activeFg : inactiveFg,
                ),
              ),
            ),
            if (tab.count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (goldActiveStyle
                          ? MerchantColors.navy950.withValues(alpha: 0.14)
                          : MerchantColors.brand400.withValues(alpha: 0.2))
                      : (isDark
                          ? MerchantColors.navy800
                          : MerchantColors.slate200),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${tab.count}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    fontFeatures: MerchantColors.tabularNums,
                    color: isSelected
                        ? (goldActiveStyle
                            ? MerchantColors.navy950
                            : (isDark
                                ? MerchantColors.brand400
                                : MerchantColors.brand600))
                        : inactiveFg,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Frosted glass sub-screen AppBar with Back button + 36x36 rounded-xl Merchant
/// mini logo + Sub-screen title & Merchant name + trailing primary action.
class MerchantSubScreenAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  final String title;
  final String subtitle;
  final String? vendorLogo;
  final Widget? trailing;
  final List<Widget>? extraActions;

  const MerchantSubScreenAppBar({
    super.key,
    required this.title,
    required this.subtitle,
    this.vendorLogo,
    this.trailing,
    this.extraActions,
  });

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final formattedLogo = ImageUtils.formatImageUrl(vendorLogo);
    final bgColor = isDark
        ? MerchantColors.navy950.withValues(alpha: 0.86)
        : Colors.white.withValues(alpha: 0.88);

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: bgColor,
            border: Border(
              bottom: BorderSide(
                color: MerchantColors.hairlineBorder(context),
              ),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  MerchantPressable(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? MerchantColors.navy800.withValues(alpha: 0.85)
                            : MerchantColors.slate100,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: MerchantColors.hairlineBorder(context),
                        ),
                      ),
                      child: Icon(
                        Directionality.of(context) == TextDirection.rtl
                            ? LucideIcons.arrowRight
                            : LucideIcons.arrowLeft,
                        size: 18,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? MerchantColors.navy800
                            : MerchantColors.slate100,
                        border: Border.all(
                          color: MerchantColors.hairlineBorder(context),
                        ),
                      ),
                      child: formattedLogo.isNotEmpty
                          ? Image.network(
                              formattedLogo,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => const Icon(
                                LucideIcons.store,
                                size: 18,
                                color: MerchantColors.brand400,
                              ),
                            )
                          : const Icon(
                              LucideIcons.store,
                              size: 18,
                              color: MerchantColors.brand400,
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            title,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: Theme.of(context).colorScheme.onSurface,
                              height: 1.15,
                            ),
                          ),
                        ),
                        if (subtitle.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: MerchantColors.mutedText(context),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (extraActions != null) ...[
                    const SizedBox(width: 6),
                    ...extraActions!,
                  ],
                  if (trailing != null) ...[
                    const SizedBox(width: 8),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Translucent glass icon button used on cover banners (32x32, rounded-xl).
class MerchantGlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final Color? iconColor;

  const MerchantGlassIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final btn = MerchantPressable(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: MerchantColors.navy950.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
            ),
            child: Icon(
              icon,
              size: 15,
              color: iconColor ?? Colors.white,
            ),
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: btn);
    }
    return btn;
  }
}

/// Fintech Golden Balance Card (`rounded-[28px]`) with radial gold gradient,
/// decorative ambient orbs, tabular large balance, and high-contrast dark navy CTA.
class MerchantFintechWalletCard extends StatelessWidget {
  final String balanceText;
  final String currencyLabel;
  final String availableLabel;
  final bool isNegative;
  final String? negativeBadgeLabel;
  final String? commissionNote;
  final String? adjustLabel;
  final VoidCallback? onAdjustPressed;

  const MerchantFintechWalletCard({
    super.key,
    required this.balanceText,
    required this.currencyLabel,
    required this.availableLabel,
    this.isNegative = false,
    this.negativeBadgeLabel,
    this.commissionNote,
    this.adjustLabel,
    this.onAdjustPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const RadialGradient(
          center: Alignment(-0.7, -0.7),
          radius: 1.35,
          colors: [
            MerchantColors.brand200, // #fde68a
            MerchantColors.brand400, // #fbbf24
            MerchantColors.brand600, // #d97706
          ],
          stops: [0.0, 0.42, 1.0],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.45),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: MerchantColors.brand500.withValues(alpha: 0.42),
            blurRadius: 32,
            spreadRadius: -10,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Subtle light orbs
          Positioned(
            top: -36,
            left: -36,
            child: Container(
              width: 130,
              height: 130,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.22),
              ),
            ),
          ),
          Positioned(
            bottom: -44,
            right: -28,
            child: Container(
              width: 148,
              height: 148,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFB45309).withValues(alpha: 0.22),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: MerchantColors.navy950.withValues(alpha: 0.11),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.wallet,
                            size: 15,
                            color: MerchantColors.navy950,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              availableLabel,
                              softWrap: true,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: MerchantColors.navy950,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onAdjustPressed != null && adjustLabel != null)
                      MerchantPressable(
                        onTap: onAdjustPressed,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: MerchantColors.navy950,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                LucideIcons.plus,
                                size: 14,
                                color: MerchantColors.brand300,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                adjustLabel!,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: MerchantColors.brand300,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          balanceText,
                          style: const TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w900,
                            color: MerchantColors.navy950,
                            fontFeatures: MerchantColors.tabularNums,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      currencyLabel,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: MerchantColors.navy950.withValues(alpha: 0.82),
                      ),
                    ),
                  ],
                ),
                if (isNegative && negativeBadgeLabel != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: MerchantColors.rose,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      negativeBadgeLabel!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
                if (commissionNote != null && commissionNote!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    commissionNote!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: MerchantColors.tabularNums,
                      color: MerchantColors.navy950.withValues(alpha: 0.78),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper to show a sleek enterprise bottom sheet (`rounded-t-3xl` + drag handle pill).
Future<T?> showMerchantBottomSheet<T>({
  required BuildContext context,
  required String title,
  String? subtitle,
  required Widget child,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetCtx) {
      return SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(sheetCtx).size.height * 0.88,
          ),
          decoration: BoxDecoration(
            color: isDark ? MerchantColors.navy900 : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: MerchantColors.hairlineBorder(sheetCtx)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 5,
                margin: const EdgeInsets.only(top: 12, bottom: 10),
                decoration: BoxDecoration(
                  color: isDark
                      ? Colors.white.withValues(alpha: 0.18)
                      : MerchantColors.slate200,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (subtitle != null && subtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: MerchantColors.mutedText(sheetCtx),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetCtx),
                      style: IconButton.styleFrom(
                        backgroundColor: isDark
                            ? MerchantColors.navy800
                            : MerchantColors.slate100,
                      ),
                      icon: const Icon(LucideIcons.x, size: 16),
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: MerchantColors.hairlineBorder(sheetCtx),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    20,
                    16,
                    20,
                    20 + MediaQuery.of(sheetCtx).viewInsets.bottom,
                  ),
                  child: child,
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import 'home_design_tokens.dart';
import 'offers_auto_scroller.dart';

/// Auto-advancing banner-sized product offer carousel scoped to a specific
/// business type (VendorVertical) on [AllVendorsScreen].
///
/// Reuses the exact [OfferDealCard] design and details from the Home screen
/// Hot Deals section (product image, red offer badge, store name + rating,
/// product title, independent live countdown, offer/original price, discount
/// percentage badge, and Order CTA) sized to the full-width promotional banner
/// slot. Renders nothing when no offers target the current business type.
class VerticalOfferBanners extends StatefulWidget {
  final List<Map<String, dynamic>> offers;
  final List<Map<String, dynamic>> vendors;
  final bool isDark;
  final AppStrings s;
  final double? height;

  const VerticalOfferBanners({
    super.key,
    required this.offers,
    required this.vendors,
    required this.isDark,
    required this.s,
    this.height,
  });

  @override
  State<VerticalOfferBanners> createState() => _VerticalOfferBannersState();
}

class _VerticalOfferBannersState extends State<VerticalOfferBanners> {
  late PageController _pageController;
  Timer? _autoScrollTimer;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _initController();
    _syncAutoScrollTimer();
  }

  void _initController() {
    _currentPage = widget.offers.length > 1 ? widget.offers.length * 100 : 0;
    _pageController = PageController(
      viewportFraction: 1.0,
      initialPage: _currentPage,
    );
  }

  @override
  void didUpdateWidget(covariant VerticalOfferBanners oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offers.length != widget.offers.length) {
      _pageController.dispose();
      _initController();
      _syncAutoScrollTimer();
    }
  }

  void _syncAutoScrollTimer() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
    if (widget.offers.length <= 1) return;
    _autoScrollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_pageController.hasClients) return;
      _currentPage = (_pageController.page?.round() ?? _currentPage) + 1;
      _pageController.animateToPage(
        _currentPage,
        duration: const Duration(milliseconds: 550),
        curve: Curves.fastOutSlowIn,
      );
    });
  }

  void _jumpToSlide(int targetIndex) {
    final total = widget.offers.length;
    if (!_pageController.hasClients || total <= 1) return;
    final currentMod = _currentPage % total;
    final delta = targetIndex - currentMod;
    final nextPage = _currentPage + delta;
    if (nextPage < 0) return;
    _currentPage = nextPage;
    _pageController.animateToPage(
      nextPage,
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.offers.isEmpty) return const SizedBox.shrink();

    final palette = HomePalette.fromBrightness(widget.isDark);
    final total = widget.offers.length;
    final activeDot = _currentPage % total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.clamp(240.0, 600.0);
          // Match the exact 2:1 visual proportion of the Home Screen hero banner
          // while keeping OfferDealCard's photo, countdown, and price row balanced.
          final bannerHeight =
              widget.height ?? (width / 2.0).clamp(160.0, 196.0);

          return Column(
            key: const ValueKey('vertical_offer_banners_carousel'),
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: bannerHeight,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: total > 1 ? null : 1,
                  onPageChanged: (page) {
                    if (mounted) setState(() => _currentPage = page);
                  },
                  itemBuilder: (context, index) {
                    final offer = widget.offers[index % total];
                    return OfferDealCard(
                      offer: offer,
                      palette: palette,
                      s: widget.s,
                      allVendors: widget.vendors,
                      bannerStyle: true,
                    );
                  },
                ),
              ),
              if (total > 1) ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(total, (i) {
                    final isSelected = i == activeDot;
                    return GestureDetector(
                      onTap: () => _jumpToSlide(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        width: isSelected ? 18 : 6,
                        height: 5.5,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? HomeDesignTokens.gold
                              : palette.textMuted.withValues(alpha: 0.32),
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

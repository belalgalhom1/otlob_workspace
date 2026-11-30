import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/utils/image_utils.dart';
import 'category_icon_image.dart';
import 'home_design_tokens.dart';

class OffersAutoScroller extends StatefulWidget {
  final List<Map<String, dynamic>> offers;
  final bool isDark;
  final AppStrings s;
  final List<Map<String, dynamic>> allVendors;

  const OffersAutoScroller({
    super.key,
    required this.offers,
    required this.isDark,
    required this.s,
    required this.allVendors,
  });

  @override
  State<OffersAutoScroller> createState() => _OffersAutoScrollerState();
}

class _OffersAutoScrollerState extends State<OffersAutoScroller> {
  late PageController _controller;
  Timer? _timer;
  late int _page;

  @override
  void initState() {
    super.initState();
    _initPageAndController();
    _startTimer();
  }

  void _initPageAndController() {
    _page = widget.offers.length > 1 ? widget.offers.length * 100 : 0;
    // 0.87 viewportFraction with 10px trailing margin yields ~84% visible card
    // width with the next offer peeking in cleanly from the end edge.
    _controller = PageController(
      viewportFraction: widget.offers.length > 1 ? 0.87 : 1.0,
      initialPage: _page,
    );
  }

  @override
  void didUpdateWidget(OffersAutoScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.offers.length != widget.offers.length) {
      _controller.dispose();
      _initPageAndController();
      _startTimer();
    }
  }

  void _startTimer() {
    _timer?.cancel();
    if (widget.offers.length <= 1) return;

    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_controller.hasClients && _controller.page != null) {
        _page = _controller.page!.round() + 1;
        _controller.animateToPage(
          _page,
          duration: const Duration(milliseconds: 700),
          curve: Curves.fastOutSlowIn,
        );
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.offers.isEmpty) return const SizedBox.shrink();

    final palette = HomePalette.fromBrightness(widget.isDark);
    final isMultiple = widget.offers.length > 1;

    return PageView.builder(
      controller: _controller,
      padEnds: false,
      itemCount: isMultiple ? null : 1,
      onPageChanged: (index) {
        _page = index;
      },
      itemBuilder: (context, index) {
        final offer = widget.offers[index % widget.offers.length];
        return Padding(
          padding: EdgeInsetsDirectional.only(end: isMultiple ? 10 : 0),
          child: OfferDealCard(
            offer: offer,
            palette: palette,
            s: widget.s,
            allVendors: widget.allVendors,
          ),
        );
      },
    );
  }
}

/// Reusable Hot Deals / Business-Type Offer card displaying product image,
/// red offer badge, store name + rating, product title, independent live
/// countdown, offer & original prices, discount percentage badge, and Order CTA.
class OfferDealCard extends StatelessWidget {
  final Map<String, dynamic> offer;
  final HomePalette palette;
  final AppStrings s;
  final List<Map<String, dynamic>> allVendors;
  final bool bannerStyle;

  const OfferDealCard({
    super.key,
    required this.offer,
    required this.palette,
    required this.s,
    required this.allVendors,
    this.bannerStyle = false,
  });

  void _openOfferVendor(
    BuildContext context,
    String? vendorId,
    String vendorName,
  ) {
    if (vendorId == null) return;
    context.push(
      '/vendor',
      extra: {
        'id': vendorId,
        'name': vendorName,
        'productId': offer['productId']?.toString(),
        'variantId': offer['variantId']?.toString(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAr = s.isArabic;

    final productName =
        (isAr &&
            offer['productNameAr'] != null &&
            offer['productNameAr'].toString().isNotEmpty)
        ? offer['productNameAr'].toString()
        : (offer['productName']?.toString() ??
              (isAr ? offer['titleAr'] ?? offer['title'] : offer['title']) ??
              '');

    final variantName =
        (isAr &&
            offer['variantNameAr'] != null &&
            offer['variantNameAr'].toString().isNotEmpty)
        ? offer['variantNameAr'].toString()
        : (offer['variantName']?.toString() ?? '');

    final displayTitle = variantName.isNotEmpty
        ? '$productName ($variantName)'
        : productName;

    final vendorName =
        (isAr &&
            offer['vendorStoreNameAr'] != null &&
            offer['vendorStoreNameAr'].toString().isNotEmpty)
        ? offer['vendorStoreNameAr'].toString()
        : (offer['vendorStoreName']?.toString() ?? '');

    final String? rawImageUrl =
        offer['productImageUrl']?.toString().isNotEmpty == true
        ? offer['productImageUrl'].toString()
        : offer['imageUrl']?.toString();
    final String imageUrl =
        rawImageUrl != null ? ImageUtils.formatImageUrl(rawImageUrl) : '';

    final double? offerPrice =
        _toDouble(offer['offerPrice']) ?? _toDouble(offer['productBasePrice']);
    final double? originalPrice =
        _toDouble(offer['originalPrice']) ??
        _toDouble(offer['productComparePrice']);

    final vendorId = offer['vendorId']?.toString();
    final vendorObj = allVendors
        .where((v) => v['id']?.toString() == vendorId)
        .firstOrNull;
    final double? vendorRating = vendorObj != null
        ? double.tryParse(vendorObj['rating']?.toString() ?? '')
        : null;

    final hasDiscount =
        offerPrice != null &&
        originalPrice != null &&
        originalPrice > offerPrice;

    final offerId = offer['id']?.toString() ??
        '${vendorId ?? ''}_${offer['productId'] ?? ''}_${offer['variantId'] ?? ''}';
    final endDate = _parseDate(offer['endDate']);

    final double cardPadding = bannerStyle ? 8.0 : 7.0;
    final double imageWidth = bannerStyle ? 114.0 : 106.0;
    final double gapWidth = bannerStyle ? 11.0 : 10.0;
    final double titleFontSize = bannerStyle ? 15.0 : 14.5;
    final double priceFontSize = bannerStyle ? 15.5 : 15.0;
    final double ctaHPad = bannerStyle ? 14.0 : 13.0;
    final double ctaVPad = bannerStyle ? 5.0 : 4.5;

    final cardWidget = Container(
      padding: EdgeInsets.all(cardPadding),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: palette.hotDealGradientColors,
        ),
        border: Border.all(
          color: palette.borderHotDeal,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: palette.cardShadowColor,
            blurRadius: bannerStyle ? 14 : 12,
            offset: Offset(0, bannerStyle ? 5 : 4),
          ),
        ],
      ),
      child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.12,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Product Image Container (Start / Right in RTL): clean & unobstructed
              SizedBox(
                key: ValueKey('offer_product_image_$offerId'),
                width: imageWidth,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (imageUrl.isNotEmpty)
                        TransparentBgNetworkImage(
                          imageUrl: imageUrl,
                          mode: BackgroundRemovalMode.autoUniform,
                          fit: BoxFit.contain,
                          maxCacheDimension: 320,
                          placeholderBuilder: (_) => const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: HomeDesignTokens.gold,
                              ),
                            ),
                          ),
                          fallbackBuilder: (_) => Center(
                            child: Icon(
                              Icons.local_offer_rounded,
                              color: palette.goldText,
                              size: 30,
                            ),
                          ),
                        )
                      else
                        Center(
                          child: Icon(
                            Icons.local_offer_rounded,
                            color: palette.goldText,
                            size: 30,
                          ),
                        ),
                      // Red Offer Badge at Top-Start (Top-Right in RTL)
                      PositionedDirectional(
                        top: 5,
                        start: 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2.5,
                          ),
                          decoration: BoxDecoration(
                            color: HomeDesignTokens.offerBadgeRed,
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.30),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.bolt_rounded,
                                color: Colors.white,
                                size: 11.5,
                              ),
                              const SizedBox(width: 2),
                              Text(
                                s.offerBadge,
                                style: HomeDesignTokens.text(
                                  size: 10.5,
                                  weight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1.1,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              SizedBox(width: gapWidth),

              // Details Column (End / Left in RTL): fills card height cleanly, space-between
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top: Store name + Star rating, Product title, and independent live countdown
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                vendorName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: HomeDesignTokens.text(
                                  size: bannerStyle ? 12.5 : 12.0,
                                  weight: FontWeight.w800,
                                  color: palette.textMuted,
                                  height: 1.15,
                                ),
                              ),
                            ),
                            if (vendorRating != null && vendorRating > 0) ...[
                              const SizedBox(width: 4),
                              _buildRatingRow(vendorRating, palette),
                            ],
                          ],
                        ),
                        SizedBox(height: bannerStyle ? 2.5 : 2),
                        Text(
                          displayTitle,
                          key: ValueKey('offer_product_title_$offerId'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: HomeDesignTokens.text(
                            size: titleFontSize,
                            weight: FontWeight.w900,
                            color: palette.textPrimary,
                            height: 1.18,
                          ),
                        ),
                        if (endDate != null) ...[
                          SizedBox(height: bannerStyle ? 4.0 : 3.5),
                          OfferCountdownBadge(
                            key: ValueKey('offer_countdown_$offerId'),
                            endDate: endDate,
                            palette: palette,
                            s: s,
                          ),
                        ],
                      ],
                    ),

                    // Bottom: Prices + Discount pill + Gold Order button
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                if (offerPrice != null)
                                  Text(
                                    '${offerPrice.toStringAsFixed(0)} ${s.egp.trim()}',
                                    style: HomeDesignTokens.numeric(
                                      size: priceFontSize,
                                      weight: FontWeight.w900,
                                      color: palette.textPrimary,
                                      height: 1.0,
                                    ),
                                  ),
                                if (hasDiscount) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    originalPrice.toStringAsFixed(0),
                                    style: HomeDesignTokens.numeric(
                                      size: bannerStyle ? 12.5 : 12.0,
                                      weight: FontWeight.w600,
                                      color: palette.textMuted,
                                      height: 1.0,
                                      decoration: TextDecoration.lineThrough,
                                      decorationColor: palette.textMuted,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  _buildDiscountBadge(
                                    offerPrice,
                                    originalPrice,
                                    palette,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Material(
                          color: HomeDesignTokens.gold,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            onTap: () => _openOfferVendor(
                              context,
                              vendorId,
                              vendorName,
                            ),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: ctaHPad,
                                vertical: ctaVPad,
                              ),
                              child: Text(
                                isAr ? 'اطلب' : 'Order',
                                style: HomeDesignTokens.text(
                                  size: 13.0,
                                  weight: FontWeight.w900,
                                  color: HomeDesignTokens.darkOnGold,
                                  height: 1.15,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

    return GestureDetector(
      onTap: () => _openOfferVendor(context, vendorId, vendorName),
      child: palette.isDark
          ? ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: cardWidget,
              ),
            )
          : cardWidget,
    );
  }

  Widget _buildRatingRow(double rating, HomePalette palette) {
    final fullStars = rating.floor().clamp(0, 5);
    final hasHalf = (rating - fullStars) >= 0.5 && fullStars < 5;
    final emptyStarColor = palette.isDark
        ? Colors.white.withValues(alpha: 0.16)
        : Colors.black.withValues(alpha: 0.14);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...List.generate(5, (i) {
          if (i < fullStars) {
            return const Icon(
              Icons.star_rounded,
              color: HomeDesignTokens.ratingAmber,
              size: 12.0,
            );
          }
          if (i == fullStars && hasHalf) {
            return const Icon(
              Icons.star_half_rounded,
              color: HomeDesignTokens.ratingAmber,
              size: 12.0,
            );
          }
          return Icon(
            Icons.star_rounded,
            color: emptyStarColor,
            size: 12.0,
          );
        }),
      ],
    );
  }

  Widget _buildDiscountBadge(
    double offer,
    double original,
    HomePalette palette,
  ) {
    final pct = (((original - offer) / original) * 100).round();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: palette.discountBgRed,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(
          color: palette.discountBorderRed,
          width: 0.8,
        ),
      ),
      child: Text(
        '-$pct%',
        style: HomeDesignTokens.numeric(
          size: 11.5,
          weight: FontWeight.w800,
          color: palette.discountTextRed,
          height: 1.0,
        ),
      ),
    );
  }

  DateTime? _parseDate(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    final str = raw.toString().trim();
    if (str.isEmpty) return null;
    return DateTime.tryParse(str);
  }

  double? _toDouble(dynamic v) {
    if (v == null) return null;
    if (v is double) return v;
    if (v is int) return v.toDouble();
    return double.tryParse(v.toString());
  }
}

/// Formats a remaining offer duration as `HH:MM:SS` (or `{d}ي HH:MM:SS` /
/// `{d}d HH:MM:SS` when >= 24 hours remain).
String formatOfferCountdown(Duration remaining, {required bool isAr}) {
  if (remaining.isNegative || remaining == Duration.zero) {
    return '00:00:00';
  }
  final totalSeconds = remaining.inSeconds;
  final days = totalSeconds ~/ 86400;
  final hours = (totalSeconds % 86400) ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;

  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hms = '${twoDigits(hours)}:${twoDigits(minutes)}:${twoDigits(seconds)}';
  if (days > 0) {
    return isAr ? '$daysي $hms' : '${days}d $hms';
  }
  return hms;
}

/// Independent live 1-second countdown pill rendered strictly beneath an offer's
/// product name (never overlapping the product photo).
class OfferCountdownBadge extends StatefulWidget {
  const OfferCountdownBadge({
    super.key,
    required this.endDate,
    required this.palette,
    required this.s,
    this.nowBuilder,
  });

  final DateTime endDate;
  final HomePalette palette;
  final AppStrings s;
  final DateTime Function()? nowBuilder;

  @override
  State<OfferCountdownBadge> createState() => _OfferCountdownBadgeState();
}

class _OfferCountdownBadgeState extends State<OfferCountdownBadge> {
  Timer? _ticker;
  late Duration _remaining;

  DateTime _now() => widget.nowBuilder?.call() ?? DateTime.now();

  void _syncRemaining() {
    final diff = widget.endDate.toUtc().difference(_now().toUtc());
    _remaining = diff.isNegative ? Duration.zero : diff;
  }

  void _startTicker() {
    _ticker?.cancel();
    if (_remaining <= Duration.zero) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _syncRemaining();
        if (_remaining <= Duration.zero) {
          _ticker?.cancel();
        }
      });
    });
  }

  @override
  void initState() {
    super.initState();
    _syncRemaining();
    _startTicker();
  }

  @override
  void didUpdateWidget(OfferCountdownBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.endDate != widget.endDate) {
      _syncRemaining();
      _startTicker();
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final isAr = widget.s.isArabic;
    final isExpired = _remaining <= Duration.zero;
    final isUrgent = !isExpired && _remaining.inMinutes < 60;

    final Color bgColor;
    final Color borderColor;
    final Color fgColor;

    if (isExpired) {
      bgColor = palette.cardSurface2;
      borderColor = palette.borderSubtle;
      fgColor = palette.textMuted;
    } else if (isUrgent) {
      bgColor = palette.discountBgRed;
      borderColor = palette.discountBorderRed;
      fgColor = palette.discountTextRed;
    } else {
      bgColor = HomeDesignTokens.gold.withValues(
        alpha: palette.isDark ? 0.14 : 0.12,
      );
      borderColor = HomeDesignTokens.gold.withValues(alpha: 0.34);
      fgColor = palette.goldText;
    }

    final formattedTime = formatOfferCountdown(_remaining, isAr: isAr);

    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: borderColor, width: 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                isExpired ? Icons.timer_off_outlined : Icons.timer_outlined,
                size: 11.5,
                color: fgColor,
              ),
              const SizedBox(width: 3.5),
              if (isExpired)
                Text(
                  widget.s.offerEnded,
                  maxLines: 1,
                  softWrap: false,
                  style: HomeDesignTokens.text(
                    size: 10.5,
                    weight: FontWeight.w800,
                    color: fgColor,
                    height: 1.15,
                  ),
                )
              else ...[
                Text(
                  widget.s.offerEndsIn,
                  maxLines: 1,
                  softWrap: false,
                  style: HomeDesignTokens.text(
                    size: 10.5,
                    weight: FontWeight.w700,
                    color: fgColor,
                    height: 1.15,
                  ),
                ),
                const SizedBox(width: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    formattedTime,
                    maxLines: 1,
                    softWrap: false,
                    style: HomeDesignTokens.numeric(
                      size: 10.5,
                      weight: FontWeight.w900,
                      color: fgColor,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

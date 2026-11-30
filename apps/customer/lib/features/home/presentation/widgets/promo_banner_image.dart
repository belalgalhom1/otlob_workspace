import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'home_design_tokens.dart';

/// Renders a promotional or hero banner image at full uncropped visibility
/// (`BoxFit.contain`, `FilterQuality.high`) over a soft color-matched blurred
/// ambient backdrop so no part of the artwork is ever zoomed in or cut off,
/// and no harsh black letterbox bars appear when image aspect ratios vary.
class PromoBannerImage extends StatelessWidget {
  final String? imageUrl;
  final String? assetPath;
  final String? fallbackAssetPath;

  const PromoBannerImage.network({
    super.key,
    required String this.imageUrl,
    this.fallbackAssetPath,
  }) : assetPath = null;

  const PromoBannerImage.asset({
    super.key,
    required String this.assetPath,
  })  : imageUrl = null,
        fallbackAssetPath = null;

  @override
  Widget build(BuildContext context) {
    final networkUrl = imageUrl?.trim() ?? '';
    final asset = assetPath?.trim() ?? '';
    final fallbackAsset = fallbackAssetPath?.trim() ?? '';

    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                HomeDesignTokens.bannerFallbackStart,
                HomeDesignTokens.bannerFallbackMid,
                HomeDesignTokens.bannerFallbackEnd,
              ],
            ),
          ),
        ),
        if (networkUrl.isNotEmpty)
          CachedNetworkImage(
            imageUrl: networkUrl,
            fadeInDuration: const Duration(milliseconds: 180),
            imageBuilder: (_, imageProvider) =>
                _buildLayeredBanner(imageProvider),
            placeholder: (_, _) => const SizedBox.shrink(),
            errorWidget: (_, _, _) => fallbackAsset.isNotEmpty
                ? _buildLayeredBanner(AssetImage(fallbackAsset))
                : const SizedBox.shrink(),
          )
        else if (asset.isNotEmpty)
          _buildLayeredBanner(AssetImage(asset)),
      ],
    );
  }

  Widget _buildLayeredBanner(ImageProvider imageProvider) {
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Soft color-matched ambient backdrop so non-matching aspect ratios
          // blend smoothly instead of showing harsh empty bars.
          ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Transform.scale(
                scale: 1.08,
                child: Image(
                  image: imageProvider,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.low,
                  gaplessPlayback: true,
                ),
              ),
            ),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              color: Color.fromRGBO(7, 14, 26, 0.24),
            ),
          ),
          // Crisp full uncropped foreground image at high filter quality.
          Image(
            key: const ValueKey('promo_banner_foreground_image'),
            image: imageProvider,
            fit: BoxFit.contain,
            alignment: Alignment.center,
            filterQuality: FilterQuality.high,
            isAntiAlias: true,
            gaplessPlayback: true,
          ),
        ],
      ),
    );
  }
}

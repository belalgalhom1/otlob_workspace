import 'dart:ui';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'home_design_tokens.dart';

/// Renders a promotional or hero banner image at full uncropped visibility
/// (`BoxFit.contain`, `FilterQuality.high`) and reports its natural aspect
/// ratio so parent carousels can size the banner container to match the image
/// exactly with zero bars, zero cropping, and zero distortion.
///
/// If an image falls outside the parent container's clamped aspect ratio range
/// (e.g. a very tall portrait flyer), a soft color-matched blurred ambient
/// backdrop fills the remaining margins so no harsh black bars appear.
class PromoBannerImage extends StatelessWidget {
  static final Map<String, double> _aspectRatioCache = <String, double>{};

  static double? cachedAspectRatio(String mediaKey) =>
      _aspectRatioCache[mediaKey];

  static String networkMediaKey(String url) => url.trim();
  static String assetMediaKey(String assetPath) => 'asset:${assetPath.trim()}';

  final String? imageUrl;
  final String? assetPath;
  final String? fallbackAssetPath;
  final ValueChanged<double>? onAspectRatioResolved;

  const PromoBannerImage.network({
    super.key,
    required String this.imageUrl,
    this.fallbackAssetPath,
    this.onAspectRatioResolved,
  }) : assetPath = null;

  const PromoBannerImage.asset({
    super.key,
    required String this.assetPath,
    this.onAspectRatioResolved,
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
            imageBuilder: (_, imageProvider) => _MeasuredBannerImage(
              imageProvider: imageProvider,
              cacheKey: networkMediaKey(networkUrl),
              onAspectRatioResolved: onAspectRatioResolved,
            ),
            placeholder: (_, _) => const SizedBox.shrink(),
            errorWidget: (_, _, _) => fallbackAsset.isNotEmpty
                ? _MeasuredBannerImage(
                    imageProvider: AssetImage(fallbackAsset),
                    cacheKey: networkMediaKey(networkUrl),
                    onAspectRatioResolved: onAspectRatioResolved,
                  )
                : const SizedBox.shrink(),
          )
        else if (asset.isNotEmpty)
          _MeasuredBannerImage(
            imageProvider: AssetImage(asset),
            cacheKey: assetMediaKey(asset),
            onAspectRatioResolved: onAspectRatioResolved,
          ),
      ],
    );
  }
}

class _MeasuredBannerImage extends StatefulWidget {
  final ImageProvider imageProvider;
  final String cacheKey;
  final ValueChanged<double>? onAspectRatioResolved;

  const _MeasuredBannerImage({
    required this.imageProvider,
    required this.cacheKey,
    this.onAspectRatioResolved,
  });

  @override
  State<_MeasuredBannerImage> createState() => _MeasuredBannerImageState();
}

class _MeasuredBannerImageState extends State<_MeasuredBannerImage> {
  ImageStream? _imageStream;
  ImageStreamListener? _streamListener;
  double? _imageAspectRatio;

  @override
  void initState() {
    super.initState();
    _imageAspectRatio = PromoBannerImage._aspectRatioCache[widget.cacheKey];
    _resolveImageDimensions();
  }

  @override
  void didUpdateWidget(covariant _MeasuredBannerImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageProvider != widget.imageProvider ||
        oldWidget.cacheKey != widget.cacheKey) {
      _detachListener();
      _imageAspectRatio = PromoBannerImage._aspectRatioCache[widget.cacheKey];
      _resolveImageDimensions();
    }
  }

  void _resolveImageDimensions() {
    final stream = widget.imageProvider.resolve(ImageConfiguration.empty);
    _imageStream = stream;
    _streamListener = ImageStreamListener((ImageInfo info, bool _) {
      final width = info.image.width;
      final height = info.image.height;
      if (width <= 0 || height <= 0) return;
      final ratio = width / height;
      PromoBannerImage._aspectRatioCache[widget.cacheKey] = ratio;

      final changed =
          _imageAspectRatio == null || (_imageAspectRatio! - ratio).abs() > 0.01;
      if (changed && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _imageAspectRatio = ratio);
          widget.onAspectRatioResolved?.call(ratio);
        });
      } else if (widget.onAspectRatioResolved != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          widget.onAspectRatioResolved?.call(ratio);
        });
      }
    });
    stream.addListener(_streamListener!);
  }

  void _detachListener() {
    if (_imageStream != null && _streamListener != null) {
      _imageStream!.removeListener(_streamListener!);
    }
    _imageStream = null;
    _streamListener = null;
  }

  @override
  void dispose() {
    _detachListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boxRatio = (constraints.maxWidth > 0 && constraints.maxHeight > 0)
              ? (constraints.maxWidth / constraints.maxHeight)
              : null;
          final imgRatio = _imageAspectRatio;
          // Only render the ambient blurred backdrop when the image aspect
          // ratio meaningfully differs from the container (e.g. clamped
          // extreme portrait/ultra-wide images). When the container matches
          // the image's exact aspect ratio, the foreground image fills 100%
          // edge-to-edge with zero bars.
          final needsBackdrop = boxRatio != null &&
              imgRatio != null &&
              ((boxRatio - imgRatio).abs() / imgRatio) > 0.03;

          return Stack(
            fit: StackFit.expand,
            children: [
              if (needsBackdrop) ...[
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Transform.scale(
                      scale: 1.08,
                      child: Image(
                        image: widget.imageProvider,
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
              ],
              Image(
                key: const ValueKey('promo_banner_foreground_image'),
                image: widget.imageProvider,
                fit: BoxFit.contain,
                alignment: Alignment.center,
                filterQuality: FilterQuality.high,
                isAntiAlias: true,
                gaplessPlayback: true,
              ),
            ],
          );
        },
      ),
    );
  }
}

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import 'home_design_tokens.dart';

/// Pure RGBA scanner that detects baked-in near-black or transparent letterbox
/// bars on the outer edges of a banner image (e.g. screenshots or forced-aspect
/// crops with black top/bottom bars).
///
/// Returns a normalized `[0..1]` crop [Rect] when meaningful uniform bars
/// (>= 4px on at least one edge) are detected and the remaining artwork covers
/// at least 40% of both width and height; otherwise returns `null`.
Rect? detectBannerLetterboxCrop({
  required Uint8List rgbaBytes,
  required int width,
  required int height,
}) {
  if (width < 16 || height < 16 || rgbaBytes.length < width * height * 4) {
    return null;
  }

  bool isBarPixel(int x, int y) {
    final off = (y * width + x) * 4;
    final r = rgbaBytes[off];
    final g = rgbaBytes[off + 1];
    final b = rgbaBytes[off + 2];
    final a = rgbaBytes[off + 3];
    return a <= 12 || (r <= 18 && g <= 18 && b <= 18);
  }

  final xStep = (width ~/ 64).clamp(1, width);
  final yStep = (height ~/ 64).clamp(1, height);

  bool isBarRow(int y) {
    for (var x = 0; x < width; x += xStep) {
      if (!isBarPixel(x, y)) return false;
    }
    return isBarPixel(width - 1, y);
  }

  bool isBarCol(int x) {
    for (var y = 0; y < height; y += yStep) {
      if (!isBarPixel(x, y)) return false;
    }
    return isBarPixel(x, height - 1);
  }

  var top = 0;
  while (top < height && isBarRow(top)) {
    top++;
  }
  var bottom = height;
  while (bottom > top && isBarRow(bottom - 1)) {
    bottom--;
  }
  var left = 0;
  while (left < width && isBarCol(left)) {
    left++;
  }
  var right = width;
  while (right > left && isBarCol(right - 1)) {
    right--;
  }

  // Only trim when there is an unmistakable letterbox strip (>= 4px).
  final trimTop = top >= 4 ? (top + 1).clamp(0, height - 1) : 0;
  final trimBottom =
      (height - bottom) >= 4 ? (bottom - 1).clamp(trimTop + 1, height) : height;
  final trimLeft = left >= 4 ? (left + 1).clamp(0, width - 1) : 0;
  final trimRight =
      (width - right) >= 4 ? (right - 1).clamp(trimLeft + 1, width) : width;

  if (trimTop == 0 &&
      trimBottom == height &&
      trimLeft == 0 &&
      trimRight == width) {
    return null;
  }

  final trimmedW = trimRight - trimLeft;
  final trimmedH = trimBottom - trimTop;
  // Safety guard: never over-trim intentionally dark artwork.
  if (trimmedW < width * 0.4 || trimmedH < height * 0.4) {
    return null;
  }

  return Rect.fromLTRB(
    trimLeft / width,
    trimTop / height,
    trimRight / width,
    trimBottom / height,
  );
}

class _BannerTrimInfo {
  final double aspectRatio;
  final Rect? normalizedCrop;

  const _BannerTrimInfo({
    required this.aspectRatio,
    this.normalizedCrop,
  });
}

/// Renders a promotional or hero banner image at full uncropped visibility
/// (`BoxFit.contain`, `FilterQuality.high`), trims any baked-in black/transparent
/// letterbox strips, and reports the artwork's true aspect ratio so parent
/// carousels size the banner card to match the artwork edge-to-edge.
class PromoBannerImage extends StatelessWidget {
  static final Map<String, _BannerTrimInfo> _trimCache =
      <String, _BannerTrimInfo>{};

  static double? cachedAspectRatio(String mediaKey) =>
      _trimCache[mediaKey]?.aspectRatio;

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
  ui.Image? _decodedImage;
  _BannerTrimInfo? _trimInfo;
  bool _isAnalyzing = false;

  @override
  void initState() {
    super.initState();
    _trimInfo = PromoBannerImage._trimCache[widget.cacheKey];
    _resolveImageDimensions();
  }

  @override
  void didUpdateWidget(covariant _MeasuredBannerImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageProvider != widget.imageProvider ||
        oldWidget.cacheKey != widget.cacheKey) {
      _detachListener();
      _decodedImage?.dispose();
      _decodedImage = null;
      _isAnalyzing = false;
      _trimInfo = PromoBannerImage._trimCache[widget.cacheKey];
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

      final cloned = info.image.clone();
      final prevImg = _decodedImage;
      _decodedImage = cloned;
      prevImg?.dispose();

      final cached = PromoBannerImage._trimCache[widget.cacheKey];
      if (cached != null) {
        _applyTrimInfo(cached);
        return;
      }

      final rawRatio = width / height;
      _applyTrimInfo(_BannerTrimInfo(aspectRatio: rawRatio));
      _analyzeLetterbox(cloned, widget.cacheKey);
    });
    stream.addListener(_streamListener!);
  }

  Future<void> _analyzeLetterbox(ui.Image image, String cacheKey) async {
    if (_isAnalyzing) return;
    _isAnalyzing = true;
    final localClone = image.clone();
    try {
      final byteData = await localClone.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (byteData == null) return;
      final w = localClone.width;
      final h = localClone.height;
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      final crop = detectBannerLetterboxCrop(
        rgbaBytes: bytes,
        width: w,
        height: h,
      );
      final effectiveRatio = crop != null
          ? (w * crop.width) / (h * crop.height)
          : (w / h);
      final info = _BannerTrimInfo(
        aspectRatio: effectiveRatio,
        normalizedCrop: crop,
      );
      PromoBannerImage._trimCache[cacheKey] = info;
      if (mounted && widget.cacheKey == cacheKey) {
        _applyTrimInfo(info);
      }
    } catch (_) {
      // Fall back safely to untrimmed natural aspect ratio.
    } finally {
      localClone.dispose();
      _isAnalyzing = false;
    }
  }

  void _applyTrimInfo(_BannerTrimInfo next) {
    final prev = _trimInfo;
    final changed = prev == null ||
        (prev.aspectRatio - next.aspectRatio).abs() > 0.01 ||
        prev.normalizedCrop != next.normalizedCrop;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (changed) {
        setState(() => _trimInfo = next);
      }
      widget.onAspectRatioResolved?.call(next.aspectRatio);
    });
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
    _decodedImage?.dispose();
    _decodedImage = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final crop = _trimInfo?.normalizedCrop;
    final imgRatio = _trimInfo?.aspectRatio;
    final decoded = _decodedImage;

    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boxRatio = (constraints.maxWidth > 0 && constraints.maxHeight > 0)
              ? (constraints.maxWidth / constraints.maxHeight)
              : null;
          final needsBackdrop = boxRatio != null &&
              imgRatio != null &&
              ((boxRatio - imgRatio).abs() / imgRatio) > 0.03;

          final Widget foreground = (crop != null && decoded != null)
              ? CustomPaint(
                  key: const ValueKey('promo_banner_cropped_image'),
                  painter: _CroppedBannerPainter(
                    image: decoded,
                    normalizedCrop: crop,
                  ),
                )
              : Image(
                  key: const ValueKey('promo_banner_foreground_image'),
                  image: widget.imageProvider,
                  fit: BoxFit.contain,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                  isAntiAlias: true,
                  gaplessPlayback: true,
                );

          return Stack(
            fit: StackFit.expand,
            children: [
              if (needsBackdrop) ...[
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                    child: Transform.scale(
                      scale: 1.08,
                      child: (crop != null && decoded != null)
                          ? CustomPaint(
                              painter: _CroppedBannerPainter(
                                image: decoded,
                                normalizedCrop: crop,
                                fit: BoxFit.cover,
                                filterQuality: FilterQuality.low,
                              ),
                            )
                          : Image(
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
              foreground,
            ],
          );
        },
      ),
    );
  }
}

class _CroppedBannerPainter extends CustomPainter {
  final ui.Image image;
  final Rect normalizedCrop;
  final BoxFit fit;
  final FilterQuality filterQuality;

  const _CroppedBannerPainter({
    required this.image,
    required this.normalizedCrop,
    this.fit = BoxFit.contain,
    this.filterQuality = FilterQuality.high,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = image.width.toDouble();
    final h = image.height.toDouble();
    final src = Rect.fromLTRB(
      normalizedCrop.left * w,
      normalizedCrop.top * h,
      normalizedCrop.right * w,
      normalizedCrop.bottom * h,
    );

    final fitted = applyBoxFit(fit, src.size, size);
    final dst = Alignment.center.inscribe(fitted.destination, Offset.zero & size);
    final subSrc = Alignment.center.inscribe(fitted.source, src);

    final paint = Paint()
      ..filterQuality = filterQuality
      ..isAntiAlias = true;
    canvas.drawImageRect(image, subSrc, dst, paint);
  }

  @override
  bool shouldRepaint(covariant _CroppedBannerPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.normalizedCrop != normalizedCrop ||
        oldDelegate.fit != fit ||
        oldDelegate.filterQuality != filterQuality;
  }
}

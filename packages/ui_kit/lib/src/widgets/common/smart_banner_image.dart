import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Pure RGBA scanner that detects baked-in near-black or transparent letterbox
/// bars on the outer edges of a banner image (e.g. screenshots or forced-aspect
/// crops with black top/bottom or left/right bars).
///
/// Returns a normalized `[0..1]` crop [Rect] when meaningful uniform bars
/// (`>= 4px` on at least one edge) are detected and the remaining artwork covers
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
    // Catch both pure black and JPEG-compressed near-black letterbox bars while
    // preserving intentionally dark colored artwork (e.g. dark brown/navy).
    return a <= 12 || (r <= 24 && g <= 24 && b <= 24);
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

class _SmartBannerTrimInfo {
  final double aspectRatio;
  final Rect? normalizedCrop;

  const _SmartBannerTrimInfo({
    required this.aspectRatio,
    this.normalizedCrop,
  });
}

/// Presentation-only banner image widget that automatically detects and trims
/// baked-in black/transparent letterbox bars, renders crisp artwork without
/// dark scrims or black bands, and reports the trimmed artwork aspect ratio.
class SmartBannerImage extends StatelessWidget {
  static final Map<String, _SmartBannerTrimInfo> _trimCache =
      <String, _SmartBannerTrimInfo>{};

  static const int _maxCacheEntries = 200;

  static double? cachedAspectRatio(String mediaKey) =>
      _trimCache[mediaKey]?.aspectRatio;

  static String networkMediaKey(String url) => url.trim();

  static void _putCache(String key, _SmartBannerTrimInfo value) {
    if (_trimCache.length >= _maxCacheEntries && !_trimCache.containsKey(key)) {
      _trimCache.remove(_trimCache.keys.first);
    }
    _trimCache[key] = value;
  }

  final String? imageUrl;
  final ImageProvider? imageProvider;
  final String? cacheKey;
  final BoxFit fit;
  final bool showBlurredBackdrop;
  final ValueChanged<double>? onAspectRatioResolved;
  final Widget? placeholder;
  final Widget? errorWidget;
  final int? memCacheWidth;

  const SmartBannerImage.network({
    super.key,
    required String this.imageUrl,
    this.fit = BoxFit.contain,
    this.showBlurredBackdrop = true,
    this.onAspectRatioResolved,
    this.placeholder,
    this.errorWidget,
    this.memCacheWidth = 1080,
  })  : imageProvider = null,
        cacheKey = null;

  const SmartBannerImage.provider({
    super.key,
    required ImageProvider this.imageProvider,
    required String this.cacheKey,
    this.fit = BoxFit.contain,
    this.showBlurredBackdrop = true,
    this.onAspectRatioResolved,
    this.placeholder,
    this.errorWidget,
  })  : imageUrl = null,
        memCacheWidth = null;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final defaultPlaceholder = placeholder ??
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          ),
        );
    final defaultError = errorWidget ??
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
          ),
          child: Center(
            child: Icon(
              LucideIcons.image,
              size: 36,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
          ),
        );

    final provider = imageProvider;
    if (provider != null) {
      return _TrimmedBannerSurface(
        imageProvider: provider,
        cacheKey: cacheKey ?? provider.hashCode.toString(),
        fit: fit,
        showBlurredBackdrop: showBlurredBackdrop,
        onAspectRatioResolved: onAspectRatioResolved,
        backgroundFallback: defaultPlaceholder,
      );
    }

    final url = imageUrl?.trim() ?? '';
    if (url.isEmpty) {
      return defaultError;
    }

    return CachedNetworkImage(
      imageUrl: url,
      memCacheWidth: memCacheWidth,
      fadeInDuration: const Duration(milliseconds: 180),
      imageBuilder: (_, resolvedProvider) => _TrimmedBannerSurface(
        imageProvider: resolvedProvider,
        cacheKey: networkMediaKey(url),
        fit: fit,
        showBlurredBackdrop: showBlurredBackdrop,
        onAspectRatioResolved: onAspectRatioResolved,
        backgroundFallback: defaultPlaceholder,
      ),
      placeholder: (_, _) => defaultPlaceholder,
      errorWidget: (_, _, _) => defaultError,
    );
  }
}

class _TrimmedBannerSurface extends StatefulWidget {
  final ImageProvider imageProvider;
  final String cacheKey;
  final BoxFit fit;
  final bool showBlurredBackdrop;
  final ValueChanged<double>? onAspectRatioResolved;
  final Widget backgroundFallback;

  const _TrimmedBannerSurface({
    required this.imageProvider,
    required this.cacheKey,
    required this.fit,
    required this.showBlurredBackdrop,
    required this.backgroundFallback,
    this.onAspectRatioResolved,
  });

  @override
  State<_TrimmedBannerSurface> createState() => _TrimmedBannerSurfaceState();
}

class _TrimmedBannerSurfaceState extends State<_TrimmedBannerSurface> {
  ImageStream? _imageStream;
  ImageStreamListener? _streamListener;
  ui.Image? _decodedImage;
  _SmartBannerTrimInfo? _trimInfo;
  bool _isAnalyzing = false;

  @override
  void initState() {
    super.initState();
    _trimInfo = SmartBannerImage._trimCache[widget.cacheKey];
    _resolveImage();
  }

  @override
  void didUpdateWidget(covariant _TrimmedBannerSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageProvider != widget.imageProvider ||
        oldWidget.cacheKey != widget.cacheKey) {
      _detachListener();
      _decodedImage?.dispose();
      _decodedImage = null;
      _isAnalyzing = false;
      _trimInfo = SmartBannerImage._trimCache[widget.cacheKey];
      _resolveImage();
    }
  }

  void _resolveImage() {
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

      final cached = SmartBannerImage._trimCache[widget.cacheKey];
      if (cached != null) {
        _applyTrimInfo(cached);
        return;
      }

      final rawRatio = width / height;
      _applyTrimInfo(_SmartBannerTrimInfo(aspectRatio: rawRatio));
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
      final info = _SmartBannerTrimInfo(
        aspectRatio: effectiveRatio,
        normalizedCrop: crop,
      );
      SmartBannerImage._putCache(cacheKey, info);
      if (mounted && widget.cacheKey == cacheKey) {
        _applyTrimInfo(info);
      }
    } catch (_) {
      // Fall back cleanly to untrimmed natural aspect ratio.
    } finally {
      localClone.dispose();
      _isAnalyzing = false;
    }
  }

  void _applyTrimInfo(_SmartBannerTrimInfo next) {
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
          final boxRatio =
              (constraints.maxWidth > 0 && constraints.maxHeight > 0)
                  ? (constraints.maxWidth / constraints.maxHeight)
                  : null;
          final needsBackdrop = widget.showBlurredBackdrop &&
              widget.fit == BoxFit.contain &&
              boxRatio != null &&
              imgRatio != null &&
              ((boxRatio - imgRatio).abs() / imgRatio) > 0.03;

          final Widget foreground = (crop != null && decoded != null)
              ? CustomPaint(
                  key: const ValueKey('smart_banner_cropped_image'),
                  painter: _SmartCroppedBannerPainter(
                    image: decoded,
                    normalizedCrop: crop,
                    fit: widget.fit,
                  ),
                )
              : Image(
                  key: const ValueKey('smart_banner_foreground_image'),
                  image: widget.imageProvider,
                  fit: widget.fit,
                  alignment: Alignment.center,
                  filterQuality: FilterQuality.high,
                  isAntiAlias: true,
                  gaplessPlayback: true,
                );

          return Stack(
            fit: StackFit.expand,
            children: [
              widget.backgroundFallback,
              if (needsBackdrop)
                ClipRect(
                  child: ImageFiltered(
                    imageFilter: ui.ImageFilter.blur(sigmaX: 14, sigmaY: 14),
                    child: Transform.scale(
                      scale: 1.1,
                      child: (crop != null && decoded != null)
                          ? CustomPaint(
                              painter: _SmartCroppedBannerPainter(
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
              foreground,
            ],
          );
        },
      ),
    );
  }
}

class _SmartCroppedBannerPainter extends CustomPainter {
  final ui.Image image;
  final Rect normalizedCrop;
  final BoxFit fit;
  final FilterQuality filterQuality;

  const _SmartCroppedBannerPainter({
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
  bool shouldRepaint(covariant _SmartCroppedBannerPainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.normalizedCrop != normalizedCrop ||
        oldDelegate.fit != fit ||
        oldDelegate.filterQuality != filterQuality;
  }
}

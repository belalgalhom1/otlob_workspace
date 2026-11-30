import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Canonical color and glassmorphism tokens for [NightSkyBackground] and
/// dark-mode glass foreground surfaces layered above it.
class NightSkyTokens {
  NightSkyTokens._();

  // Sky Vertical Gradient
  static const Color skyTop = Color(0xFF040712);
  static const Color skyMiddle = Color(0xFF0B132B);
  static const Color skyBottom = Color(0xFF151C38);

  // Top-right Indigo Nebula Glow
  static const Color nebulaCore = Color(0xFF312E81);
  static const Color nebulaOuter = Color(0xFF1E1B4B);

  // Golden Crescent Moon & Star Accents
  static const Color moonHighlight = Color(0xFFFFF7D6);
  static const Color moonGold = Color(0xFFF7D678);
  static const Color moonShadowGold = Color(0xFFC88E24);
  static const Color accentGold = Color(0xFFE8B84B);

  // Glassmorphism Foreground Surface Tokens
  static const Color glassSurface = Color.fromRGBO(15, 22, 42, 0.56);
  static const Color glassSurfaceElevated = Color.fromRGBO(22, 32, 58, 0.66);
  static const Color glassBorder = Color.fromRGBO(255, 255, 255, 0.09);
  static const double glassBlurSigma = 10.0;
}

/// Reusable, standalone Dark Mode night sky backdrop rendered behind [child]
/// with pointer events disabled (`IgnorePointer`) and isolated inside a
/// `RepaintBoundary` so foreground scrolling stays at a smooth 60fps.
///
/// Features:
/// 1. Midnight navy vertical gradient (`#040712` → `#0B132B` → `#151C38`)
///    with a soft indigo nebula radial glow in the top-right corner.
/// 2. Glowing golden crescent moon (`#FFF7D6` → `#F7D678` → `#C88E24`) in the
///    top-left corner with a warm outer halo and a 7s ease-in-out float.
/// 3. ~90 twinkling stars in crisp white and warm gold (`#F7D678`), softly
///    attenuated across the center reading band for foreground legibility.
/// 4. Periodic diagonal shooting stars with fading golden-white trails.
///
/// When inactive (Light Mode or [enabled] == `false`), returns [child] directly
/// with zero canvas or ticker overhead.
class NightSkyBackground extends StatefulWidget {
  /// Foreground screen or content rendered above the night sky.
  final Widget child;

  /// Whether the night sky backdrop is active.
  /// Defaults to `Theme.of(context).brightness == Brightness.dark`.
  final bool? enabled;

  /// Whether ambient sky animations (moon float, star twinkle, shooting stars)
  /// run continuously. Defaults to `!MediaQuery.disableAnimationsOf(context)`.
  final bool? animate;

  /// Number of twinkling stars distributed across the sky canvas.
  final int starCount;

  const NightSkyBackground({
    super.key,
    required this.child,
    this.enabled,
    this.animate,
    this.starCount = 90,
  }) : assert(starCount >= 0, 'starCount must be non-negative');

  @override
  State<NightSkyBackground> createState() => _NightSkyBackgroundState();
}

class _NightSkyBackgroundState extends State<NightSkyBackground>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<double> _elapsedSeconds = ValueNotifier<double>(0.0);
  Ticker? _ticker;
  late List<_SkyStar> _stars;
  late List<_ShootingStarTrack> _shootingTracks;
  bool _isActive = false;
  bool _shouldAnimate = false;

  @override
  void initState() {
    super.initState();
    _stars = _generateStars(widget.starCount);
    _shootingTracks = _buildShootingTracks();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncLifecycle();
  }

  @override
  void didUpdateWidget(covariant NightSkyBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.starCount != widget.starCount) {
      _stars = _generateStars(widget.starCount);
    }
    _syncLifecycle();
  }

  void _syncLifecycle() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nextActive = widget.enabled ?? isDark;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final nextAnimate = nextActive && (widget.animate ?? !disableAnimations);

    _isActive = nextActive;
    _shouldAnimate = nextAnimate;

    if (nextAnimate) {
      _ticker ??= createTicker(_onTick);
      if (!_ticker!.isActive) {
        _ticker!.start();
      }
    } else {
      if (_ticker != null && _ticker!.isActive) {
        _ticker!.stop();
      }
    }
  }

  void _onTick(Duration elapsed) {
    _elapsedSeconds.value = elapsed.inMicroseconds / 1000000.0;
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _ticker = null;
    _elapsedSeconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isActive) {
      return widget.child;
    }

    final topInset = MediaQuery.paddingOf(context).top;

    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            ignoring: true,
            child: RepaintBoundary(
              child: CustomPaint(
                key: const ValueKey('night_sky_canvas'),
                painter: _NightSkyPainter(
                  elapsedSeconds: _elapsedSeconds,
                  stars: _stars,
                  shootingTracks: _shootingTracks,
                  topSafeInset: topInset,
                ),
                isComplex: true,
                willChange: _shouldAnimate,
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }

  /// Generates a deterministic, well-balanced starfield with softened opacity
  /// across the middle foreground reading zone.
  static List<_SkyStar> _generateStars(int count) {
    final rng = math.Random(4207);
    final stars = <_SkyStar>[];

    for (var i = 0; i < count; i++) {
      var x = rng.nextDouble();
      var y = rng.nextDouble();

      // Bias slightly more stars toward the upper canopy & outer edges so the
      // central content column stays serene and text remains highly legible.
      if (i < (count * 0.42).round()) {
        y = math.pow(rng.nextDouble(), 1.45).toDouble() * 0.55;
      }

      // Avoid crowding directly underneath the top-left crescent moon disc.
      if (x < 0.22 && y < 0.16) {
        x = 0.24 + rng.nextDouble() * 0.74;
      }

      final inCenterReadingBand =
          x > 0.16 && x < 0.84 && y > 0.24 && y < 0.78;

      final isGold = rng.nextDouble() < 0.34;
      final isSparkle = !inCenterReadingBand && rng.nextDouble() < 0.12;
      final radius = isSparkle
          ? 1.55 + rng.nextDouble() * 0.55
          : (inCenterReadingBand
              ? 0.65 + rng.nextDouble() * 0.55
              : 0.75 + rng.nextDouble() * 0.85);

      final minOpacity = inCenterReadingBand
          ? 0.08 + rng.nextDouble() * 0.10
          : 0.16 + rng.nextDouble() * 0.20;
      final maxOpacity = inCenterReadingBand
          ? 0.24 + rng.nextDouble() * 0.18
          : 0.52 + rng.nextDouble() * 0.40;

      stars.add(
        _SkyStar(
          nx: x,
          ny: y,
          radius: radius,
          isGold: isGold,
          hasCrossGlint: isSparkle,
          minOpacity: minOpacity,
          maxOpacity: maxOpacity,
          // Varied angular velocities (rad/s) for organic, non-synchronized twinkle.
          speed: 0.55 + rng.nextDouble() * 1.45,
          phase: rng.nextDouble() * math.pi * 2,
        ),
      );
    }

    return stars;
  }

  /// Staggered diagonal shooting star slots cycling automatically every few seconds.
  static List<_ShootingStarTrack> _buildShootingTracks() {
    return const [
      _ShootingStarTrack(
        startX: 0.86,
        startY: 0.09,
        dx: -0.44,
        dy: 0.17,
        cycleSeconds: 7.5,
        offsetSeconds: 1.8,
        activeDuration: 1.05,
        trailFraction: 0.28,
        strokeWidth: 1.5,
      ),
      _ShootingStarTrack(
        startX: 0.64,
        startY: 0.05,
        dx: -0.38,
        dy: 0.14,
        cycleSeconds: 11.2,
        offsetSeconds: 6.2,
        activeDuration: 0.92,
        trailFraction: 0.24,
        strokeWidth: 1.25,
      ),
      _ShootingStarTrack(
        startX: 0.94,
        startY: 0.22,
        dx: -0.40,
        dy: 0.15,
        cycleSeconds: 14.8,
        offsetSeconds: 11.0,
        activeDuration: 0.98,
        trailFraction: 0.25,
        strokeWidth: 1.35,
      ),
    ];
  }
}

/// Optional reusable dark glass container helper styled with [NightSkyTokens]
/// (`rgba(15, 22, 42, 0.56)`, subtle blur, and `rgba(255, 255, 255, 0.09)` border).
class NightSkyGlassSurface extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final Color? color;
  final Color? borderColor;
  final double borderWidth;
  final double blurSigma;
  final EdgeInsetsGeometry? padding;
  final bool enableBlur;

  const NightSkyGlassSurface({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.color,
    this.borderColor,
    this.borderWidth = 1.0,
    this.blurSigma = NightSkyTokens.glassBlurSigma,
    this.padding,
    this.enableBlur = true,
  });

  @override
  Widget build(BuildContext context) {
    final surface = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? NightSkyTokens.glassSurface,
        borderRadius: borderRadius,
        border: Border.all(
          color: borderColor ?? NightSkyTokens.glassBorder,
          width: borderWidth,
        ),
      ),
      child: child,
    );

    if (!enableBlur || blurSigma <= 0) {
      return ClipRRect(
        borderRadius: borderRadius,
        child: surface,
      );
    }

    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: surface,
      ),
    );
  }
}

class _SkyStar {
  final double nx;
  final double ny;
  final double radius;
  final bool isGold;
  final bool hasCrossGlint;
  final double minOpacity;
  final double maxOpacity;
  final double speed;
  final double phase;

  const _SkyStar({
    required this.nx,
    required this.ny,
    required this.radius,
    required this.isGold,
    required this.hasCrossGlint,
    required this.minOpacity,
    required this.maxOpacity,
    required this.speed,
    required this.phase,
  });
}

class _ShootingStarTrack {
  final double startX;
  final double startY;
  final double dx;
  final double dy;
  final double cycleSeconds;
  final double offsetSeconds;
  final double activeDuration;
  final double trailFraction;
  final double strokeWidth;

  const _ShootingStarTrack({
    required this.startX,
    required this.startY,
    required this.dx,
    required this.dy,
    required this.cycleSeconds,
    required this.offsetSeconds,
    required this.activeDuration,
    required this.trailFraction,
    required this.strokeWidth,
  });
}

class _NightSkyPainter extends CustomPainter {
  final ValueNotifier<double> elapsedSeconds;
  final List<_SkyStar> stars;
  final List<_ShootingStarTrack> shootingTracks;
  final double topSafeInset;

  // Cached size-dependent static gradient paints to avoid per-frame shader allocations.
  Size? _cachedSize;
  Paint? _skyGradientPaint;
  Paint? _nebulaPrimaryPaint;
  Paint? _nebulaSecondaryPaint;
  final Paint _starPaint = Paint()..isAntiAlias = true;
  final Paint _glintPaint = Paint()
    ..isAntiAlias = true
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 0.7;

  _NightSkyPainter({
    required this.elapsedSeconds,
    required this.stars,
    required this.shootingTracks,
    required this.topSafeInset,
  }) : super(repaint: elapsedSeconds);

  void _ensureStaticShaders(Size size) {
    if (_cachedSize == size && _skyGradientPaint != null) return;
    _cachedSize = size;

    final fullRect = Offset.zero & size;

    // 1. Midnight navy vertical gradient (#040712 -> #0B132B -> #151C38)
    _skyGradientPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          NightSkyTokens.skyTop,
          NightSkyTokens.skyMiddle,
          NightSkyTokens.skyBottom,
        ],
        stops: [0.0, 0.52, 1.0],
      ).createShader(fullRect);

    // Subtle indigo nebula radial glow in the top-right corner
    final nebulaCenter = Offset(size.width * 0.88, size.height * 0.09);
    final nebulaRadius = math.max(size.width, size.height) * 0.56;
    _nebulaPrimaryPaint = Paint()
      ..shader = ui.Gradient.radial(
        nebulaCenter,
        nebulaRadius,
        [
          NightSkyTokens.nebulaCore.withValues(alpha: 0.30),
          NightSkyTokens.nebulaOuter.withValues(alpha: 0.14),
          Colors.transparent,
        ],
        const [0.0, 0.48, 1.0],
      );

    final secondaryCenter = Offset(size.width * 0.72, size.height * 0.16);
    _nebulaSecondaryPaint = Paint()
      ..shader = ui.Gradient.radial(
        secondaryCenter,
        nebulaRadius * 0.62,
        [
          const Color(0xFF4338CA).withValues(alpha: 0.11),
          Colors.transparent,
        ],
        const [0.0, 1.0],
      );
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    _ensureStaticShaders(size);

    final t = elapsedSeconds.value;
    final fullRect = Offset.zero & size;

    // Layer 1: Sky Gradient + Top-Right Indigo Nebula Glow
    canvas.drawRect(fullRect, _skyGradientPaint!);
    canvas.drawRect(fullRect, _nebulaPrimaryPaint!);
    canvas.drawRect(fullRect, _nebulaSecondaryPaint!);

    // Layer 2: Twinkling Starfield
    _paintStars(canvas, size, t);

    // Layer 3: Subtle Diagonal Shooting Stars
    _paintShootingStars(canvas, size, t);

    // Layer 4: Glowing Golden Crescent Moon (top-left, 7s ease-in-out float)
    _paintCrescentMoon(canvas, size, t);
  }

  void _paintStars(Canvas canvas, Size size, double t) {
    for (final star in stars) {
      final pulse = 0.5 + 0.5 * math.sin(t * star.speed + star.phase);
      final opacity =
          star.minOpacity + (star.maxOpacity - star.minOpacity) * pulse;

      final cx = star.nx * size.width;
      final cy = star.ny * size.height;
      final baseColor =
          star.isGold ? NightSkyTokens.moonGold : const Color(0xFFF8FAFC);

      if (star.hasCrossGlint && opacity > 0.38) {
        final arm = star.radius * (2.2 + 0.8 * pulse);
        _glintPaint.color = baseColor.withValues(alpha: opacity * 0.45);
        canvas.drawLine(
          Offset(cx - arm, cy),
          Offset(cx + arm, cy),
          _glintPaint,
        );
        canvas.drawLine(
          Offset(cx, cy - arm),
          Offset(cx, cy + arm),
          _glintPaint,
        );

        _starPaint.color = baseColor.withValues(alpha: opacity * 0.22);
        canvas.drawCircle(Offset(cx, cy), star.radius * 2.1, _starPaint);
      }

      _starPaint.color = baseColor.withValues(alpha: opacity);
      canvas.drawCircle(Offset(cx, cy), star.radius, _starPaint);
    }
  }

  void _paintShootingStars(Canvas canvas, Size size, double t) {
    for (final track in shootingTracks) {
      final cycleTime = (t + track.offsetSeconds) % track.cycleSeconds;
      if (cycleTime > track.activeDuration) continue;

      final rawProgress = (cycleTime / track.activeDuration).clamp(0.0, 1.0);
      final headProgress = Curves.easeOutQuad.transform(rawProgress);
      final tailProgress = math.max(0.0, headProgress - track.trailFraction);

      // Smooth fade-in and fade-out envelope so entry/exit never pops.
      final fade = math.sin(rawProgress * math.pi).clamp(0.0, 1.0);
      if (fade <= 0.01) continue;

      final start = Offset(
        track.startX * size.width,
        track.startY * size.height,
      );
      final delta = Offset(
        track.dx * size.width,
        track.dy * size.height,
      );

      final head = start + delta * headProgress;
      final tail = start + delta * tailProgress;

      final trailPaint = Paint()
        ..strokeWidth = track.strokeWidth
        ..strokeCap = StrokeCap.round
        ..isAntiAlias = true
        ..shader = ui.Gradient.linear(
          tail,
          head,
          [
            Colors.transparent,
            NightSkyTokens.moonGold.withValues(alpha: 0.48 * fade),
            NightSkyTokens.moonHighlight.withValues(alpha: 0.92 * fade),
          ],
          const [0.0, 0.65, 1.0],
        );

      canvas.drawLine(tail, head, trailPaint);

      // Soft warm spark at the shooting star's leading tip.
      final headGlow = Paint()
        ..shader = ui.Gradient.radial(
          head,
          track.strokeWidth * 3.8,
          [
            NightSkyTokens.moonHighlight.withValues(alpha: 0.85 * fade),
            NightSkyTokens.moonGold.withValues(alpha: 0.28 * fade),
            Colors.transparent,
          ],
          const [0.0, 0.45, 1.0],
        );
      canvas.drawCircle(head, track.strokeWidth * 3.8, headGlow);
    }
  }

  void _paintCrescentMoon(Canvas canvas, Size size, double t) {
    // 7-second ease-in-out infinite vertical float cycle (±5.5px)
    const double period = 7.0;
    final cycle = (t % period) / period;
    final pingPong = cycle < 0.5 ? cycle * 2.0 : (1.0 - cycle) * 2.0;
    final eased = Curves.easeInOut.transform(pingPong);
    final floatOffsetY = (eased - 0.5) * 11.0;

    final moonRadius = (size.width * 0.056).clamp(19.0, 26.0);
    final baseX = (size.width * 0.115).clamp(38.0, 66.0);
    final baseY = (topSafeInset > 0 ? topSafeInset + 64.0 : 74.0)
        .clamp(56.0, size.height * 0.18);
    final center = Offset(baseX, baseY + floatOffsetY);

    // Soft warm outer glow halo (wide ambient + focused inner aureole)
    final outerHaloRadius = moonRadius * 3.4;
    final outerHaloPaint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        outerHaloRadius,
        [
          NightSkyTokens.moonGold.withValues(alpha: 0.16),
          NightSkyTokens.moonShadowGold.withValues(alpha: 0.06),
          Colors.transparent,
        ],
        const [0.0, 0.48, 1.0],
      );
    canvas.drawCircle(center, outerHaloRadius, outerHaloPaint);

    final innerHaloRadius = moonRadius * 1.75;
    final innerHaloPaint = Paint()
      ..shader = ui.Gradient.radial(
        center,
        innerHaloRadius,
        [
          NightSkyTokens.moonHighlight.withValues(alpha: 0.24),
          NightSkyTokens.moonGold.withValues(alpha: 0.09),
          Colors.transparent,
        ],
        const [0.0, 0.55, 1.0],
      );
    canvas.drawCircle(center, innerHaloRadius, innerHaloPaint);

    // True vector crescent via PathOperation.difference so stars shine cleanly
    // behind the concave shadow curve without any dark disc artifact.
    final outerPath = Path()
      ..addOval(Rect.fromCircle(center: center, radius: moonRadius));
    final cutoutCenter = Offset(
      center.dx + moonRadius * 0.44,
      center.dy - moonRadius * 0.22,
    );
    final cutoutPath = Path()
      ..addOval(
        Rect.fromCircle(center: cutoutCenter, radius: moonRadius * 0.86),
      );
    final crescentPath = Path.combine(
      PathOperation.difference,
      outerPath,
      cutoutPath,
    );

    final moonRect = Rect.fromCircle(center: center, radius: moonRadius);
    final crescentFill = Paint()
      ..isAntiAlias = true
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          NightSkyTokens.moonHighlight, // #FFF7D6
          NightSkyTokens.moonGold, // #F7D678
          NightSkyTokens.moonShadowGold, // #C88E24
        ],
        stops: [0.0, 0.54, 1.0],
      ).createShader(moonRect);

    canvas.drawPath(crescentPath, crescentFill);

    // Delicate luminous edge rim on the crescent contour
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..isAntiAlias = true
      ..color = NightSkyTokens.moonHighlight.withValues(alpha: 0.42);
    canvas.drawPath(crescentPath, rimPaint);
  }

  @override
  bool shouldRepaint(covariant _NightSkyPainter oldDelegate) {
    return oldDelegate.stars != stars ||
        oldDelegate.shootingTracks != shootingTracks ||
        oldDelegate.topSafeInset != topSafeInset;
  }
}

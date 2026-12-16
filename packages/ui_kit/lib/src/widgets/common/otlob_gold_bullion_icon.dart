import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A crisp, vector-rendered 3D gold bullion bar (ingot) icon used to represent
/// Otlob loyalty coins across all surfaces and sizes.
class OtlobGoldBullionIcon extends StatelessWidget {
  final double size;

  /// Optional monochrome tint for muted/empty states (e.g., empty coin history).
  /// When null, renders in full metallic 24K gold.
  final Color? monochromeColor;

  /// Whether to draw the subtle upper-right specular sparkle accent.
  final bool showSparkle;

  const OtlobGoldBullionIcon({
    super.key,
    this.size = 20,
    this.monochromeColor,
    this.showSparkle = true,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoldBullionPainter(
          monochromeColor: monochromeColor,
          showSparkle: showSparkle,
        ),
      ),
    );
  }
}

class _GoldBullionPainter extends CustomPainter {
  final Color? monochromeColor;
  final bool showSparkle;

  const _GoldBullionPainter({
    this.monochromeColor,
    required this.showSparkle,
  });

  Path _roundedPolygon(List<Offset> points, double radius) {
    final path = Path();
    final count = points.length;
    for (int i = 0; i < count; i++) {
      final prev = points[(i - 1 + count) % count];
      final curr = points[i];
      final next = points[(i + 1) % count];

      final v1 = prev - curr;
      final v2 = next - curr;
      final d1 = v1.distance;
      final d2 = v2.distance;
      final r = math.min(radius, math.min(d1, d2) * 0.35);

      final p1 = curr + (v1 / d1) * r;
      final p2 = curr + (v2 / d2) * r;

      if (i == 0) {
        path.moveTo(p1.dx, p1.dy);
      } else {
        path.lineTo(p1.dx, p1.dy);
      }
      path.quadraticBezierTo(curr.dx, curr.dy, p2.dx, p2.dy);
    }
    path.close();
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final rect = Offset.zero & size;

    // Outer bullion silhouette (classic 3D trapezoid ingot)
    final oTL = Offset(w * 0.21, h * 0.29);
    final oTR = Offset(w * 0.79, h * 0.29);
    final oBR = Offset(w * 0.94, h * 0.77);
    final oBL = Offset(w * 0.06, h * 0.77);

    // Raised flat top crown face
    final iTL = Offset(w * 0.30, h * 0.38);
    final iTR = Offset(w * 0.70, h * 0.38);
    final iBR = Offset(w * 0.79, h * 0.65);
    final iBL = Offset(w * 0.21, h * 0.65);

    final outerPath = _roundedPolygon([oTL, oTR, oBR, oBL], w * 0.065);
    final topFacePath = _roundedPolygon([iTL, iTR, iBR, iBL], w * 0.035);

    final mono = monochromeColor;
    if (mono != null) {
      // Monochrome mode for muted/empty states
      canvas.drawPath(
        outerPath,
        Paint()..color = mono.withValues(alpha: mono.a * 0.65),
      );
      canvas.drawPath(
        topFacePath,
        Paint()..color = mono,
      );
      canvas.drawPath(
        outerPath,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.8, w * 0.035)
          ..color = mono,
      );
      return;
    }

    // 1. Soft grounding shadow under ingot base
    canvas.drawOval(
      Rect.fromLTRB(w * 0.09, h * 0.74, w * 0.91, h * 0.86),
      Paint()..color = const Color(0xFF4A2C00).withValues(alpha: 0.18),
    );

    // 2. Base metallic fill clipped to the rounded outer ingot silhouette
    canvas.save();
    canvas.clipPath(outerPath);

    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFDF6B),
            Color(0xFFF3B21A),
            Color(0xFFBA7300),
          ],
        ).createShader(rect),
    );

    // 3. Left illuminated slope bevel
    final leftBevel = Path()
      ..moveTo(oTL.dx, oTL.dy)
      ..lineTo(iTL.dx, iTL.dy)
      ..lineTo(iBL.dx, iBL.dy)
      ..lineTo(oBL.dx, oBL.dy)
      ..close();
    canvas.drawPath(
      leftBevel,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFE074), Color(0xFFDF990C)],
        ).createShader(rect),
    );

    // 4. Right shaded slope bevel
    final rightBevel = Path()
      ..moveTo(oTR.dx, oTR.dy)
      ..lineTo(oBR.dx, oBR.dy)
      ..lineTo(iBR.dx, iBR.dy)
      ..lineTo(iTR.dx, iTR.dy)
      ..close();
    canvas.drawPath(
      rightBevel,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFD9900A), Color(0xFF9A5B00)],
        ).createShader(rect),
    );

    // 5. Bottom burnished front bevel
    final bottomBevel = Path()
      ..moveTo(iBL.dx, iBL.dy)
      ..lineTo(iBR.dx, iBR.dy)
      ..lineTo(oBR.dx, oBR.dy)
      ..lineTo(oBL.dx, oBL.dy)
      ..close();
    canvas.drawPath(
      bottomBevel,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFC67D00),
            Color(0xFFA76400),
            Color(0xFF8C4F00),
          ],
        ).createShader(rect),
    );

    // 6. Top edge bright gold rim bevel
    final topBevel = Path()
      ..moveTo(oTL.dx, oTL.dy)
      ..lineTo(oTR.dx, oTR.dy)
      ..lineTo(iTR.dx, iTR.dy)
      ..lineTo(iTL.dx, iTL.dy)
      ..close();
    canvas.drawPath(
      topBevel,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [Color(0xFFFFF4BD), Color(0xFFFFD859)],
        ).createShader(rect),
    );

    // 7. Flat top crown face (bright sunlit 24K gold)
    canvas.drawPath(
      topFacePath,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFFF5C3),
            Color(0xFFFFD54F),
            Color(0xFFF2AA0A),
          ],
          stops: [0.0, 0.52, 1.0],
        ).createShader(rect),
    );

    // 8. Diagonal specular metallic sheen across the top face
    canvas.save();
    canvas.clipPath(topFacePath);
    final sheenPath = Path()
      ..moveTo(w * 0.34, h * 0.34)
      ..lineTo(w * 0.50, h * 0.34)
      ..lineTo(w * 0.36, h * 0.69)
      ..lineTo(w * 0.22, h * 0.69)
      ..close();
    canvas.drawPath(
      sheenPath,
      Paint()..color = Colors.white.withValues(alpha: 0.48),
    );
    final sheenSlim = Path()
      ..moveTo(w * 0.54, h * 0.34)
      ..lineTo(w * 0.60, h * 0.34)
      ..lineTo(w * 0.46, h * 0.69)
      ..lineTo(w * 0.40, h * 0.69)
      ..close();
    canvas.drawPath(
      sheenSlim,
      Paint()..color = Colors.white.withValues(alpha: 0.26),
    );
    canvas.restore();

    // Crisp inner crown edge highlight
    canvas.drawPath(
      topFacePath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.5, w * 0.022)
        ..color = const Color(0xFFFFF8D6).withValues(alpha: 0.85),
    );

    canvas.restore();

    // 9. Crisp outer bronze-gold contour so the bar reads sharply on light & dark surfaces
    canvas.drawPath(
      outerPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(0.8, w * 0.036)
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xFF8C5300),
    );

    // 10. Subtle 4-point specular sparkle at upper-right corner
    if (showSparkle && w >= 16) {
      final cx = w * 0.84;
      final cy = h * 0.19;
      final rOuter = w * 0.105;
      final rInner = rOuter * 0.26;
      final sparkle = Path()
        ..moveTo(cx, cy - rOuter)
        ..quadraticBezierTo(cx + rInner, cy - rInner, cx + rOuter, cy)
        ..quadraticBezierTo(cx + rInner, cy + rInner, cx, cy + rOuter)
        ..quadraticBezierTo(cx - rInner, cy + rInner, cx - rOuter, cy)
        ..quadraticBezierTo(cx - rInner, cy - rInner, cx, cy - rOuter)
        ..close();
      canvas.drawPath(
        sparkle,
        Paint()..color = const Color(0xFFFFE57F),
      );
      canvas.drawCircle(
        Offset(cx, cy),
        rInner * 0.9,
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoldBullionPainter oldDelegate) {
    return oldDelegate.monochromeColor != monochromeColor ||
        oldDelegate.showSparkle != showSparkle;
  }
}

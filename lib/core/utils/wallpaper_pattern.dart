import 'dart:ui' as ui;

import 'package:flutter/material.dart';

enum WallpaperPattern { orbit, tide, facet }

class WallpaperPatternView extends StatelessWidget {
  const WallpaperPatternView({
    super.key,
    required this.motif,
    required this.colors,
    required this.ink,
    required this.intensity,
    required this.blur,
    required this.scale,
  });

  final WallpaperPattern motif;
  final List<Color> colors;
  final Color ink;
  final double intensity;
  final double blur;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final sigma = blur * 3 * scale;
    return RepaintBoundary(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: intensity == 0
            ? null
            : ImageFiltered(
                enabled: sigma > 0,
                imageFilter: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                child: CustomPaint(
                  isComplex: true,
                  painter: _PatternPainter(
                    motif,
                    ink.withValues(alpha: 0.14 * intensity),
                    scale,
                  ),
                ),
              ),
      ),
    );
  }
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter(this.motif, this.color, this.scale);

  final WallpaperPattern motif;
  final Color color;
  final double scale;

  Path _tile() => switch (motif) {
    WallpaperPattern.orbit =>
      Path()
        ..addOval(const Rect.fromLTWH(-12, -12, 24, 24))
        ..moveTo(-21, 6)
        ..cubicTo(-12, -7, 23, -15, 19, -6)
        ..cubicTo(14, 3, -20, 15, -21, 6)
        ..addOval(const Rect.fromLTWH(26, 20, 4, 4))
        ..moveTo(-33, -17)
        ..lineTo(-25, -17)
        ..moveTo(-29, -21)
        ..lineTo(-29, -13),
    WallpaperPattern.tide =>
      Path()
        ..moveTo(-29, 2)
        ..cubicTo(-9, 14, 2, -22, 25, -9)
        ..moveTo(-22, 11)
        ..cubicTo(-5, 18, 7, -13, 30, 1)
        ..moveTo(-9, 19)
        ..quadraticBezierTo(8, 6, 17, 9)
        ..addOval(const Rect.fromLTWH(-18, -17, 7, 7)),
    WallpaperPattern.facet =>
      Path()
        ..moveTo(-16, 0)
        ..lineTo(-5, -18)
        ..lineTo(17, -9)
        ..lineTo(8, 12)
        ..lineTo(-12, 17)
        ..close()
        ..moveTo(-5, -18)
        ..lineTo(8, 12)
        ..lineTo(-16, 0)
        ..moveTo(23, 13)
        ..lineTo(31, 18)
        ..lineTo(27, 24)
        ..moveTo(-33, -7)
        ..lineTo(-29, -15),
  };

  @override
  void paint(Canvas canvas, Size size) {
    final tile = _tile();
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(scale);
    for (var row = 0; row * 76 < size.height / scale + 40; row++) {
      canvas.save();
      canvas.translate(row.isEven ? 0 : 50, row * 76.0);
      for (var x = 0; x < size.width / scale + 40; x += 100) {
        canvas.drawPath(tile, paint);
        canvas.translate(100, 0);
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      motif != old.motif || color != old.color || scale != old.scale;
}

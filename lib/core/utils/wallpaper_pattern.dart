import 'dart:ui' as ui;

import 'package:flutter/material.dart';

enum WallpaperPattern { orbit, tide, facet }

class WallpaperPatternView extends StatefulWidget {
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
  State<WallpaperPatternView> createState() => _WallpaperPatternViewState();
}

class _WallpaperPatternViewState extends State<WallpaperPatternView> {
  ui.Image? _image;
  (WallpaperPattern, double, double)? _key;

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final density = (MediaQuery.devicePixelRatioOf(context) * widget.scale)
        .clamp(0.5, 4.0);
    final key = (widget.motif, widget.blur, density);
    if (_key != key) {
      final next = _rasterize(density);
      _image?.dispose();
      _image = next;
      _key = key;
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: widget.colors,
        ),
      ),
      child: widget.intensity == 0
          ? null
          : CustomPaint(
              willChange: true,
              painter: _PatternPainter(
                _image!,
                widget.ink.withValues(alpha: 0.14 * widget.intensity),
                widget.scale,
              ),
            ),
    );
  }

  ui.Image _rasterize(double density) {
    final width = (100 * density).ceil();
    final height = (152 * density).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(width / 100, height / 152);
    final tile = _tile();
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.4;
    if (widget.blur > 0) {
      paint.maskFilter = MaskFilter.blur(BlurStyle.normal, widget.blur * 3);
    }
    for (final offset in const [
      Offset.zero,
      Offset(100, 0),
      Offset(50, 76),
      Offset(0, 152),
      Offset(100, 152),
    ]) {
      canvas.drawPath(tile.shift(offset), paint);
    }
    final picture = recorder.endRecording();
    try {
      return picture.toImageSync(width, height);
    } finally {
      picture.dispose();
    }
  }

  Path _tile() => switch (widget.motif) {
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
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter(this.image, this.color, this.scale);

  final ui.Image image;
  final Color color;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = Matrix4.identity()
      ..scaleByDouble(
        100 * scale / image.width,
        152 * scale / image.height,
        1,
        1,
      );
    final shader = ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      matrix.storage,
    );
    try {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = shader
          ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn),
      );
    } finally {
      shader.dispose();
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      image != old.image || color != old.color || scale != old.scale;
}

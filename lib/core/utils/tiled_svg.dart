import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

class TiledSvgPattern extends StatefulWidget {
  final String asset;
  final Color color;
  final double opacity;
  final double tileSize;

  const TiledSvgPattern({
    super.key,
    required this.asset,
    required this.color,
    this.opacity = 0.12,
    this.tileSize = 120,
  });

  static void clearCache() => _TiledSvgPatternState.clearCache();

  @override
  State<TiledSvgPattern> createState() => _TiledSvgPatternState();
}

class _TiledSvgPatternState extends State<TiledSvgPattern> {
  static const int _byteBudget = 8 * 1024 * 1024;
  static final _cache = <(String, int), ui.Image>{};
  static final _pending = <(String, int), _TileRasterization>{};
  static int _cachedBytes = 0;

  ui.Image? _image;
  double _dpr = 1;
  (String, int)? _requested;
  int _generation = 0;

  static void clearCache() {
    for (final image in _cache.values) {
      image.dispose();
    }
    _cache.clear();
    _pending.clear();
    _cachedBytes = 0;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1;
    _resolve();
  }

  @override
  void didUpdateWidget(TiledSvgPattern old) {
    super.didUpdateWidget(old);
    if (old.asset != widget.asset || old.tileSize != widget.tileSize) {
      _resolve();
    }
  }

  Future<void> _resolve() async {
    final px = (widget.tileSize * _dpr).clamp(1, 4096).round();
    final key = (widget.asset, px);
    if (_requested == key) return;
    _requested = key;
    final generation = ++_generation;
    try {
      final image = await _acquire(key);
      if (!mounted || generation != _generation) {
        image.dispose();
        return;
      }
      final previous = _image;
      setState(() => _image = image);
      _disposeAfterPaint(previous);
    } catch (_) {
      if (generation == _generation) _requested = null;
    }
  }

  static Future<ui.Image> _acquire((String, int) key) async {
    final cached = _cache.remove(key);
    if (cached != null) {
      _cache[key] = cached;
      return cached.clone();
    }

    final load = _pending.putIfAbsent(
      key,
      () => _TileRasterization(_rasterize(key.$1, key.$2)),
    );
    load.waiters++;
    ui.Image? raster;
    try {
      raster = await load.future;
      if (identical(_pending[key], load) && !_cache.containsKey(key)) {
        _remember(key, raster);
      }
      return raster.clone();
    } finally {
      if (--load.waiters == 0) {
        if (identical(_pending[key], load)) _pending.remove(key);
        raster?.dispose();
      }
    }
  }

  static int _bytes(ui.Image image) => 4 * image.width * image.height;

  static void _remember((String, int) key, ui.Image image) {
    final size = _bytes(image);
    if (size > _byteBudget) return;
    while (_cachedBytes + size > _byteBudget) {
      final oldest = _cache.remove(_cache.keys.first)!;
      _cachedBytes -= _bytes(oldest);
      oldest.dispose();
    }
    _cache[key] = image.clone();
    _cachedBytes += size;
  }

  void _disposeAfterPaint(ui.Image? image) {
    if (image == null) return;
    SchedulerBinding.instance.addPostFrameCallback((_) => image.dispose());
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    _disposeAfterPaint(_image);
    _image = null;
    super.dispose();
  }

  static Future<ui.Image> _rasterize(String asset, int px) async {
    final info = await vg.loadPicture(SvgAssetLoader(asset), null);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final size = info.size;
    if (size.width > 0 && size.height > 0) {
      canvas.scale(px / size.width, px / size.height);
    }
    canvas.drawPicture(info.picture);
    final picture = recorder.endRecording();
    try {
      return await picture.toImage(px, px);
    } finally {
      info.picture.dispose();
      picture.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) return const SizedBox.expand();
    return CustomPaint(
      size: Size.infinite,
      painter: _PatternPainter(
        image: image,
        color: widget.color.withValues(alpha: widget.opacity),
        tileSize: widget.tileSize,
        dpr: _dpr,
      ),
    );
  }
}

class _TileRasterization {
  _TileRasterization(this.future);

  final Future<ui.Image> future;
  int waiters = 0;
}

class _PatternPainter extends CustomPainter {
  final ui.Image image;
  final Color color;
  final double tileSize;
  final double dpr;

  const _PatternPainter({
    required this.image,
    required this.color,
    required this.tileSize,
    required this.dpr,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = 1 / dpr;
    final matrix = Matrix4.identity()..scaleByDouble(s, s, 1, 1);
    final paint = Paint()
      ..shader = ImageShader(
        image,
        TileMode.repeated,
        TileMode.repeated,
        matrix.storage,
      )
      ..colorFilter = ColorFilter.mode(color, BlendMode.srcIn);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.image != image ||
      old.color != color ||
      old.tileSize != tileSize ||
      old.dpr != dpr;
}

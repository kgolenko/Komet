import 'dart:async';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:lottie/lottie.dart';

import '../../core/media/rlottie/rlottie.dart';

class LottieLoadGovernor {
  LottieLoadGovernor._() {
    _budgetMs = _resolveBudgetMs();
    _avgMs = _budgetMs;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static final LottieLoadGovernor instance = LottieLoadGovernor._();

  final ValueNotifier<bool> throttled = ValueNotifier(false);
  double _budgetMs = 1000 / 60;
  double _avgMs = 1000 / 60;

  static double _resolveBudgetMs() {
    final displays = ui.PlatformDispatcher.instance.displays;
    var hz = displays.isEmpty ? 60.0 : displays.first.refreshRate;
    if (!hz.isFinite || hz < 30) hz = 60;
    return 1000 / hz;
  }

  void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final build = t.buildDuration.inMicroseconds;
      final raster = t.rasterDuration.inMicroseconds;
      final ms = (build > raster ? build : raster) / 1000.0;
      _avgMs = _avgMs * 0.6 + ms * 0.4;
    }
    final enterMs = _budgetMs * 1.5;
    final exitMs = _budgetMs * 0.8;
    if (!throttled.value && _avgMs > enterMs) {
      throttled.value = true;
    } else if (throttled.value && _avgMs < exitMs) {
      throttled.value = false;
    }
  }
}

class LottieScrollScope extends StatefulWidget {
  const LottieScrollScope({
    super.key,
    required this.isScrolling,
    required this.child,
  });

  final ValueListenable<bool> isScrolling;
  final Widget child;

  @override
  State<LottieScrollScope> createState() => _LottieScrollScopeState();
}

class _LottieScrollScopeState extends State<LottieScrollScope> {
  static const _maxPlaying = 6;
  final _players = <_LottiePlayerState>{};
  bool _scheduled = false;

  void schedule() {
    if (_scheduled || !mounted) return;
    _scheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final visible = _players.where((player) => player._visible).toList()
        ..sort(
          (a, b) => (a._permitted ? 0 : 1).compareTo(b._permitted ? 0 : 1),
        );
      final next = visible.take(_maxPlaying).toSet();
      final visiblePlayers = visible.toSet();
      for (final player in _players) {
        player._setVisibility(
          visiblePlayers.contains(player),
          next.contains(player),
        );
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    schedule();
    return _LottieGridScope(
      owner: this,
      isScrolling: widget.isScrolling,
      child: NotificationListener<LayoutChangedNotification>(
        onNotification: (_) {
          schedule();
          return false;
        },
        child: NotificationListener<ScrollNotification>(
          onNotification: (_) {
            schedule();
            return false;
          },
          child: widget.child,
        ),
      ),
    );
  }
}

class _LottieGridScope extends InheritedWidget {
  const _LottieGridScope({
    required this.owner,
    required this.isScrolling,
    required super.child,
  });

  final _LottieScrollScopeState owner;
  final ValueListenable<bool> isScrolling;

  static _LottieGridScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LottieGridScope>();

  @override
  bool updateShouldNotify(_LottieGridScope oldWidget) =>
      !identical(oldWidget.isScrolling, isScrolling);
}

class LottieHoldScope extends InheritedWidget {
  final ValueListenable<bool> isHeld;

  const LottieHoldScope({
    super.key,
    required this.isHeld,
    required super.child,
  });

  static ValueListenable<bool>? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LottieHoldScope>()?.isHeld;

  @override
  bool updateShouldNotify(LottieHoldScope oldWidget) =>
      !identical(oldWidget.isHeld, isHeld);
}

class LottiePlayer extends StatefulWidget {
  final String lottieUrl;
  final String? fallbackUrl;
  final double? size;
  final int? memCacheWidth;
  final bool shimmer;
  final bool eager;
  final bool animate;
  final bool repeat;
  final VoidCallback? onCompleted;

  const LottiePlayer({
    super.key,
    required this.lottieUrl,
    this.fallbackUrl,
    this.size,
    this.memCacheWidth,
    this.shimmer = true,
    this.eager = false,
    this.animate = true,
    this.repeat = true,
    this.onCompleted,
  });

  @override
  State<LottiePlayer> createState() => _LottiePlayerState();
}

class _LottiePlayerState extends State<LottiePlayer>
    with SingleTickerProviderStateMixin {
  static const int _leadFrames = 6;
  static const double _slowSpeed = 0.5;
  static const double _rampMs = 200.0;

  final ValueNotifier<int> _frameIndex = ValueNotifier(0);
  late final Ticker _ticker;
  late final bool _native;
  RlottieClip? _clip;
  _LottieScrollScopeState? _grid;
  ScrollPosition? _viewportPosition;
  bool _visibilityScheduled = false;
  bool _permitted = false;
  bool _inViewport = false;
  bool _tickerEnabled = true;
  int _generation = 0;
  ValueNotifier<bool>? _cancellation;
  ValueListenable<bool>? _scrollState;
  ValueListenable<bool>? _holdState;
  int? _px;
  bool _started = false;
  bool _showedFrames = false;
  bool _completed = false;
  Timer? _deferTimer;
  Timer? _fallbackCompletionTimer;

  static const Duration _maxLoadDefer = Duration(milliseconds: 700);

  double _speed = 1.0;
  double _targetSpeed = 1.0;
  double _playheadMs = 0.0;
  double? _lastElapsedMs;

  bool get _isScrolling => _scrollState?.value ?? false;
  bool get _isHeld => _holdState?.value ?? false;
  bool get _tracksVisibility => _grid != null || _viewportPosition != null;
  bool get _canPlay => _tickerEnabled && (!_tracksVisibility || _permitted);
  bool get _canShowPoster =>
      _tickerEnabled &&
      _grid != null &&
      _inViewport &&
      !_permitted &&
      (widget.fallbackUrl?.isEmpty ?? true);
  bool get _canPresent => _canPlay || _canShowPoster;
  bool get _canLoad =>
      _canPresent &&
      !_isScrolling &&
      !_isHeld &&
      (widget.eager || !LottieLoadGovernor.instance.throttled.value);

  @override
  void initState() {
    super.initState();
    _native = RlottieEngine.instance.available;
    if (!_native) Lottie.cache.maximumSize = 64;
    _ticker = createTicker(_onTick);
    LottieLoadGovernor.instance.throttled.addListener(_onGateChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = _LottieGridScope.of(context);
    if (!identical(_grid, scope?.owner)) {
      _grid?._players.remove(this);
      _grid?.schedule();
      _grid = scope?.owner;
      _grid?._players.add(this);
      _permitted = false;
      _inViewport = false;
      _resetRequest();
    }
    final position = _grid == null
        ? Scrollable.maybeOf(context)?.position
        : null;
    if (!identical(position, _viewportPosition)) {
      _viewportPosition?.removeListener(_scheduleViewportCheck);
      _viewportPosition = position;
      _viewportPosition?.addListener(_scheduleViewportCheck);
      _permitted = false;
      _inViewport = false;
      _resetRequest();
    }
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    if (!_tickerEnabled) _resetRequest();
    _grid?.schedule();
    final state = scope?.isScrolling;
    if (!identical(state, _scrollState)) {
      _scrollState?.removeListener(_onGateChanged);
      _scrollState = state;
      _scrollState?.addListener(_onGateChanged);
    }
    final hold = LottieHoldScope.of(context);
    if (!identical(hold, _holdState)) {
      _holdState?.removeListener(_onGateChanged);
      _holdState = hold;
      _holdState?.addListener(_onGateChanged);
    }
  }

  @override
  void didUpdateWidget(LottiePlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.lottieUrl != widget.lottieUrl ||
        oldWidget.size != widget.size ||
        (_grid != null && oldWidget.fallbackUrl != widget.fallbackUrl)) {
      _resetRequest();
    } else if (oldWidget.animate != widget.animate ||
        oldWidget.repeat != widget.repeat) {
      _resetPlayback();
      final clip = _clip;
      if (clip != null) _maybeStartTicker(clip);
    }
  }

  @override
  void dispose() {
    _deferTimer?.cancel();
    _fallbackCompletionTimer?.cancel();
    LottieLoadGovernor.instance.throttled.removeListener(_onGateChanged);
    _scrollState?.removeListener(_onGateChanged);
    _holdState?.removeListener(_onGateChanged);
    _viewportPosition?.removeListener(_scheduleViewportCheck);
    _grid?._players.remove(this);
    _grid?.schedule();
    _ticker.dispose();
    _releaseClip();
    _frameIndex.dispose();
    super.dispose();
  }

  void _scheduleViewportCheck() {
    if (_visibilityScheduled || _viewportPosition == null) return;
    _visibilityScheduled = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _visibilityScheduled = false;
      if (mounted && _viewportPosition != null) {
        final visible = _visible;
        _setVisibility(visible, visible);
      }
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  bool get _visible {
    if (!_tickerEnabled || (_grid != null && _isHeld) || !mounted) {
      return false;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    var area = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    RenderObject child = box;
    for (var parent = child.parent; parent != null; parent = child.parent) {
      if (parent is RenderOffstage && parent.offstage ||
          parent is RenderSliverOffstage && parent.offstage) {
        return false;
      }
      final clip = parent.describeApproximatePaintClip(child);
      if (clip != null) {
        area = area.intersect(
          MatrixUtils.transformRect(parent.getTransformTo(null), clip),
        );
        if (area.isEmpty) return false;
      }
      child = parent;
    }
    final view = View.of(context);
    return area.overlaps(
      Offset.zero & (view.physicalSize / view.devicePixelRatio),
    );
  }

  void _setVisibility(bool visible, bool permitted) {
    if (_inViewport == visible && _permitted == permitted) return;
    setState(() {
      _inViewport = visible;
      _permitted = permitted;
      _resetRequest();
    });
  }

  void _resetRequest() {
    _resetPlayback();
    _releaseClip();
    _deferTimer?.cancel();
    _deferTimer = null;
    _started = false;
    _showedFrames = false;
    _speed = 1;
    _targetSpeed = _isScrolling ? _slowSpeed : 1;
  }

  void _releaseClip() {
    _generation++;
    _cancellation?.value = true;
    _cancellation = null;
    final clip = _clip;
    if (clip != null) {
      clip.ready.removeListener(_onReady);
      RlottieEngine.instance.release(clip);
      _clip = null;
    }
  }

  void _onTick(Duration elapsed) {
    final clip = _clip;
    if (clip == null || clip.frameCount <= 1) return;
    final periodMs = clip.durationMs;
    if (periodMs <= 0) return;

    final nowMs = elapsed.inMicroseconds / 1000.0;
    final last = _lastElapsedMs;
    _lastElapsedMs = nowMs;
    if (last == null) return;
    var dt = nowMs - last;
    if (dt < 0) dt = 0;
    if (dt > 64) dt = 64;

    if (_speed != _targetSpeed) {
      final step = dt / _rampMs * (1.0 - _slowSpeed);
      final diff = _targetSpeed - _speed;
      _speed = diff.abs() <= step ? _targetSpeed : _speed + step * diff.sign;
    }

    final nextPlayhead = _playheadMs + dt * _speed;
    if (!widget.repeat && nextPlayhead >= periodMs) {
      _playheadMs = periodMs.toDouble();
      if (_frameIndex.value != clip.frameCount - 1) {
        _frameIndex.value = clip.frameCount - 1;
      }
      _completePlayback();
      return;
    }

    _playheadMs = widget.repeat ? nextPlayhead % periodMs : nextPlayhead;
    final t = _playheadMs / periodMs;
    final index = (t * (clip.frameCount - 1)).round().clamp(
      0,
      clip.frameCount - 1,
    );
    if (index != _frameIndex.value) _frameIndex.value = index;
  }

  void _onGateChanged() {
    if (!mounted) return;
    _grid?.schedule();
    _targetSpeed = _isScrolling ? _slowSpeed : 1.0;
    final clip = _clip;
    if (clip != null) {
      _maybeStartTicker(clip);
    } else if (_canLoad && !_started) {
      _startLoad();
    }
  }

  void _onReady() {
    if (!mounted) return;
    final clip = _clip;
    if (clip != null) _maybeStartTicker(clip);
    if (mounted) setState(() {});
  }

  void _maybeStartTicker(RlottieClip clip) {
    if (!_canPlay || !widget.animate || _completed) return;
    if (clip.frameCount <= 1) {
      if (!widget.repeat && clip.ready.value > 0) _completePlayback();
      return;
    }
    final lead = clip.frameCount < _leadFrames ? clip.frameCount : _leadFrames;
    if (clip.ready.value >= lead && !_ticker.isActive) {
      _lastElapsedMs = null;
      _ticker.start();
    }
  }

  void _resetPlayback() {
    _ticker.stop();
    _fallbackCompletionTimer?.cancel();
    _fallbackCompletionTimer = null;
    _completed = false;
    _playheadMs = 0;
    _lastElapsedMs = null;
    if (_frameIndex.value != 0) _frameIndex.value = 0;
  }

  void _completePlayback() {
    if (_completed) return;
    _completed = true;
    _ticker.stop();
    _fallbackCompletionTimer?.cancel();
    _fallbackCompletionTimer = null;
    final callback = widget.onCompleted;
    if (callback == null) return;
    final generation = _generation;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _generation) callback();
    });
  }

  void _scheduleFallbackCompletion(Duration duration) {
    if (!widget.animate || widget.repeat || _completed) return;
    _fallbackCompletionTimer ??= Timer(duration, _completePlayback);
  }

  void _ensure(double box) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final raw = (box * dpr.clamp(1.0, 2.0)).clamp(96.0, 384.0);
    final px = (raw / 32).ceil() * 32;
    if (px != _px) {
      _resetRequest();
      _px = px;
    }
    if (_started || !_canPresent) return;
    if (_canLoad) {
      _startLoad();
    } else if (!_isScrolling && !_isHeld) {
      _deferTimer ??= Timer(_maxLoadDefer, _forceDeferredLoad);
    }
  }

  void _forceDeferredLoad() {
    _deferTimer = null;
    if (mounted &&
        _canPresent &&
        !_started &&
        _clip == null &&
        !_isScrolling &&
        !_isHeld) {
      _startLoad();
    }
  }

  void _startLoad() {
    final px = _px;
    if (_started || px == null || !_canPresent || !_native) return;
    _deferTimer?.cancel();
    _deferTimer = null;
    _started = true;
    final generation = _generation;
    final cancellation = ValueNotifier(false);
    _cancellation = cancellation;
    unawaited(
      RlottieEngine.instance
          .acquire(
            widget.lottieUrl,
            px,
            cancellation: cancellation,
            firstFrameOnly: _canShowPoster,
          )
          .then((clip) {
            if (clip == null) return;
            if (!mounted || generation != _generation || !_canPresent) {
              RlottieEngine.instance.release(clip);
              return;
            }
            clip.ready.addListener(_onReady);
            setState(() => _clip = clip);
            _maybeStartTicker(clip);
          })
          .whenComplete(() {
            if (identical(_cancellation, cancellation)) _cancellation = null;
            cancellation.dispose();
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    _scheduleViewportCheck();
    if (_grid == null) {
      if (!_canPlay) return _staticFallback(size ?? 96, waiting: false);
      if (!_native) return _nativeFallback(size);
    }
    final child = size == null
        ? LayoutBuilder(
            builder: (_, constraints) => _buildFrame(
              constraints.hasBoundedWidth
                  ? constraints.biggest.shortestSide
                  : 96.0,
            ),
          )
        : _buildFrame(size);
    return _grid == null ? child : SizeChangedLayoutNotifier(child: child);
  }

  Widget _buildFrame(double box) {
    if (!_canPresent) return _staticFallback(box, waiting: false);
    if (!_native) return _nativeFallback(box, poster: _canShowPoster);
    _ensure(box);
    final clip = _clip;
    if (clip == null ||
        clip.ready.value == 0 ||
        (_isScrolling && !_showedFrames)) {
      return _staticFallback(box);
    }
    _showedFrames = true;
    return ValueListenableBuilder<int>(
      valueListenable: _frameIndex,
      builder: (_, index, _) => RawImage(
        image: clip.frameAt(index),
        width: box,
        height: box,
        fit: BoxFit.contain,
      ),
    );
  }

  Widget _nativeFallback(double? box, {bool poster = false}) {
    final generation = _generation;
    return Lottie.network(
      widget.lottieUrl,
      key: ValueKey(widget.lottieUrl),
      width: box,
      height: box,
      fit: BoxFit.contain,
      frameRate: FrameRate.max,
      animate: widget.animate && !poster,
      repeat: widget.repeat,
      onLoaded: (composition) {
        if (!poster && mounted && generation == _generation) {
          _scheduleFallbackCompletion(composition.duration);
        }
      },
      errorBuilder: (context, _, _) => _staticFallback(box ?? 96.0),
    );
  }

  Widget _staticFallback(double box, {bool waiting = true}) {
    final url = widget.fallbackUrl ?? '';
    if (url.isEmpty) {
      return widget.shimmer && waiting
          ? LottieShimmer(size: box)
          : SizedBox(width: box, height: box);
    }
    return CachedNetworkImage(
      imageUrl: url,
      width: box,
      height: box,
      fit: BoxFit.contain,
      memCacheWidth:
          widget.memCacheWidth ??
          (box * MediaQuery.devicePixelRatioOf(context)).round().clamp(96, 512),
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => waiting && widget.shimmer
          ? LottieShimmer(size: box)
          : SizedBox(width: box, height: box),
      errorWidget: (_, _, _) => SizedBox(width: box, height: box),
    );
  }
}

class LottieImage extends StatelessWidget {
  final String? url;
  final String? lottieUrl;
  final double? size;
  final int? memCacheWidth;
  final bool shimmer;
  final bool eager;
  final bool animate;
  final bool repeat;
  final VoidCallback? onCompleted;

  const LottieImage({
    super.key,
    this.url,
    this.lottieUrl,
    this.size,
    this.memCacheWidth,
    this.shimmer = true,
    this.eager = false,
    this.animate = true,
    this.repeat = true,
    this.onCompleted,
  });

  @override
  Widget build(BuildContext context) {
    if (lottieUrl != null && lottieUrl!.isNotEmpty) {
      return LottiePlayer(
        lottieUrl: lottieUrl!,
        fallbackUrl: url,
        size: size,
        memCacheWidth: memCacheWidth,
        shimmer: shimmer,
        eager: eager,
        animate: animate,
        repeat: repeat,
        onCompleted: onCompleted,
      );
    }
    return _static(context);
  }

  Widget _static(BuildContext context) {
    final src = url ?? '';
    if (src.isEmpty) return SizedBox(width: size, height: size);
    return CachedNetworkImage(
      imageUrl: src,
      width: size,
      height: size,
      fit: BoxFit.contain,
      memCacheWidth:
          memCacheWidth ??
          (((size ?? 160) * MediaQuery.devicePixelRatioOf(context))
              .round()
              .clamp(96, 512)),
      fadeInDuration: const Duration(milliseconds: 120),
      placeholder: (_, _) => shimmer
          ? LottieShimmer(size: size)
          : SizedBox(width: size, height: size),
      errorWidget: (_, _, _) => SizedBox(width: size, height: size),
    );
  }
}

class LottieShimmer extends StatefulWidget {
  final double? size;

  const LottieShimmer({super.key, this.size});

  @override
  State<LottieShimmer> createState() => _LottieShimmerState();
}

class _LottieShimmerState extends State<LottieShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context).colorScheme.onSurfaceVariant;
    final box = widget.size;
    final inset = box == null ? 2.0 : box * 0.06;
    final radius = box == null ? 8.0 : (box * 0.2).clamp(6.0, 26.0);
    return SizedBox(
      width: box,
      height: box,
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) => DecoratedBox(
            decoration: BoxDecoration(
              color: base.withValues(alpha: 0.12 + 0.16 * _controller.value),
              borderRadius: BorderRadius.circular(radius),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

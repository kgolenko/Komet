import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

class _ChatFrameBoundary extends RepaintBoundary {
  const _ChatFrameBoundary({super.key, required super.child});

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _ChatFrame();
}

class _ChatFrame extends RenderRepaintBoundary {
  ui.Image? captureLastPaint() {
    final painted = layer;
    if (painted is! OffsetLayer || !hasSize || size.isEmpty) return null;
    return painted.toImageSync(Offset.zero & size);
  }
}

class ChatPaneTransition extends StatefulWidget {
  const ChatPaneTransition({
    super.key,
    required this.boundaryKey,
    required this.chatId,
    required this.child,
  });

  final GlobalKey boundaryKey;
  final int chatId;
  final Widget child;

  @override
  State<ChatPaneTransition> createState() => _ChatPaneTransitionState();
}

class _ChatPaneTransitionState extends State<ChatPaneTransition> {
  static final _outgoing = Expando<_ChatPaneTransitionState>();
  PageStorageBucket? _bucket;
  _ChatFrame? _boundary;
  ui.Image? _previous;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final bucket = PageStorage.maybeOf(context);
    if (bucket == null || bucket == _bucket) return;
    _bucket = bucket;
    final old = _outgoing[bucket];
    _outgoing[bucket] = null;
    if (old == null ||
        old.widget.chatId == widget.chatId ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    final boundary = old._boundary;
    if (boundary == null) return;
    try {
      _previous = boundary.captureLastPaint();
    } catch (_) {
      _previous = null;
    }
  }

  @override
  void deactivate() {
    final bucket = _bucket;
    final boundary = widget.boundaryKey.currentContext?.findRenderObject();
    if (bucket != null && boundary is _ChatFrame) {
      _boundary = boundary;
      _outgoing[bucket] = this;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_outgoing[bucket] == this) _outgoing[bucket] = null;
        _boundary = null;
      });
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _previous?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _ChatFrameBoundary(
      key: widget.boundaryKey,
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_previous case final image?)
            IgnorePointer(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 1, end: 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 150),
                onEnd: () {
                  setState(() => _previous = null);
                  image.dispose();
                },
                builder: (_, opacity, child) =>
                    Opacity(opacity: opacity, child: child),
                child: RawImage(image: image, fit: BoxFit.fill),
              ),
            ),
        ],
      ),
    );
  }
}

class MessageEntrance extends StatefulWidget {
  const MessageEntrance({
    super.key,
    required this.animate,
    required this.child,
  });

  final bool animate;
  final Widget child;

  @override
  State<MessageEntrance> createState() => _MessageEntranceState();
}

class _MessageEntranceState extends State<MessageEntrance> {
  late final bool _animate = widget.animate;

  @override
  Widget build(BuildContext context) {
    if (!_animate || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 10 * (1 - value)),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

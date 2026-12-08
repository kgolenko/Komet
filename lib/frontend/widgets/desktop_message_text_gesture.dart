import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'selectable_message_text.dart';

RenderSelectableTextHitArea? selectableMessageTextAt(
  Offset position,
  int viewId,
) {
  final hit = HitTestResult();
  WidgetsBinding.instance.hitTestInView(hit, position, viewId);
  for (final entry in hit.path) {
    final target = entry.target;
    if (target is RenderSelectableTextHitArea) return target;
  }
  return null;
}

bool allowsMessageSwipe(PointerDownEvent event) =>
    !isDesktopMessagePointer(event.kind) ||
    selectableMessageTextAt(event.position, event.viewId) == null;

class DesktopMessageTextGesture extends StatefulWidget {
  final bool Function() enabled;
  final void Function(
    PointerDownEvent event,
    RenderSelectableTextHitArea area,
    MessageTextSelectionGranularity granularity,
  )
  onStart;
  final ValueChanged<MessageTextSelectionDrag> onUpdate;
  final VoidCallback onTextTap;
  final Widget child;

  const DesktopMessageTextGesture({
    super.key,
    required this.enabled,
    required this.onStart,
    required this.onUpdate,
    required this.onTextTap,
    required this.child,
  });

  @override
  State<DesktopMessageTextGesture> createState() =>
      _DesktopMessageTextGestureState();
}

class _DesktopMessageTextGestureState extends State<DesktopMessageTextGesture> {
  PointerDownEvent? _down;
  RenderSelectableTextHitArea? _area;
  PointerDownEvent? _lastClick;
  RenderSelectableTextHitArea? _lastClickArea;
  int _clickCount = 0;
  bool _started = false;
  bool _moved = false;

  void _onDown(PointerDownEvent event) {
    if (_down != null) return;
    final area =
        isDesktopMessagePointer(event.kind) &&
            event.buttons == kPrimaryMouseButton &&
            widget.enabled()
        ? selectableMessageTextAt(event.position, event.viewId)
        : null;
    if (area == null) {
      _lastClick = null;
      return;
    }

    final lastClick = _lastClick;
    final repeated =
        lastClick != null &&
        identical(_lastClickArea, area) &&
        event.device == lastClick.device &&
        event.timeStamp - lastClick.timeStamp <= kDoubleTapTimeout &&
        (event.position - lastClick.position).distance <= kDoubleTapTouchSlop;
    _clickCount = repeated && _clickCount < 3 ? _clickCount + 1 : 1;
    _down = event;
    _area = area;
    if (_clickCount == 1) return;
    _started = true;
    widget.onStart(
      event,
      area,
      _clickCount == 2
          ? MessageTextSelectionGranularity.word
          : MessageTextSelectionGranularity.paragraph,
    );
  }

  void _onMove(PointerMoveEvent event) {
    final down = _down;
    final area = _area;
    if (down == null ||
        area == null ||
        event.pointer != down.pointer ||
        event.buttons & kPrimaryMouseButton == 0) {
      return;
    }
    _moved =
        _moved ||
        (event.position - down.position).distance > kPrecisePointerHitSlop;
    if (!_moved) return;
    _lastClick = null;
    if (!_started) {
      if (!widget.enabled() || !area.attached) return;
      _started = true;
      widget.onStart(down, area, MessageTextSelectionGranularity.character);
    }
    widget.onUpdate((position: event.position, active: true));
  }

  void _onUp(PointerUpEvent event) {
    final down = _down;
    if (down == null || event.pointer != down.pointer) return;
    if (!_moved) {
      _lastClick = down;
      _lastClickArea = _area;
    }
    if (_started) {
      widget.onUpdate((
        position: _moved ? event.position : null,
        active: false,
      ));
    } else if (!_moved) {
      widget.onTextTap();
    }
    _reset();
  }

  void _onCancel(PointerCancelEvent event) {
    if (event.pointer != _down?.pointer) return;
    if (_started) widget.onUpdate((position: event.position, active: false));
    _lastClick = null;
    _reset();
  }

  void _reset() {
    _down = null;
    _area = null;
    _started = false;
    _moved = false;
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerMove: _onMove,
    onPointerUp: _onUp,
    onPointerCancel: _onCancel,
    child: widget.child,
  );
}

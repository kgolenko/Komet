import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DesktopZoom extends StatefulWidget {
  const DesktopZoom({
    super.key,
    this.initialPercent = defaultPercent,
    this.onOpenSettings,
    required this.child,
  });

  static const preferenceKey = 'desktop_zoom_percent';
  static const defaultPercent = 100;
  static const _minPercent = 80;
  static const _maxPercent = 135;
  static const _stepPercent = 5;

  final int initialPercent;
  final VoidCallback? onOpenSettings;
  final Widget child;

  static double? windowWidthOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_DesktopZoomScope>()
      ?.windowWidth;

  @override
  State<DesktopZoom> createState() => _DesktopZoomState();
}

enum _ZoomCommand { increase, decrease, reset }

class _ZoomIntent extends Intent {
  const _ZoomIntent(this.command);

  final _ZoomCommand command;
}

class _DesktopZoomState extends State<DesktopZoom> {
  static const _menuChannel = MethodChannel('ru.komet.app/desktop_menu');
  static _DesktopZoomState? _menuOwner;

  late int _percent = widget.initialPercent.clamp(
    DesktopZoom._minPercent,
    DesktopZoom._maxPercent,
  );

  @override
  void initState() {
    super.initState();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.macOS) {
      _menuOwner = this;
      _menuChannel.setMethodCallHandler(_handleMenuCommand);
    }
  }

  @override
  void dispose() {
    if (identical(_menuOwner, this)) {
      _menuChannel.setMethodCallHandler(null);
      _menuOwner = null;
    }
    super.dispose();
  }

  Future<void> _handleMenuCommand(MethodCall call) async {
    switch (call.method) {
      case 'openSettings':
        widget.onOpenSettings?.call();
      case 'zoomIn':
        await _apply(_ZoomCommand.increase);
      case 'zoomOut':
        await _apply(_ZoomCommand.decrease);
      case 'resetZoom':
        await _apply(_ZoomCommand.reset);
      default:
        throw MissingPluginException();
    }
  }

  Future<void> _apply(_ZoomCommand command) async {
    final requested = switch (command) {
      _ZoomCommand.increase => _percent + DesktopZoom._stepPercent,
      _ZoomCommand.decrease => _percent - DesktopZoom._stepPercent,
      _ZoomCommand.reset => DesktopZoom.defaultPercent,
    };
    final next = requested.clamp(
      DesktopZoom._minPercent,
      DesktopZoom._maxPercent,
    );
    if (next == _percent) return;
    setState(() => _percent = next);

    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(DesktopZoom.preferenceKey, _percent);
  }

  @override
  Widget build(BuildContext context) {
    final platform = defaultTargetPlatform;
    final macOS = platform == TargetPlatform.macOS;
    if (kIsWeb ||
        !(macOS ||
            platform == TargetPlatform.windows ||
            platform == TargetPlatform.linux)) {
      return widget.child;
    }

    SingleActivator key(LogicalKeyboardKey key, {bool shift = false}) =>
        SingleActivator(key, meta: macOS, control: !macOS, shift: shift);

    const increase = _ZoomIntent(_ZoomCommand.increase);
    const decrease = _ZoomIntent(_ZoomCommand.decrease);
    const reset = _ZoomIntent(_ZoomCommand.reset);
    final scale = _percent / 100;

    return Shortcuts(
      shortcuts: {
        CharacterActivator('+', meta: macOS, control: !macOS): increase,
        key(LogicalKeyboardKey.equal, shift: true): increase,
        key(LogicalKeyboardKey.numpadAdd): increase,
        key(LogicalKeyboardKey.minus): decrease,
        key(LogicalKeyboardKey.numpadSubtract): decrease,
        key(LogicalKeyboardKey.digit0): reset,
        key(LogicalKeyboardKey.numpad0): reset,
      },
      child: Actions(
        actions: {
          _ZoomIntent: CallbackAction<_ZoomIntent>(
            onInvoke: (intent) {
              unawaited(_apply(intent.command));
              return null;
            },
          ),
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final viewport = constraints.biggest / scale;
            final media = MediaQuery.of(context);
            return FittedBox(
              alignment: Alignment.topLeft,
              fit: BoxFit.fill,
              child: SizedBox.fromSize(
                size: viewport,
                child: MediaQuery(
                  data: media.copyWith(
                    size: viewport,
                    padding: media.padding / scale,
                    viewPadding: media.viewPadding / scale,
                    viewInsets: media.viewInsets / scale,
                    systemGestureInsets: media.systemGestureInsets / scale,
                  ),
                  child: _DesktopZoomScope(
                    windowWidth: constraints.maxWidth,
                    child: widget.child,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DesktopZoomScope extends InheritedWidget {
  const _DesktopZoomScope({required this.windowWidth, required super.child});

  final double windowWidth;

  @override
  bool updateShouldNotify(_DesktopZoomScope oldWidget) =>
      windowWidth != oldWidget.windowWidth;
}

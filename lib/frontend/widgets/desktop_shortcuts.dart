import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

bool get isDesktopPlatform =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      _ => false,
    };

class DesktopShortcuts extends StatelessWidget {
  const DesktopShortcuts({
    super.key,
    this.onEscape,
    this.onCommandK,
    this.onCommandKey,
    this.onShiftCommandKey,
    this.onChatSearch,
    this.onNextUnreadChat,
    this.onCopy,
    required this.child,
  });

  final bool Function()? onEscape;
  final bool Function()? onCommandK;
  final bool Function(LogicalKeyboardKey)? onCommandKey;
  final bool Function(LogicalKeyboardKey)? onShiftCommandKey;
  final bool Function()? onChatSearch;
  final bool Function()? onNextUnreadChat;
  final bool Function()? onCopy;
  final Widget child;

  KeyEventResult _handleKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final keyboard = HardwareKeyboard.instance;
    final key = event.logicalKey;
    if (keyboard.isAltPressed) return KeyEventResult.ignored;

    final macOS = defaultTargetPlatform == TargetPlatform.macOS;
    final command = macOS
        ? keyboard.isMetaPressed && !keyboard.isControlPressed
        : keyboard.isControlPressed && !keyboard.isMetaPressed;
    final bool? handled;
    if (keyboard.isShiftPressed) {
      handled =
          command &&
          ((key == LogicalKeyboardKey.keyJ &&
                  onNextUnreadChat?.call() == true) ||
              onShiftCommandKey?.call(key) == true);
    } else if (command) {
      handled = switch (key) {
        LogicalKeyboardKey.keyK => onCommandK?.call(),
        LogicalKeyboardKey.keyF => onChatSearch?.call(),
        LogicalKeyboardKey.keyC => onCopy?.call(),
        _ => onCommandKey?.call(key),
      };
    } else if (!keyboard.isMetaPressed && !keyboard.isControlPressed) {
      handled = key == LogicalKeyboardKey.escape && onEscape?.call() == true;
    } else {
      return KeyEventResult.ignored;
    }
    return handled == true ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return child;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _handleKey,
      child: child,
    );
  }
}

class DesktopEscapeScope extends StatefulWidget {
  const DesktopEscapeScope({
    super.key,
    required this.onDismiss,
    required this.child,
  });

  final VoidCallback onDismiss;
  final Widget child;

  @override
  State<DesktopEscapeScope> createState() => _DesktopEscapeScopeState();
}

class _DesktopEscapeScopeState extends State<DesktopEscapeScope> {
  final _focus = FocusScopeNode(debugLabel: 'Desktop overlay');

  @override
  void initState() {
    super.initState();
    if (!isDesktopPlatform) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_focus.hasFocus) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return widget.child;
    return DesktopShortcuts(
      onEscape: () {
        widget.onDismiss();
        return true;
      },
      child: FocusScope(node: _focus, child: widget.child),
    );
  }
}

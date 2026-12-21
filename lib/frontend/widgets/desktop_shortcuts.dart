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
    this.onMoveChat,
    this.onOpenChat,
    this.onSwitchChat,
    this.onFolder,
    this.onCloseChat,
    this.onSettings,
    required this.child,
  });

  final bool Function()? onEscape;
  final bool Function()? onCommandK;
  final bool Function(LogicalKeyboardKey)? onCommandKey;
  final bool Function(LogicalKeyboardKey)? onShiftCommandKey;
  final bool Function()? onChatSearch;
  final bool Function()? onNextUnreadChat;
  final bool Function()? onCopy;
  final bool Function(int direction)? onMoveChat;
  final bool Function()? onOpenChat;
  final bool Function(int direction)? onSwitchChat;
  final bool Function(int number)? onFolder;
  final bool Function()? onCloseChat;
  final bool Function()? onSettings;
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
    if (key == LogicalKeyboardKey.tab &&
        keyboard.isControlPressed &&
        !keyboard.isMetaPressed) {
      handled = onSwitchChat?.call(keyboard.isShiftPressed ? -1 : 1);
    } else if (keyboard.isShiftPressed) {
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
        LogicalKeyboardKey.comma when onSettings != null => onSettings!(),
        LogicalKeyboardKey.keyW when onCloseChat != null => onCloseChat!(),
        _
            when onFolder != null &&
                key.keyId >= LogicalKeyboardKey.digit1.keyId &&
                key.keyId <= LogicalKeyboardKey.digit9.keyId =>
          onFolder!(key.keyId - LogicalKeyboardKey.digit0.keyId),
        _ => onCommandKey?.call(key),
      };
    } else if (!keyboard.isMetaPressed && !keyboard.isControlPressed) {
      if (key == LogicalKeyboardKey.escape) {
        handled = onEscape?.call();
      } else {
        final focus = FocusManager.instance.primaryFocus?.context;
        if (focus?.widget is EditableText ||
            focus?.findAncestorWidgetOfExactType<EditableText>() != null) {
          return KeyEventResult.ignored;
        }
        handled = switch (key) {
          LogicalKeyboardKey.arrowUp => onMoveChat?.call(-1),
          LogicalKeyboardKey.arrowDown => onMoveChat?.call(1),
          LogicalKeyboardKey.enter ||
          LogicalKeyboardKey.numpadEnter => onOpenChat?.call(),
          _ => false,
        };
      }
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

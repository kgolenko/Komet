import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import 'desktop_shortcuts.dart';

class MessageActionScope extends InheritedWidget {
  const MessageActionScope({
    super.key,
    required this.selection,
    required this.onReply,
    required this.onReact,
    required this.onMenu,
    required super.child,
  });

  final ValueListenable<Object?> selection;
  final VoidCallback? onReply;
  final VoidCallback? onReact;
  final ValueChanged<Offset> onMenu;

  static Widget wrap(BuildContext context, bool isMe, Widget child) {
    if (!isDesktopPlatform) return child;
    final actions = context
        .dependOnInheritedWidgetOfExactType<MessageActionScope>();
    if (actions == null) return child;
    return MessageHoverActions(actions: actions, isMe: isMe, child: child);
  }

  @override
  bool updateShouldNotify(MessageActionScope oldWidget) =>
      oldWidget.selection != selection ||
      oldWidget.onReply != onReply ||
      oldWidget.onReact != onReact ||
      oldWidget.onMenu != onMenu;
}

class MessageHoverActions extends StatefulWidget {
  const MessageHoverActions({
    super.key,
    required this.actions,
    required this.isMe,
    required this.child,
  });

  final MessageActionScope actions;
  final bool isMe;
  final Widget child;

  @override
  State<MessageHoverActions> createState() => _MessageHoverActionsState();
}

class _MessageHoverActionsState extends State<MessageHoverActions> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    final toolbar = ValueListenableBuilder<Object?>(
      valueListenable: actions.selection,
      builder: (context, selection, _) {
        final visible = selection == null && (_hovered || _focused);
        return Focus(
          canRequestFocus: false,
          descendantsAreFocusable: selection == null,
          onFocusChange: (focused) => setState(() => _focused = focused),
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 140),
              child: _toolbar(context),
            ),
          ),
        );
      },
    );
    return MouseRegion(
      onEnter: (event) {
        if (event.kind == PointerDeviceKind.mouse) {
          setState(() => _hovered = true);
        }
      },
      onExit: (_) => setState(() => _hovered = false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (widget.isMe) toolbar,
          Flexible(child: widget.child),
          if (!widget.isMe) toolbar,
        ],
      ),
    );
  }

  Widget _toolbar(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final actions = widget.actions;
    Widget button(IconData icon, String label, VoidCallback action) {
      return IconButton(
        tooltip: label,
        onPressed: action,
        icon: Icon(icon, size: 17),
        style: IconButton.styleFrom(
          foregroundColor: cs.onSurfaceVariant,
          fixedSize: const Size.square(28),
          minimumSize: Size.zero,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
        ),
      );
    }

    return Material(
      color: cs.surfaceContainerHigh,
      shape: const StadiumBorder(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (actions.onReply case final reply?)
            button(Symbols.reply, l10n.msgActionsReply, reply),
          if (actions.onReact case final react?)
            button(Symbols.favorite, l10n.chatQuickReaction, react),
          Builder(
            builder: (buttonContext) => button(
              Symbols.more_horiz,
              l10n.chatMoreActions,
              () {
                final box = buttonContext.findRenderObject() as RenderBox;
                actions.onMenu(box.localToGlobal(box.size.center(Offset.zero)));
              },
            ),
          ),
        ],
      ),
    );
  }
}

ThemeData chatFocusTheme(ThemeData theme) {
  final style = theme.iconButtonTheme.style ?? const ButtonStyle();
  return theme.copyWith(
    iconButtonTheme: IconButtonThemeData(
      style: style.copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(width: 2, color: theme.colorScheme.primary)
              : style.side?.resolve(states),
        ),
      ),
    ),
  );
}

import 'dart:async';

import 'package:flutter/material.dart';

import 'desktop_shortcuts.dart';

enum DesktopDetailKind { settings, chatInfo }

class DesktopDetailPane extends StatefulWidget {
  const DesktopDetailPane({
    super.key,
    required this.kind,
    required this.active,
    required this.builder,
  });

  final DesktopDetailKind kind;
  final bool active;
  final Widget Function(BuildContext context, Widget pane, bool open) builder;

  static DesktopDetailPaneState? maybeOf(
    BuildContext context,
    DesktopDetailKind kind,
  ) {
    if (!isDesktopPlatform) return null;
    final pane = context.findAncestorStateOfType<DesktopDetailPaneState>();
    if (pane == null || !pane.widget.active || pane.widget.kind != kind) {
      return null;
    }
    return pane;
  }

  @override
  State<DesktopDetailPane> createState() => DesktopDetailPaneState();
}

class DesktopDetailPaneState extends State<DesktopDetailPane> {
  final _navigator = GlobalKey<NavigatorState>();
  Route<dynamic>? _section;

  Route<dynamic>? get section => _section;

  bool get isOpen => widget.active && _section != null;

  Future<T?> open<T>(MaterialPageRoute<T> route) async {
    final result = _navigator.currentState!.pushAndRemoveUntil(
      route,
      (route) => route.isFirst,
    );
    setState(() => _section = route);
    try {
      return await result;
    } finally {
      if (mounted && widget.kind == DesktopDetailKind.chatInfo) {
        await route.completed;
      }
      if (mounted && identical(_section, route)) {
        setState(() => _section = null);
      }
    }
  }

  void close() => _navigator.currentState?.popUntil((route) => route.isFirst);

  bool dismiss() {
    final navigator = _navigator.currentState;
    if (!isOpen || navigator == null || !navigator.canPop()) return false;
    unawaited(navigator.maybePop());
    return true;
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) {
      return widget.builder(context, const SizedBox.shrink(), false);
    }
    final pane = Offstage(
      offstage: !isOpen,
      child: ExcludeFocus(
        excluding: !isOpen,
        child: TickerMode(
          enabled: isOpen,
          child: NavigatorPopHandler<Object?>(
            enabled: isOpen,
            onPopWithResult: (_) => dismiss(),
            child: LayoutBuilder(
              builder: (context, constraints) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(size: constraints.biggest),
                child: Navigator(
                  key: _navigator,
                  onGenerateRoute: (settings) => MaterialPageRoute<void>(
                    settings: settings,
                    builder: (_) => const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return DesktopShortcuts(
      onEscape: dismiss,
      child: Builder(
        builder: (context) => widget.builder(context, pane, isOpen),
      ),
    );
  }
}

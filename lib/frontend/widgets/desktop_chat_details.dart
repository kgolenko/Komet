import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/config/app_visual_style.dart';
import 'adaptive_panes.dart';
import 'desktop_detail_pane.dart';
import 'desktop_shortcuts.dart';

enum ChatPanelKind { info, insert }

class DesktopChatPanel extends InheritedWidget {
  const DesktopChatPanel._({
    required this.pane,
    required this.wide,
    required super.child,
  });

  final DesktopDetailPaneState pane;
  final bool wide;
  static final _preferences = <int, ChatPanelKind>{};

  static DesktopChatPanel? of(BuildContext context) {
    final panel = context
        .dependOnInheritedWidgetOfExactType<DesktopChatPanel>();
    return panel != null && panel.wide ? panel : null;
  }

  ChatPanelKind? get current => switch (pane.section) {
    _PanelRoute route => route.kind,
    null => null,
    _ => ChatPanelKind.info,
  };

  ChatPanelKind? remembered(int accountId) => _preferences[accountId];

  void toggle(
    int accountId,
    ChatPanelKind kind,
    WidgetBuilder builder, {
    bool replace = false,
  }) {
    if (!replace && current == kind) {
      pane.close();
      return;
    }
    if (accountId != 0) _preferences[accountId] = kind;
    final reducedMotion = MediaQuery.disableAnimationsOf(pane.context);
    final route = _PanelRoute(
      kind: kind,
      builder: builder,
      animate: !pane.isOpen && !reducedMotion,
      reducedMotion: reducedMotion,
      onClose: () => _preferences.remove(accountId),
    );
    unawaited(pane.open(route));
  }

  @override
  bool updateShouldNotify(DesktopChatPanel oldWidget) =>
      wide != oldWidget.wide || pane != oldWidget.pane;
}

class _PanelRoute extends MaterialPageRoute<void> {
  _PanelRoute({
    required this.kind,
    required super.builder,
    required this.animate,
    required this.reducedMotion,
    required this.onClose,
  });

  final ChatPanelKind kind;
  final bool animate;
  final bool reducedMotion;
  final VoidCallback onClose;

  @override
  Duration get transitionDuration =>
      animate ? AppVisualStyle.motion(200) : Duration.zero;

  @override
  Duration get reverseTransitionDuration =>
      reducedMotion ? Duration.zero : AppVisualStyle.motion(200);

  @override
  bool didPop(void result) {
    final popped = super.didPop(result);
    if (popped) onClose();
    return popped;
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => child;
}

class DesktopChatDetails extends StatelessWidget {
  const DesktopChatDetails({
    super.key,
    this.paneKey,
    this.wide,
    required this.active,
    required this.chat,
  });

  final GlobalKey<DesktopDetailPaneState>? paneKey;
  final bool? wide;
  final bool active;
  final Widget chat;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform || !active) return chat;
    final desktop =
        wide ??
        MediaQuery.sizeOf(context).width >= AdaptivePanes.desktopBreakpoint;
    return DesktopDetailPane(
      key: paneKey,
      kind: DesktopDetailKind.chatInfo,
      active: active,
      builder: (context, pane, open) {
        final state = context
            .findAncestorStateOfType<DesktopDetailPaneState>()!;
        final section = state.section;
        final animation = section is _PanelRoute ? section.animation : null;
        final insert =
            section is _PanelRoute && section.kind == ChatPanelKind.insert;
        if (!desktop && insert) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (state.mounted && state.section == section) state.close();
          });
        }
        final primary = DesktopChatPanel._(
          pane: state,
          wide: desktop,
          child: chat,
        );
        return LayoutBuilder(
          builder: (context, constraints) {
            const divider = 1.0;
            final minChatWidth = desktop ? 420.0 : 360.0;
            const minPanelWidth = 320.0;
            final width = constraints.maxWidth;
            final split = width >= minChatWidth + minPanelWidth + divider;
            final panelWidth = !desktop && !split
                ? width
                : split
                ? (width * 0.36).clamp(
                    minPanelWidth,
                    math.min(440.0, width - minChatWidth - divider),
                  )
                : math.min(340.0, width);
            final cs = Theme.of(context).colorScheme;
            final media = MediaQuery.of(context);
            return AnimatedBuilder(
              animation: animation ?? kAlwaysCompleteAnimation,
              builder: (context, _) {
                final progress = !open || (!desktop && insert)
                    ? 0.0
                    : Curves.easeOutCubic.transform(animation?.value ?? 1);
                final extent = (panelWidth + divider) * progress;
                final chatWidth = split ? width - extent : width;
                final covered = !desktop && !split && open && !insert;
                return Stack(
                  children: [
                    Positioned.fill(
                      right: split ? extent : 0,
                      child: Offstage(
                        offstage: covered,
                        child: ExcludeFocus(
                          excluding: covered,
                          child: TickerMode(
                            enabled: !covered,
                            child: MediaQuery(
                              data: desktop
                                  ? media.copyWith(
                                      size: Size(
                                        chatWidth,
                                        constraints.maxHeight,
                                      ),
                                    )
                                  : media,
                              child: primary,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (desktop && !split && open)
                      Positioned.fill(
                        child: ModalBarrier(
                          color: cs.scrim.withValues(alpha: 0.22 * progress),
                          onDismiss: state.close,
                          semanticsLabel: MaterialLocalizations.of(
                            context,
                          ).closeButtonTooltip,
                        ),
                      ),
                    Positioned(
                      key: const ValueKey('chat-panel'),
                      right: extent - panelWidth - divider,
                      top: 0,
                      bottom: 0,
                      width: panelWidth + divider,
                      child: Row(
                        children: [
                          VerticalDivider(
                            width: divider,
                            thickness: divider,
                            color: cs.outlineVariant,
                          ),
                          Expanded(child: pane),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

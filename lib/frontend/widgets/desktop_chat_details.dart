import 'package:flutter/material.dart';

import 'adaptive_panes.dart';
import 'desktop_detail_pane.dart';
import 'desktop_shortcuts.dart';

class DesktopChatDetails extends StatelessWidget {
  const DesktopChatDetails({
    super.key,
    this.paneKey,
    required this.active,
    required this.chat,
  });

  final GlobalKey<DesktopDetailPaneState>? paneKey;
  final bool active;
  final Widget chat;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform || !active) return chat;
    return DesktopDetailPane(
      key: paneKey,
      kind: DesktopDetailKind.chatInfo,
      active: active,
      builder: (context, pane, open) => LayoutBuilder(
        builder: (context, constraints) {
          const divider = 1.0;
          const minChatWidth = 360.0;
          const minInfoWidth = 320.0;
          final width = constraints.maxWidth;
          final split = open && width >= minChatWidth + minInfoWidth + divider;
          final infoWidth = split
              ? (width * 0.36).clamp(
                  minInfoWidth,
                  (width - minChatWidth - divider).clamp(minInfoWidth, 440.0),
                )
              : 0.0;
          return AdaptivePanes(
            split: split,
            detailOpen: open,
            primaryWidth: width - infoWidth - divider,
            dividerWidth: divider,
            primary: chat,
            divider: const VerticalDivider(width: divider),
            detail: pane,
          );
        },
      ),
    );
  }
}

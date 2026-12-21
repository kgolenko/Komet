import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/config/app_visual_style.dart';
import '../../l10n/app_localizations.dart';
import '../../models/animoji.dart';
import '../../models/sticker.dart';
import 'emoji_panel.dart';
import 'sticker_panel.dart';

class DesktopInsertPanel extends StatelessWidget {
  const DesktopInsertPanel({
    super.key,
    required this.onEmojiTap,
    required this.onStickerTap,
  });

  final ValueChanged<Animoji> onEmojiTap;
  final ValueChanged<StickerItem> onStickerTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return DefaultTabController(
      length: 2,
      animationDuration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppVisualStyle.motion(200),
      child: Material(
        color: cs.surface,
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TabBar(
                    labelColor: cs.primary,
                    unselectedLabelColor: cs.onSurfaceVariant,
                    dividerHeight: 0,
                    indicatorColor: cs.primary,
                    tabs: [
                      Tab(text: l10n.chatPanelEmoji),
                      Tab(text: l10n.chatPanelStickers),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                  icon: const Icon(Symbols.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            Divider(height: 1, color: cs.outlineVariant),
            Expanded(
              child: TabBarView(
                children: [
                  EmojiPanel(onEmojiTap: onEmojiTap),
                  StickerPanel(
                    height: double.infinity,
                    onStickerTap: onStickerTap,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

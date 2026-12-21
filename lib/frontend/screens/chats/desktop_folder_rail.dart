import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../backend/models/chat_folder.dart';
import '../../../backend/modules/folders.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/chat_menu_overlay.dart';
import '../../widgets/overlay_coordinates.dart';
import 'folder_action_sheet.dart';
import 'folder_edit_sheet.dart';

class DesktopFolderRail extends StatefulWidget {
  const DesktopFolderRail({
    super.key,
    required this.folders,
    required this.selectedId,
    required this.unread,
    required this.onSelect,
    required this.onRead,
  });

  final List<ChatFolder> folders;
  final String? selectedId;
  final int Function(int index) unread;
  final ValueChanged<String> onSelect;
  final ValueChanged<String> onRead;

  @override
  State<DesktopFolderRail> createState() => _DesktopFolderRailState();
}

class _DesktopFolderRailState extends State<DesktopFolderRail> {
  final _selected = GlobalKey();

  @override
  void didUpdateWidget(DesktopFolderRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId == widget.selectedId) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final item = _selected.currentContext;
      if (item != null) Scrollable.ensureVisible(item, alignment: 0.5);
    });
  }

  IconData _icon(ChatFolder folder) {
    if (FoldersModule.isAllChatsFolder(folder)) return Symbols.forum;
    if (folder.filters.contains(FolderFilter.unread)) {
      return Symbols.mark_chat_unread;
    }
    if (folder.filters.contains(FolderFilter.channel)) return Symbols.campaign;
    if (folder.filters.contains(FolderFilter.chat)) return Symbols.group;
    return Symbols.folder;
  }

  void _edit(BuildContext button) {
    final l10n = AppLocalizations.of(context)!;
    showChatMenu(
      context: context,
      anchorRect: globalBoxRect(button.findRenderObject()! as RenderBox),
      compact: true,
      items: [
        ChatMenuItem(
          icon: Symbols.create_new_folder,
          label: l10n.desktopNewFolder,
          onTap: () => showFolderEditSheet(context),
        ),
        for (final folder in widget.folders)
          if (!FoldersModule.isAllChatsFolder(folder) &&
              (folder.canEditTitle || folder.canEditFilters))
            ChatMenuItem(
              icon: Symbols.edit,
              label: folder.title,
              onTap: () => showFolderEditSheet(context, folder: folder),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      width: 76,
      child: Material(
        color: cs.surfaceContainerLow,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final (index, folder) in widget.folders.indexed)
                      _item(context, index, folder),
                  ],
                ),
              ),
            ),
            Builder(
              builder: (button) => IconButton(
                tooltip: l10n.desktopEditFolders,
                onPressed: () => _edit(button),
                icon: const Icon(Symbols.edit_note),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(BuildContext context, int index, ChatFolder folder) {
    final cs = Theme.of(context).colorScheme;
    final selected = folder.id == widget.selectedId;
    final color = selected ? cs.primary : cs.onSurfaceVariant;
    final count = widget.unread(index);
    final title = FoldersModule.isAllChatsFolder(folder)
        ? AppLocalizations.of(context)!.desktopAllChats
        : folder.title;
    return Semantics(
      key: selected ? _selected : null,
      selected: selected,
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        child: Material(
          color: selected
              ? cs.primary.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => widget.onSelect(folder.id),
            onSecondaryTapUp: (details) => showFolderActionSheet(
              context,
              folder: folder,
              position: details.globalPosition,
              onRead: () => widget.onRead(folder.id),
            ),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 9),
                child: Column(
                  children: [
                    Badge.count(
                      count: count,
                      maxCount: 99,
                      isLabelVisible: count > 0,
                      backgroundColor: cs.primary,
                      textColor: cs.onPrimary,
                      child: Icon(
                        _icon(folder),
                        color: color,
                        fill: selected ? 1 : 0,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

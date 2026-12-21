import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../backend/models/chat_folder.dart';
import '../../../backend/modules/folders.dart';
import '../../../core/protocol/packet.dart';
import '../../../core/storage/token_storage.dart';
import '../../../core/utils/haptics.dart';
import '../../../main.dart';
import '../../../l10n/app_localizations.dart';
import '../../widgets/chat_menu_overlay.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/custom_notification.dart';
import '../../widgets/sheet_helpers.dart';
import 'folder_edit_sheet.dart';

enum _FolderAction { edit, create, delete }

Future<void> showFolderActionSheet(
  BuildContext context, {
  required ChatFolder folder,
  Offset? position,
  VoidCallback? onRead,
}) async {
  final cs = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context)!;
  final isAllChats = FoldersModule.isAllChatsFolder(folder);
  final canEdit = !isAllChats && (folder.canEditTitle || folder.canEditFilters);
  final canDelete = !isAllChats && folder.canDelete;

  if (position != null) {
    showChatMenu(
      context: context,
      anchorRect: position & Size.zero,
      compact: true,
      items: [
        if (canEdit)
          ChatMenuItem(
            icon: Symbols.edit,
            label: l10n.msgActionsEdit,
            onTap: () => showFolderEditSheet(context, folder: folder),
          ),
        if (onRead != null)
          ChatMenuItem(
            icon: Symbols.done_all,
            label: l10n.desktopReadAll,
            onTap: onRead,
          ),
        ChatMenuItem(
          icon: Symbols.create_new_folder,
          label: l10n.desktopNewFolder,
          onTap: () => showFolderEditSheet(context),
        ),
        if (canDelete)
          ChatMenuItem(
            icon: Symbols.delete,
            label: l10n.msgActionsDelete,
            destructive: true,
            onTap: () => _confirmDelete(context, folder),
          ),
      ],
    );
    return;
  }

  final action = await showModalBottomSheet<_FolderAction>(
    context: context,
    backgroundColor: cs.surfaceContainerHigh,
    shape: kSheetShape,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SheetGrabber(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 24, 10),
            child: Text(
              folder.title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: cs.onSurface,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (canEdit)
            _ActionRow(
              icon: Symbols.edit,
              label: l10n.msgActionsEdit,
              onTap: () => Navigator.pop(ctx, _FolderAction.edit),
            ),
          _ActionRow(
            icon: Symbols.create_new_folder,
            label: l10n.desktopNewFolder,
            onTap: () => Navigator.pop(ctx, _FolderAction.create),
          ),
          if (canDelete)
            _ActionRow(
              icon: Symbols.delete,
              label: l10n.msgActionsDelete,
              color: cs.error,
              onTap: () => Navigator.pop(ctx, _FolderAction.delete),
            ),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );

  if (action == null || !context.mounted) return;

  switch (action) {
    case _FolderAction.edit:
      await showFolderEditSheet(context, folder: folder);
    case _FolderAction.create:
      await showFolderEditSheet(context);
    case _FolderAction.delete:
      await _confirmDelete(context, folder);
  }
}

Future<void> _confirmDelete(BuildContext context, ChatFolder folder) async {
  final l10n = AppLocalizations.of(context)!;
  final confirmed = await showConfirmDialog(
    context,
    message: l10n.desktopDeleteFolder(folder.title),
    cancelLabel: l10n.chatInfoActionCancel,
    confirmLabel: l10n.msgActionsDelete,
    destructive: true,
  );
  if (!confirmed || !context.mounted) return;

  final accountId = await TokenStorage.getActiveAccountId();
  if (accountId == null || !context.mounted) return;

  try {
    await FoldersModule.deleteFolders(api, accountId, [folder.id]);
    Haptics.success();
  } catch (e) {
    Haptics.error();
    if (!context.mounted) return;
    showCustomNotification(
      context,
      e is PacketError ? e.message : l10n.desktopDeleteFolderFailed,
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tint = color ?? cs.onSurface;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: tint, size: 22),
            const SizedBox(width: 16),
            Text(
              label,
              style: TextStyle(
                color: tint,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

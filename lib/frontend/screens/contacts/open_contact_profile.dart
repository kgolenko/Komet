import 'package:flutter/material.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/storage/token_storage.dart';
import '../chats/chat_info_screen.dart';
import '../chats/chat_list_screen.dart';

Future<int> resolveContactDialogId(int? accountId, int contactId) async {
  final existing = accountId == null
      ? null
      : await AppDatabase.findDialogChatByParticipant(accountId, contactId);
  return existing ?? ((accountId ?? 0) ^ contactId);
}

Future<void> openContactDialogProfile(
  BuildContext context, {
  required int contactId,
  required String name,
  String? avatarUrl,
}) async {
  final accountId = await TokenStorage.getActiveAccountId();
  final chatId = await resolveContactDialogId(accountId, contactId);
  if (!context.mounted) return;
  final fromSplitView = ChatListScreen.hasActiveSplitView;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ChatInfoScreen(
        chatId: chatId,
        name: name,
        imageUrl: avatarUrl ?? '',
        chatType: 'DIALOG',
        dialogPeerId: contactId,
        fromSplitView: fromSplitView,
      ),
    ),
  );
}

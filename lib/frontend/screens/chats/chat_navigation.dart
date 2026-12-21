import 'package:flutter/widgets.dart';

import '../../widgets/adaptive_shell.dart';
import '../../widgets/swipe_route.dart';
import 'chat_list_screen.dart';
import 'chat_screen.dart';

Future<void> openChatSelection(
  NavigatorState navigator,
  DesktopChatSelection chat, {
  String? initialText,
  bool allowCompactSelection = false,
}) async {
  if (initialText == null &&
      (allowCompactSelection || ChatListScreen.hasActiveSplitView) &&
      ChatListScreen.selectDesktopChat(chat)) {
    return;
  }

  await navigator.push(
    SwipeRoute<void>(
      builder: (_) => ChatScreen(
        accountId: chat.accountId,
        chatId: chat.chatId,
        name: chat.name,
        imageUrl: chat.imageUrl,
        chatType: chat.chatType,
        channelSubscribed: chat.channelSubscribed,
        initialMessageId: chat.initialMessageId,
        initialMessageTime: chat.initialMessageTime,
        initialText: initialText,
      ),
    ),
  );
}

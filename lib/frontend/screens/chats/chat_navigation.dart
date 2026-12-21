import 'package:flutter/material.dart';

import '../../widgets/adaptive_panes.dart';
import '../../widgets/adaptive_shell.dart';
import '../../widgets/desktop_shortcuts.dart';
import '../../widgets/desktop_zoom.dart';
import '../../widgets/swipe_route.dart';
import 'chat_info_screen.dart';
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

bool usesDesktopProfileDialog(BuildContext context) {
  if (!isDesktopPlatform) return false;
  final root = Navigator.of(context, rootNavigator: true).context;
  final width =
      DesktopZoom.windowWidthOf(root) ?? MediaQuery.sizeOf(root).width;
  return width >= AdaptivePanes.desktopBreakpoint;
}

Future<void> openChatProfile(
  BuildContext context, {
  required int chatId,
  required String name,
  required String imageUrl,
  required String chatType,
  int? dialogPeerId,
  ChatInfoTab? initialTab,
  bool swipeable = false,
}) async {
  final dialog = usesDesktopProfileDialog(context);
  final profile = ChatInfoScreen(
    chatId: chatId,
    name: name,
    imageUrl: imageUrl,
    chatType: chatType,
    dialogPeerId: dialogPeerId,
    initialTab: initialTab,
    inProfileDialog: dialog,
    fromSplitView: ChatListScreen.hasActiveSplitView,
  );
  if (!dialog) {
    if (swipeable) {
      await pushSwipeable<void>(context, (_) => profile);
    } else {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => profile));
    }
    return;
  }

  final navigator = Navigator.of(context, rootNavigator: true);
  final selection = await showDialog<DesktopChatSelection>(
    context: context,
    barrierColor: Colors.black54,
    builder: (context) => Dialog(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: SizedBox(
        width: 420,
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: LayoutBuilder(
          builder: (context, constraints) => MediaQuery(
            data: MediaQuery.of(context).copyWith(size: constraints.biggest),
            child: profile,
          ),
        ),
      ),
    ),
  );
  if (selection == null || !navigator.mounted) return;
  ChatListScreen.revealSplitView(navigator);
  await openChatSelection(navigator, selection);
}

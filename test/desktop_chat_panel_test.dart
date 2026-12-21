import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/screens/chats/chat/view/chat_header.dart';
import 'package:komet/frontend/screens/chats/chat_info_screen.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/frontend/widgets/desktop_chat_details.dart';
import 'package:komet/frontend/widgets/desktop_insert_panel.dart';
import 'package:komet/frontend/widgets/emoji_panel.dart';
import 'package:komet/frontend/widgets/rich_message_controller.dart';
import 'package:komet/frontend/widgets/sticker_panel.dart';
import 'package:komet/main.dart' as app show api;
import 'package:komet/models/animoji.dart';
import 'package:material_symbols_icons/symbols.dart';

import 'support/cached_chat.dart';

void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.macOS});
  final info = find.byType(ChatInfoScreen);
  final chat = find.byType(ChatScreen);
  final face = find.byIcon(Symbols.face);
  final button = find.byIcon(Symbols.info);
  const message = 'Synthetic panel message';
  setUpAll(() => expect(app.api.state.name, 'disconnected'));
  tearDownAll(app.api.dispose);

  Future<void> pumpChat(
    WidgetTester tester, {
    double width = 900,
    double window = 1300,
    bool reducedMotion = false,
    ValueNotifier<int>? selected,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(window, 720);
    addTearDown(tester.view.reset);
    await openCachedChat(
      tester,
      'CHAT',
      [testMessage('1', message, 100)],
      visibleText: message,
      otherChats: {
        46: [testMessage('2', 'Other fixture', 110, chatId: 46)],
      },
      wrapChat: (original) => Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reducedMotion),
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: width,
              child: selected == null
                  ? DesktopChatDetails(active: true, chat: original)
                  : ValueListenableBuilder<int>(
                      valueListenable: selected,
                      builder: (context, id, _) => DesktopChatDetails(
                        key: ValueKey(id),
                        active: true,
                        chat: ChatScreen(
                          chatId: id,
                          name: 'Fixture $id',
                          imageUrl: '',
                          chatType: 'CHAT',
                          embedded: true,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await pumpCachedChat(tester);
  }

  testWidgets(
    'header button, title, avatar and Escape toggle the animated panel',
    (tester) async {
      await pumpChat(tester);
      await tester.tap(button);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      expect(tester.getSize(chat).width, inExclusiveRange(575, 900));
      await pumpCachedChat(tester);
      expect(info, findsOneWidget);
      expect(tester.getSize(chat).width, 575);
      await tap(tester, button);
      expect(info, findsNothing);
      await tap(tester, find.text('Synthetic chat'));
      expect(info, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpCachedChat(tester);
      expect(info, findsNothing);
      await tap(
        tester,
        find.descendant(
          of: find.byType(ChatHeaderRow),
          matching: find.byType(CircleAvatar),
        ),
      );
      expect(info, findsOneWidget);
      await tap(tester, button);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'picker replaces info, edits at the cursor and switches tabs',
    (tester) async {
      await pumpChat(tester);
      await tap(tester, button);
      final editor = find.descendant(
        of: find.byKey(const ValueKey('composer-field')),
        matching: find.byType(EditableText),
      );
      final controller =
          tester.widget<EditableText>(editor).controller
              as RichMessageController;
      controller.value = const TextEditingValue(
        text: 'abcd',
        selection: TextSelection.collapsed(offset: 2),
      );
      await tap(tester, face);
      expect(info, findsNothing);
      expect(find.byType(DesktopInsertPanel), findsOneWidget);
      tester
          .widget<EmojiPanel>(find.byType(EmojiPanel))
          .onEmojiTap(
            const Animoji(
              id: 7,
              emoji: '🙂',
              lottieUrl: 'https://example.invalid/fixture.json',
            ),
          );
      expect(controller.buildContent().text, 'ab🙂cd');
      expect(controller.selection.baseOffset, 3);
      controller.clear();
      await tap(tester, find.text('Stickers'));
      expect(find.byType(StickerPanel), findsOneWidget);
      await tap(tester, find.text('Emoji'));
      expect(find.byType(EmojiPanel), findsOneWidget);
      await tap(tester, button);
      expect(info, findsOneWidget);
      expect(find.byType(DesktopInsertPanel), findsNothing);
      await tap(tester, button);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets('at 741 pixels the chat keeps 420 with reduced motion', (
    tester,
  ) async {
    await pumpChat(tester, width: 741, reducedMotion: true);
    await tester.tap(button);
    await tester.pump();
    expect(tester.getSize(chat).width, 420);
    await pumpCachedChat(tester);
    await tap(tester, button);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: desktop);

  testWidgets(
    'at 740 pixels the drawer overlays the chat and closes on outside click',
    (tester) async {
      await pumpChat(tester, width: 740);
      await tap(tester, button);
      expect(tester.getSize(chat).width, 740);
      expect(info, findsOneWidget);
      await tester.tapAt(tester.getTopLeft(chat) + const Offset(20, 100));
      await pumpCachedChat(tester);
      expect(info, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'account preference survives a new chat and is cleared on dismissal',
    (tester) async {
      final selected = ValueNotifier(testChatId);
      addTearDown(selected.dispose);
      await pumpChat(tester, selected: selected);
      await tap(tester, button);
      final panel = DesktopChatPanel.of(tester.element(chat))!;
      expect(panel.remembered(3), isNull);
      expect(panel.remembered(testAccountId), ChatPanelKind.info);
      selected.value = 46;
      await pumpCachedChat(tester);
      await pumpCachedChat(tester);
      expect(tester.widget<ChatInfoScreen>(info).chatId, 46);
      await tap(tester, button);
      selected.value = testChatId;
      await pumpCachedChat(tester);
      expect(info, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  for (final platform in [TargetPlatform.macOS, TargetPlatform.android]) {
    testWidgets(
      'narrow desktop and tablet keep the bottom picker',
      (tester) async {
        await pumpChat(
          tester,
          window: platform == TargetPlatform.macOS ? 899 : 1300,
        );
        expect(button, findsNothing);
        await tap(tester, face);
        expect(find.byType(DesktopInsertPanel), findsNothing);
        expect(find.byType(StickerPanel), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant({platform}),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/frontend/screens/chats/chat_info_screen.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/frontend/screens/contacts/edit_contact_sheet.dart';
import 'package:komet/frontend/screens/contacts/open_contact_profile.dart';
import 'package:komet/frontend/widgets/desktop_shortcuts.dart';
import 'package:komet/frontend/widgets/max_route_handler.dart';
import 'package:komet/main.dart' as app show api;
import 'package:material_symbols_icons/symbols.dart';

import 'support/cached_chat.dart';

void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.macOS});
  final profile = find.byType(ChatInfoScreen);
  setUpAll(() => expect(app.api.state.name, 'disconnected'));
  tearDownAll(app.api.dispose);

  Future<BuildContext> host(
    WidgetTester tester,
    double width, {
    String type = 'CHAT',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(width, 750);
    addTearDown(tester.view.reset);
    await openCachedChat(
      tester,
      type,
      [testMessage('1', 'Sample message', 100)],
      visibleText: 'Sample message',
      wrapChat: (chat) => DesktopShortcuts(
        onEscape: ChatScreen.dismissDesktopChat,
        child: chat,
      ),
    );
    return tester.element(find.byType(ChatScreen));
  }

  Future<void> open(WidgetTester tester, BuildContext context) async {
    unawaited(
      openContactDialogProfile(
        context,
        accountId: testAccountId,
        contactId: 123,
        name: 'Sample user',
      ),
    );
    await pumpCachedChat(tester);
    expect(profile, findsOneWidget);
  }

  Future<void> escape(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await pumpCachedChat(tester);
  }

  testWidgets(
    'desktop profile uses the root window and supports three dismissals',
    (tester) async {
      final context = await host(tester, 1200);
      await open(tester, context);
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.getRect(profile), const Rect.fromLTWH(390, 75, 420, 600));
      expect(
        find.descendant(of: profile, matching: find.byType(CustomScrollView)),
        findsWidgets,
      );
      await escape(tester);
      expect(profile, findsNothing);
      await open(tester, context);
      await tester.tapAt(const Offset(10, 10));
      await pumpCachedChat(tester);
      expect(profile, findsNothing);
      unawaited(openChatInfoById(context, testChatId));
      await pumpCachedChat(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(tester.widget<ChatInfoScreen>(profile).chatId, testChatId);
      await tester.tap(find.byIcon(Symbols.close).hitTestable().first);
      await pumpCachedChat(tester);
      expect(profile, findsNothing);
      expect(find.text('Sample message'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'a sender inside a narrow chat pane opens a centered window profile',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 750);
      addTearDown(tester.view.reset);
      ContactCache.put(123, 'Sample sender');
      await openCachedChat(
        tester,
        'CHAT',
        [
          CachedMessage(
            id: '1',
            accountId: testAccountId,
            chatId: testChatId,
            senderId: 123,
            text: 'Incoming',
            time: 100,
          ),
        ],
        visibleText: 'Incoming',
        wrapChat: (chat) => Align(
          alignment: Alignment.centerRight,
          child: SizedBox(
            width: 520,
            child: MediaQuery(
              data: const MediaQueryData(size: Size(520, 750)),
              child: chat,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Sample sender'));
      await pumpCachedChat(tester);
      expect(tester.getRect(profile), const Rect.fromLTWH(390, 75, 420, 600));
      expect(tester.widget<ChatInfoScreen>(profile).dialogPeerId, 123);
      await escape(tester);
      expect(profile, findsNothing);
      ContactCache.clear();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets('the name in a direct conversation opens a modal profile', (
    tester,
  ) async {
    await host(tester, 1100, type: 'DIALOG');
    await tester.tap(find.text('Synthetic chat'));
    await pumpCachedChat(tester);
    expect(find.byType(Dialog), findsOneWidget);
    expect(
      tester.widget<ChatInfoScreen>(profile).dialogPeerId,
      testAccountId ^ testChatId,
    );
    expect(
      find.descendant(of: profile, matching: find.text('Message')),
      findsOneWidget,
    );
    await escape(tester);
    expect(profile, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: desktop);

  testWidgets(
    'Escape leaves the contact draft intact before dismissing each layer',
    (tester) async {
      final context = await host(tester, 1100);
      await open(tester, context);
      unawaited(
        showEditContactSheet(
          tester.element(profile),
          contactId: 123,
          avatarUrl: '',
          customFirst: '',
          customLast: '',
          onemeFirst: '',
          onemeLast: '',
        ),
      );
      await pumpCachedChat(tester);
      final field = find.byType(EditableText).hitTestable().first;
      await tester.enterText(field, 'Draft');
      await tester.pump();
      await escape(tester);
      expect(find.text('Draft'), findsOneWidget);
      expect(tester.widget<EditableText>(field).focusNode.hasFocus, isFalse);
      await escape(tester);
      expect(find.text('Draft'), findsNothing);
      expect(profile, findsOneWidget);
      await escape(tester);
      expect(profile, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  for (final platform in [TargetPlatform.macOS, TargetPlatform.android]) {
    testWidgets(
      'compact desktop and tablets keep the full profile',
      (tester) async {
        final width = platform == TargetPlatform.macOS ? 899.0 : 1200.0;
        final context = await host(tester, width);
        await open(tester, context);
        expect(find.byType(Dialog), findsNothing);
        expect(tester.getSize(profile), Size(width, 750));
        if (platform == TargetPlatform.macOS) {
          await escape(tester);
          await pumpCachedChat(tester);
        } else {
          await tester.pageBack();
          await pumpCachedChat(tester);
        }
        expect(profile, findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: TargetPlatformVariant({platform}),
    );
  }
}

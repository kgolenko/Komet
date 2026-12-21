import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/core/storage/draft_store.dart';
import 'package:komet/frontend/screens/chats/chat/chat_list_order.dart';
import 'package:komet/main.dart' as app show api;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cached_chat.dart';

CachedChat _chat(int id, {int? pin}) => CachedChat(
  id: id,
  accountId: 1,
  type: 'CHAT',
  unreadCount: 0,
  lastEventTime: id,
  lastMsgTime: id,
  cachedAt: 1,
  favIndex: pin,
  dontDisturbUntil: 0,
  isOnline: false,
  seenTime: 0,
  participants: const {},
);

void main() {
  tearDownAll(app.api.dispose);

  test(
    'cached row indices account for the pinned separator only when present',
    () {
      final mixed = ChatListIndex([_chat(4, pin: 1), _chat(2), _chat(3)]);
      expect(mixed.pinnedCount, 1);
      expect(mixed.indexOf('chat_4'), 0);
      expect(mixed.indexOf('chat_2'), 2);
      expect(mixed.indexOf('chat_3'), 3);
      expect(mixed.indexOf('chat_1'), isNull);
      expect(mixed.indexOf('separator'), isNull);
      expect(ChatListIndex([_chat(1)]).indexOf('chat_1'), 0);
      expect(ChatListIndex([_chat(1, pin: 1)]).indexOf('chat_1'), 0);
    },
  );

  test(
    'drafts follow pins, respect folders and never promote archive rows',
    () async {
      SharedPreferences.setMockInitialValues({
        'chat_drafts': jsonEncode({
          '1/1': 'Synthetic legacy',
          '1/2': {'text': 'Synthetic rich', 'links': []},
          '1/3': {'text': 'Synthetic first', 'updatedAt': 20},
          '1/4': {'text': 'Synthetic second', 'updatedAt': 10},
          '1/5': '   ',
          '2/6': 'Synthetic other',
        }),
      });
      final drafts = DraftStore.instance;
      await drafts.load();
      final chats = [
        _chat(8, pin: 2),
        _chat(7, pin: 1),
        for (var id = 6; id >= 1; id--) _chat(id),
      ];
      List<int> ordered({bool archive = false, List<CachedChat>? folder}) =>
          orderChatList(
            folder ?? chats,
            archive: archive,
          ).map((chat) => chat.id).toList();

      await drafts.set(1, 8, 'Synthetic pinned');
      expect(ordered(), [7, 8, 3, 4, 2, 1, 6, 5]);
      expect(ordered(archive: true), [7, 8, 6, 5, 4, 3, 2, 1]);
      expect(ordered(folder: [_chat(6), _chat(4), _chat(1)]), [4, 1, 6]);
      await drafts.set(1, 4, 'Synthetic edit');
      expect(ordered(), [7, 8, 4, 3, 2, 1, 6, 5]);
      final timestamp = drafts.getDraft(1, 4)!.updatedAt;
      await drafts.set(1, 4, 'Synthetic edit');
      expect(drafts.getDraft(1, 4)!.updatedAt, timestamp);
      final prefs = await SharedPreferences.getInstance();
      expect(
        jsonDecode(prefs.getString('chat_drafts')!)['1/4']['updatedAt'],
        timestamp,
      );
      await drafts.set(1, 4, ' ');
      expect(ordered(), [7, 8, 3, 2, 1, 6, 5, 4]);
      await drafts.clear(1, 3);
      expect(ordered(), [7, 8, 2, 1, 6, 5, 4, 3]);
    },
  );

  testWidgets(
    'composer publishes a draft while open and clears it on send',
    (tester) async {
      await openCachedChat(tester, 'CHAT', [
        testMessage('1', 'Synthetic history', 1),
      ], visibleText: 'Synthetic history');
      final field = find.byType(TextField);
      final store = DraftStore.instance;
      await tester.enterText(field, 'Synthetic pending');
      await tester.pump(const Duration(milliseconds: 350));
      expect(store.get(testAccountId, testChatId), 'Synthetic pending');
      await tester.enterText(field, '');
      await tester.pump();
      expect(store.get(testAccountId, testChatId), isNull);
      await tester.enterText(field, 'Synthetic outgoing');
      await tester.pump(const Duration(milliseconds: 350));
      expect(store.get(testAccountId, testChatId), 'Synthetic outgoing');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await pumpCachedChat(tester);
      expect(store.get(testAccountId, testChatId), isNull);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );
}

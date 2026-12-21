import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/cache/message_session_cache.dart';
import 'package:komet/frontend/screens/chats/chat/chat_history_window.dart';

CachedMessage message(int index, {String? id, String? text}) => CachedMessage(
  id: id ?? index.toString().padLeft(4, '0'),
  accountId: 1,
  chatId: 1,
  senderId: 2,
  time: index ~/ 2,
  text: text,
);

void main() {
  setUp(MessageSessionCache.clearAll);

  test('keeps a contiguous window around the anchor and all local sends', () {
    final history = List.generate(700, message);
    final local = message(700, id: 'temp_1');
    final result = limitChatHistory([...history, local], anchorId: '0300');

    expect(result.messages, [...history.sublist(50, 550), local]);
    expect(result.evictedOlder, 50);
    expect(result.evictedNewer, 150);
  });

  test('older history walks slide the window without losing local sends', () {
    final history = List.generate(600, message);
    final local = message(600, id: 'temp_1');
    final result = limitChatHistory([...history, local], keepOldest: true);

    expect(result.messages, [...history.take(500), local]);
    expect(result.evictedOlder, 0);
    expect(result.evictedNewer, 100);
    expect(
      ChatMessageCursor.of(
        history[2],
      ).compareTo(ChatMessageCursor.of(history[3])),
      lessThan(0),
    );
  });

  test('a late speculative read cannot undo a push or account reset', () async {
    for (final reset in [false, true]) {
      final rows = Completer<List<CachedMessage>>();
      final warm = MessageSessionCache.warm(1, 1, () => rows.future);
      if (reset) {
        MessageSessionCache.clearAll();
      } else {
        MessageSessionCache.remove(1, 1);
      }
      rows.complete([message(1)]);
      await warm;
      expect(MessageSessionCache.get(1, 1), isNull);
    }
  });

  test('warm cache keeps the latest 100 and recomputes reachedStart', () {
    final history = List.generate(130, message);
    MessageSessionCache.save(1, 1, history, reachedStart: true);

    final cached = MessageSessionCache.get(1, 1)!;
    expect(cached.messages, history.skip(30));
    expect(cached.reachedStart, isFalse);
  });

  test(
    'warm cache evicts least recently used chats and observes its budget',
    () {
      for (var chatId = 1; chatId <= 8; chatId++) {
        MessageSessionCache.save(1, chatId, [message(1)], reachedStart: true);
      }
      expect(MessageSessionCache.get(1, 1), isNotNull);
      MessageSessionCache.save(1, 9, [message(1)], reachedStart: true);
      expect(MessageSessionCache.get(1, 2), isNull);

      final text = List.filled(1024 * 1024, 'x').join();
      final large = List.generate(12, (index) => message(index, text: text));
      MessageSessionCache.save(1, 10, large, reachedStart: true);
      final cache = MessageSessionCache.get(1, 10)!;
      expect(cache.messages.length, lessThan(large.length));
      expect(cache.messages.last, large.last);
      expect(cache.reachedStart, isFalse);
      MessageSessionCache.clearAll();
      expect(MessageSessionCache.get(1, 1), isNull);
    },
  );
}

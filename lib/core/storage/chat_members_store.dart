import 'package:flutter/foundation.dart';

import '../cache/notifier_cache.dart';

class ChatMembersStore {
  ChatMembersStore._();

  static final ChatMembersStore instance = ChatMembersStore._();

  final Map<int, int> _counts = {};
  final _notifiers = NotifierCache<int, int?>(64);
  int get notifierCount => _notifiers.length;

  ValueListenable<int?> listenable(int chatId) =>
      _notifiers.obtain(chatId, () => _counts[chatId]);

  int get size => _counts.length;
  int? count(int chatId) => _notifiers[chatId]?.value ?? _counts[chatId];

  void setCount(int chatId, int? count) {
    if (count == null || count < 0) return;
    if (_counts[chatId] == count) return;
    _counts.remove(chatId);
    _counts[chatId] = count;
    if (_counts.length > 2048) _counts.remove(_counts.keys.first);
    _notifiers[chatId]?.value = count;
  }

  void adjust(int chatId, int delta) {
    final current = count(chatId);
    if (current == null || delta == 0) return;
    final next = current + delta;
    setCount(chatId, next < 0 ? 0 : next);
  }

  void applyChatPayload(Object? chat) {
    if (chat is! Map) return;
    final id = chat['id'];
    final count = chat['participantsCount'];
    if (id is int && count is int) setCount(id, count);
  }

  void clear() {
    _counts.clear();
    _notifiers.removeIdle();
    for (final notifier in _notifiers.values) {
      notifier.value = null;
    }
  }
}

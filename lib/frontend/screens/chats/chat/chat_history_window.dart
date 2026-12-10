import '../../../../backend/modules/messages.dart';

class ChatMessageCursor implements Comparable<ChatMessageCursor> {
  const ChatMessageCursor(this.time, this.id);

  ChatMessageCursor.of(CachedMessage message) : this(message.time, message.id);

  final int time;
  final String id;

  @override
  int compareTo(ChatMessageCursor other) {
    final order = time.compareTo(other.time);
    return order == 0 ? id.compareTo(other.id) : order;
  }
}

const chatHistoryWindowSize = 500;

bool isLocalChatMessage(CachedMessage message) =>
    message.id.startsWith('temp_');

({List<CachedMessage> messages, int evictedOlder, int evictedNewer})
limitChatHistory(
  List<CachedMessage> messages, {
  String? anchorId,
  bool keepOldest = false,
}) {
  if (messages.length <= chatHistoryWindowSize) {
    return (messages: messages, evictedOlder: 0, evictedNewer: 0);
  }

  final persisted = messages.where((m) => !isLocalChatMessage(m)).toList();
  final maxStart = persisted.length - chatHistoryWindowSize;
  if (maxStart <= 0) {
    return (messages: messages, evictedOlder: 0, evictedNewer: 0);
  }

  final anchor = persisted.indexWhere((message) => message.id == anchorId);
  final start = anchor >= 0
      ? (anchor - chatHistoryWindowSize ~/ 2).clamp(0, maxStart)
      : (keepOldest ? 0 : maxStart);
  final end = start + chatHistoryWindowSize;
  final retained = persisted
      .getRange(start, end)
      .map((message) => message.id)
      .toSet();

  return (
    messages: messages
        .where(
          (message) =>
              isLocalChatMessage(message) || retained.contains(message.id),
        )
        .toList(),
    evictedOlder: start,
    evictedNewer: persisted.length - end,
  );
}

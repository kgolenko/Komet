import '../../../../backend/modules/chats.dart';
import '../../../../core/storage/draft_store.dart';

List<CachedChat> orderChatList(
  List<CachedChat> chats, {
  required bool archive,
}) {
  final pinned = <CachedChat>[];
  final drafts = <({CachedChat chat, int updatedAt, int index})>[];
  final regular = <CachedChat>[];
  for (final (index, chat) in chats.indexed) {
    if ((chat.favIndex ?? 0) > 0) {
      pinned.add(chat);
      continue;
    }
    final draft = archive
        ? null
        : DraftStore.instance.getDraft(chat.accountId, chat.id);
    if (draft == null || draft.text.trim().isEmpty) {
      regular.add(chat);
    } else {
      drafts.add((chat: chat, updatedAt: draft.updatedAt, index: index));
    }
  }
  pinned.sort((a, b) => a.favIndex!.compareTo(b.favIndex!));
  drafts.sort((a, b) {
    final byTime = b.updatedAt.compareTo(a.updatedAt);
    return byTime != 0 ? byTime : a.index.compareTo(b.index);
  });
  return [...pinned, for (final draft in drafts) draft.chat, ...regular];
}

class ChatListIndex {
  ChatListIndex(List<CachedChat> entries) {
    for (var i = 0; i < entries.length; i++) {
      final chat = entries[i];
      if ((chat.favIndex ?? 0) > 0) _pinnedCount++;
      _indices['chat_${chat.id}'] = i;
    }
  }

  final _indices = <String, int>{};
  int _pinnedCount = 0;
  int get pinnedCount => _pinnedCount;

  int? indexOf(String key) {
    final index = _indices[key];
    if (index == null) return null;
    return _pinnedCount > 0 && index >= _pinnedCount ? index + 1 : index;
  }
}

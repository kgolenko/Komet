import '../core/utils/emoji_keyword_index.dart';

class ChatReactionSettings {
  final bool isActive;
  final bool _included;
  final Set<String> _reactionIds;

  const ChatReactionSettings._(
    this.isActive,
    this._included,
    this._reactionIds,
  );

  static const unrestricted = ChatReactionSettings._(true, false, {});

  static ChatReactionSettings? fromMap(Map<dynamic, dynamic> map) {
    final isActive = map['isActive'];
    if (isActive is! bool) return null;
    final reactionIds = map['reactionIds'];
    return ChatReactionSettings._(isActive, map['included'] == true, {
      if (reactionIds is List)
        for (final emoji in reactionIds.whereType<String>())
          EmojiKeywordIndex.normalize(emoji),
    });
  }

  bool allows(String emoji) =>
      isActive &&
      _reactionIds.contains(EmojiKeywordIndex.normalize(emoji)) == _included;
}

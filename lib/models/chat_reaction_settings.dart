import '../core/utils/emoji_keyword_index.dart';

class ChatReactionSettings {
  final bool isActive;
  final bool _included;
  final Map<String, String> _reactionIds;

  const ChatReactionSettings._(
    this.isActive,
    this._included,
    this._reactionIds,
  );

  static const unrestricted = ChatReactionSettings._(true, false, {});
  static const disabled = ChatReactionSettings._(false, false, {});

  Iterable<String>? get includedReactionIds =>
      _included ? _reactionIds.values : null;

  static ChatReactionSettings? fromMap(Map<dynamic, dynamic> map) {
    final isActive = map['isActive'];
    if (isActive == false) return disabled;
    final included = map['included'];
    final ids = map['reactionIds'];
    if (isActive != true || included is! bool || ids is! List) return null;

    final reactionIds = <String, String>{};
    for (final emoji in ids) {
      if (emoji is! String) return null;
      final normalized = EmojiKeywordIndex.normalize(emoji);
      if (normalized.trim().isEmpty) return null;
      reactionIds[normalized] = emoji;
    }
    return ChatReactionSettings._(true, included, reactionIds);
  }

  bool allows(String emoji) =>
      isActive &&
      _reactionIds.containsKey(EmojiKeywordIndex.normalize(emoji)) == _included;
}

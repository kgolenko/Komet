import 'dart:convert';

import '../utils/text_format.dart';
import 'per_chat_json_store.dart';

typedef ChatDraft = ({String text, List<FormatRange> links});

class DraftStore extends PerChatJsonStore<ChatDraft> {
  DraftStore._()
    : super(
        prefsKey: 'chat_drafts',
        fromJson: _fromJson,
        toJson: (value) => value.links.isEmpty
            ? value.text
            : {
                'text': value.text,
                'links': serializeFormatElements(value.links),
              },
      );

  static final DraftStore instance = DraftStore._();

  static ChatDraft? _fromJson(Object? raw) {
    if (raw is String) return (text: raw, links: const []);
    if (raw is! Map || raw['text'] is! String) return null;
    return (
      text: raw['text'] as String,
      links: parseFormatElements(
        raw['links'],
      ).where((range) => range.format == TextFormat.link).toList(),
    );
  }

  ChatDraft? getDraft(int accountId, int chatId) => read(accountId, chatId);

  String? get(int accountId, int chatId) => getDraft(accountId, chatId)?.text;

  Future<void> set(
    int accountId,
    int chatId,
    String text, {
    List<FormatRange> links = const [],
  }) async {
    if (accountId == 0) return;
    final current = read(accountId, chatId);
    if (text.trim().isEmpty) {
      if (current == null) return;
      await write(accountId, chatId, null);
    } else {
      if (current?.text == text &&
          jsonEncode(serializeFormatElements(current!.links)) ==
              jsonEncode(serializeFormatElements(links))) {
        return;
      }
      await write(accountId, chatId, (text: text, links: links));
    }
  }

  Future<void> clear(int accountId, int chatId) => set(accountId, chatId, '');
}

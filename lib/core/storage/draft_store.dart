import 'dart:convert';

import '../utils/text_format.dart';
import 'per_chat_json_store.dart';

typedef ChatDraft = ({String text, List<FormatRange> links, int updatedAt});

class DraftStore extends PerChatJsonStore<ChatDraft> {
  DraftStore._()
    : super(
        prefsKey: 'chat_drafts',
        fromJson: _fromJson,
        toJson: (value) => {
          'text': value.text,
          'updatedAt': value.updatedAt,
          if (value.links.isNotEmpty)
            'links': serializeFormatElements(value.links),
        },
      );

  static final DraftStore instance = DraftStore._();

  static ChatDraft? _fromJson(Object? raw) {
    if (raw is String) return (text: raw, links: const [], updatedAt: 0);
    if (raw is! Map || raw['text'] is! String) return null;
    return (
      text: raw['text'] as String,
      updatedAt: raw['updatedAt'] is int ? raw['updatedAt'] as int : 0,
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
      await write(accountId, chatId, (
        text: text,
        links: links,
        updatedAt: DateTime.now().microsecondsSinceEpoch,
      ));
    }
  }

  Future<void> clear(int accountId, int chatId) => set(accountId, chatId, '');
}

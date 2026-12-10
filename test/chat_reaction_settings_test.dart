import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/animoji.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/core/utils/emoji_keyword_index.dart';
import 'package:komet/frontend/widgets/message_actions_overlay.dart';
import 'package:komet/models/animoji.dart';
import 'package:komet/models/chat_reaction_settings.dart';

const _chatId = 42;

class _ReactionSettingsApi extends Api {
  final Future<Object?> Function() reply;
  final requests =
      <({int opcode, Map<dynamic, dynamic> payload, bool silent})>[];

  _ReactionSettingsApi(this.reply);

  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) async {
    requests.add((opcode: opcode, payload: payload, silent: silent));
    return Packet(cmd: CmdType.ok, payload: await reply());
  }
}

ChatReactionSettings _settings(bool included, List<String> ids) =>
    ChatReactionSettings.fromMap({
      'isActive': true,
      'included': included,
      'reactionIds': ids,
    })!;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an explicit disabled summary does not require a request', () async {
    final api = _ReactionSettingsApi(() async => null);
    addTearDown(api.dispose);
    final settings = await MessagesModule(
      api,
    ).resolveChatReactionSettings(_chatId, {'isActive': false});

    expect(settings.isActive, isFalse);
    expect(settings.allows('👍'), isFalse);
    expect(api.requests, isEmpty);
  });

  test('a complete summary supplies a normalized allowlist', () async {
    final api = _ReactionSettingsApi(() async => null);
    addTearDown(api.dispose);
    final settings = await MessagesModule(api).resolveChatReactionSettings(
      _chatId,
      {
        'isActive': true,
        'included': true,
        'reactionIds': ['❤'],
      },
    );

    expect(settings.allows('❤️'), isTrue);
    expect(settings.allows('🔥'), isFalse);
    expect(api.requests, isEmpty);
  });

  test('excluded emoji are rejected and other emoji remain available', () {
    final settings = _settings(false, ['🔥']);
    expect(settings.allows('🔥'), isFalse);
    expect(settings.allows('👍'), isTrue);
  });

  test('an explicitly empty allowlist has no choices', () {
    final settings = _settings(true, []);
    expect(settings.allows('👍'), isFalse);
    expect(
      ReactionEmoji.available(
        animojis: const [Animoji(id: 1, emoji: '❤️')],
        fallback: AnimojiModule.fallbackReactions,
        settings: settings,
      ),
      isEmpty,
    );
  });

  test('an incomplete summary resolves to the requested chat only', () async {
    final response = Completer<Map<dynamic, dynamic>?>();
    final api = _ReactionSettingsApi(() => response.future);
    addTearDown(api.dispose);
    final pending = MessagesModule(api).resolveChatReactionSettings(_chatId, {
      'chatId': _chatId,
      'isActive': true,
      'included': true,
    });
    expect(api.requests.single.opcode, Opcode.reactionsSettingsGetByChatId);
    expect(api.requests.single.payload, {
      'chatIds': [_chatId],
    });
    expect(api.requests.single.silent, isTrue);
    response.complete({
      'chatReactionsSettings': [
        {'chatId': 41, 'isActive': false},
        {'chatId': _chatId, 'isActive': 'false'},
        {
          'chatId': _chatId,
          'isActive': true,
          'included': true,
          'reactionIds': ['🔥'],
        },
      ],
    });

    final settings = await pending;
    expect(settings.allows('🔥'), isTrue);
    expect(settings.allows('👍'), isFalse);
  });

  test('an explicit disable in the detailed response is applied', () async {
    final api = _ReactionSettingsApi(
      () async => {
        'chatReactionsSettings': [
          {'chatId': _chatId, 'isActive': false},
        ],
      },
    );
    addTearDown(api.dispose);

    final settings = await MessagesModule(
      api,
    ).resolveChatReactionSettings(_chatId, null);
    expect(settings.isActive, isFalse);
  });

  test('a summary for another chat cannot disable reactions', () async {
    final api = _ReactionSettingsApi(() async => null);
    addTearDown(api.dispose);
    final settings = await MessagesModule(
      api,
    ).resolveChatReactionSettings(_chatId, {'chatId': 41, 'isActive': false});
    expect(settings, same(ChatReactionSettings.unrestricted));
  });

  final unrecognizedReplies = <String, Object?>{
    'missing response': null,
    'non-map payload': [],
    'empty payload': {},
    'unknown response key': {
      'unexpectedSettings': [
        {'chatId': _chatId, 'isActive': false},
      ],
    },
    'unexpected container': {'chatReactionsSettings': {}},
    'empty list': {'chatReactionsSettings': []},
    'different chat': {
      'chatReactionsSettings': [
        {'chatId': 41, 'isActive': false},
      ],
    },
    'non-boolean activation': {
      'chatReactionsSettings': [
        {'chatId': _chatId, 'isActive': 'false'},
      ],
    },
    'unrecognized list key': {
      'chatReactionsSettings': [
        {
          'chatId': _chatId,
          'isActive': true,
          'included': true,
          'unknownIds': ['🔥'],
        },
      ],
    },
    'unexpected list members': {
      'chatReactionsSettings': [
        {
          'chatId': _chatId,
          'isActive': true,
          'included': true,
          'reactionIds': [1, '🔥'],
        },
      ],
    },
    'unrecognized list mode': {
      'chatReactionsSettings': [
        {
          'chatId': _chatId,
          'isActive': true,
          'included': 'true',
          'reactionIds': ['🔥'],
        },
      ],
    },
  };

  for (final entry in unrecognizedReplies.entries) {
    test('${entry.key} keeps reactions unrestricted', () async {
      final api = _ReactionSettingsApi(() async => entry.value);
      addTearDown(api.dispose);

      final settings = await MessagesModule(api).resolveChatReactionSettings(
        _chatId,
        {'isActive': true, 'updateTime': 1},
      );
      expect(settings, same(ChatReactionSettings.unrestricted));
    });
  }

  test('a network failure keeps reactions unrestricted', () async {
    final api = _ReactionSettingsApi(() async => throw TimeoutException(''));
    addTearDown(api.dispose);

    final settings = await MessagesModule(
      api,
    ).resolveChatReactionSettings(_chatId, null);
    expect(settings, same(ChatReactionSettings.unrestricted));
  });

  test('an empty animoji catalog uses the standard emoji', () {
    final choices = ReactionEmoji.available(
      animojis: const [],
      fallback: AnimojiModule.fallbackReactions,
      settings: ChatReactionSettings.unrestricted,
    );
    expect(
      choices.map((choice) => choice.emoji),
      AnimojiModule.fallbackReactions,
    );
  });

  test('allowed emoji remain available without a matching animoji', () {
    final settings = _settings(true, ['💡', '❤️']);
    final choices = ReactionEmoji.available(
      animojis: const [
        Animoji(id: 1, emoji: '❤', iconUrl: 'https://example.test/heart'),
        Animoji(id: 2, emoji: '🔥'),
      ],
      fallback: AnimojiModule.fallbackReactions,
      settings: settings,
    );

    expect(choices.map((choice) => choice.emoji), ['❤', '💡']);
    expect(choices.first.staticUrl, 'https://example.test/heart');
  });

  test(
    'the bundled emoji cover an exclusion list blocking all quick emoji',
    () async {
      await EmojiKeywordIndex.instance.ensureLoaded();
      final settings = _settings(false, AnimojiModule.fallbackReactions);
      final choices = ReactionEmoji.available(
        animojis: const [Animoji(id: 1, emoji: '🔥')],
        fallback: AnimojiModule.fallbackReactions,
        settings: settings,
      );

      expect(choices.map((choice) => choice.emoji), contains('😀'));
      expect(choices.every((choice) => settings.allows(choice.emoji)), isTrue);
    },
  );
}

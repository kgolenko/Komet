import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/models/chat_reaction_settings.dart';

class _ReactionSettingsApi extends Api {
  final List<Map<String, dynamic>> settings;

  _ReactionSettingsApi(this.settings);

  @override
  Future<Map<dynamic, dynamic>?> sendRequestMap(
    int opcode,
    Map<dynamic, dynamic> payload,
  ) async {
    expect(opcode, Opcode.reactionsSettingsGetByChatId);
    expect(payload, {
      'chatIds': [42],
    });
    return {'chatReactionsSettings': settings};
  }
}

void main() {
  test('disabled chat settings reject every reaction', () {
    final settings = ChatReactionSettings.fromMap({
      'isActive': false,
      'included': true,
      'reactionIds': ['👍'],
    })!;
    expect(settings.allows('👍'), isFalse);
  });

  test('included emoji are matched without the variation selector', () {
    final settings = ChatReactionSettings.fromMap({
      'isActive': true,
      'included': true,
      'reactionIds': ['❤'],
    })!;
    expect(settings.allows('❤️'), isTrue);
    expect(settings.allows('🔥'), isFalse);
  });

  test('excluded emoji are rejected and other emoji remain available', () {
    final settings = ChatReactionSettings.fromMap({
      'isActive': true,
      'included': false,
      'reactionIds': ['🔥'],
    })!;
    expect(settings.allows('🔥'), isFalse);
    expect(settings.allows('👍'), isTrue);
  });

  test('an empty allowlist does not fall back to all reactions', () {
    final settings = ChatReactionSettings.fromMap({
      'isActive': true,
      'included': true,
      'reactionIds': <String>[],
    })!;
    expect(settings.allows('👍'), isFalse);
  });

  test('a summary is resolved to the requested chat allowlist', () async {
    final api = _ReactionSettingsApi([
      {'chatId': 41, 'isActive': false},
      {
        'chatId': 42,
        'isActive': true,
        'included': true,
        'reactionIds': ['🔥'],
      },
    ]);
    addTearDown(api.dispose);
    final settings = await MessagesModule(
      api,
    ).resolveChatReactionSettings(42, {'isActive': true, 'updateTime': 1});
    expect(settings?.allows('🔥'), isTrue);
    expect(settings?.allows('👍'), isFalse);
  });

  test(
    'a missing response for a customized chat keeps reactions unavailable',
    () async {
      final api = _ReactionSettingsApi([]);
      addTearDown(api.dispose);
      final settings = await MessagesModule(
        api,
      ).resolveChatReactionSettings(42, {'isActive': true, 'updateTime': 1});
      expect(settings, isNull);
    },
  );
}

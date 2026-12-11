import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/frontend/screens/chats/chat/chat_controller.dart';
import 'package:komet/main.dart' as app show api;
import 'package:material_symbols_icons/symbols.dart';

import 'support/cached_chat.dart';

const _originalId = '100';
const _replyId = '900';
const _originalText = 'Synthetic original';
const _quotedText = 'Synthetic quote';
const _replyText = 'Synthetic answer';
const _originalTime = 1000;

CachedMessage _reply({bool deleted = false, int? quotedTime}) => testMessage(
  _replyId,
  _replyText,
  10000,
  payload: {
    'link': {
      'type': 'REPLY',
      'message': {
        'id': _originalId,
        'sender': testAccountId,
        'text': _quotedText,
        'time': ?quotedTime,
        if (deleted) 'status': 'REMOVED',
      },
    },
  },
);

Finder _row(String id) => find.byKey(ValueKey('msg_$id'));

Finder _inRow(String id, Finder matching) =>
    find.descendant(of: _row(id), matching: matching);

Future<void> _tapQuote(WidgetTester tester, [String text = _quotedText]) async {
  await tester.tap(_inRow(_replyId, find.text(text)).hitTestable());
  await pumpCachedChat(tester);
}

void _expectHighlighted(WidgetTester tester) {
  expect(
    _inRow(_originalId, find.text(_originalText)).hitTestable(),
    findsOneWidget,
  );
  expect(
    tester
        .widgetList<AnimatedContainer>(
          _inRow(_originalId, find.byType(AnimatedContainer)),
        )
        .any((widget) {
          final decoration = widget.decoration;
          return decoration is BoxDecoration &&
              ((decoration.color?.a ?? 0) - 0.12).abs() < 0.001;
        }),
    isTrue,
  );
}

class _HistoryApi implements Api {
  _HistoryApi({this.removed = false});

  final bool removed;
  final requests = <(int, Map<dynamic, dynamic>)>[];

  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) async {
    requests.add((opcode, payload));
    expect(silent, isTrue);
    final original = {
      'id': int.parse(_originalId),
      'time': _originalTime,
      'sender': testAccountId,
      'text': _originalText,
      if (removed) 'status': 'REMOVED',
    };
    final messages = switch (opcode) {
      Opcode.msgGet => [original],
      Opcode.chatHistory => [
        {'id': 99, 'time': _originalTime - 1, 'sender': testAccountId},
        original,
        {'id': 101, 'time': _originalTime + 1, 'sender': testAccountId},
      ],
      _ => throw StateError('Unexpected opcode: $opcode'),
    };
    return Packet(cmd: CmdType.ok, payload: {'messages': messages});
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const macOS = TargetPlatformVariant({TargetPlatform.macOS});
  tearDownAll(app.api.dispose);

  testWidgets('a cache miss loads a page using the server message timestamp', (
    tester,
  ) async {
    final reply = _reply(quotedTime: 42);
    await openCachedChat(tester, 'CHAT', [reply], visibleText: _replyText);

    final server = _HistoryApi();
    final history = ChatController(messagesApi: MessagesModule(server))
      ..myId = testAccountId
      ..chatId = testChatId
      ..messages = [reply];
    addTearDown(history.dispose);

    final found = await tester.runAsync(
      () => history.loadMessageWindow(targetId: _originalId, targetTime: 42),
    );
    expect(found, isTrue);
    expect(history.messages.map((message) => message.id), ['99', '100', '101']);
    expect(history.hasNewerHistory, isTrue);
    expect(server.requests[0].$1, Opcode.msgGet);
    expect(server.requests[0].$2, {
      'chatId': testChatId,
      'messageIds': [100],
    });
    expect(server.requests[1].$1, Opcode.chatHistory);
    expect(server.requests[1].$2['from'], _originalTime + 1);

    await tester.runAsync(history.restoreLatest);
    expect(history.hasNewerHistory, isFalse);
    expect(history.hasGap, isFalse);
    expect(history.messages.single.id, _replyId);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('a removed MSG_GET original leaves the loaded window intact', (
    tester,
  ) async {
    final reply = _reply();
    await openCachedChat(tester, 'CHAT', [reply], visibleText: _replyText);

    final server = _HistoryApi(removed: true);
    final history = ChatController(messagesApi: MessagesModule(server))
      ..myId = testAccountId
      ..chatId = testChatId
      ..messages = [reply];
    addTearDown(history.dispose);
    final found = await tester.runAsync(
      () => history.loadMessageWindow(targetId: _originalId, targetTime: 42),
    );
    expect(found, isFalse);
    expect(history.messages.single, reply);
    expect(server.requests.map((request) => request.$1), [Opcode.msgGet]);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets(
    'tapping a quote scrolls to the loaded original and highlights it',
    (tester) async {
      await openCachedChat(tester, 'CHAT', [
        testMessage(_originalId, _originalText, _originalTime),
        for (var index = 0; index < 35; index++)
          testMessage(
            '${200 + index}',
            'Synthetic message $index',
            1100 + index,
          ),
        _reply(),
      ], visibleText: _replyText);

      expect(
        _inRow(_originalId, find.text(_originalText)).hitTestable(),
        findsNothing,
      );
      await _tapQuote(tester);
      _expectHighlighted(tester);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: macOS,
  );

  testWidgets(
    'tapping a quote outside the window loads SQLite and can return',
    (tester) async {
      await openCachedChat(tester, 'CHAT', [
        testMessage(_originalId, _originalText, _originalTime),
        for (var index = 0; index < 620; index++)
          testMessage(
            '${200 + index}',
            'Synthetic message $index',
            _originalTime,
          ),
        _reply(quotedTime: 42),
      ], visibleText: _replyText);

      expect(_row(_originalId), findsNothing);
      await _tapQuote(tester);
      await pumpCachedChat(tester);
      _expectHighlighted(tester);

      await tester.tap(find.byIcon(Symbols.keyboard_arrow_down).hitTestable());
      await pumpCachedChat(tester);
      await pumpCachedChat(tester);
      expect(
        _inRow(_replyId, find.text(_replyText)).hitTestable(),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: macOS,
  );

  testWidgets(
    'tapping a deleted quote shows a notification in the same chat',
    (tester) async {
      await openCachedChat(tester, 'CHAT', [
        _reply(deleted: true),
      ], visibleText: _replyText);

      final route = ModalRoute.of(tester.element(find.text(_replyText)));
      final quote = _inRow(_replyId, find.text('Message deleted'));
      await tester.tap(quote.hitTestable());
      await pumpCachedChat(tester);

      expect(find.text('Message not found or deleted'), findsOneWidget);
      expect(_inRow(_replyId, find.text(_replyText)), findsOneWidget);
      expect(ModalRoute.of(tester.element(find.text(_replyText))), same(route));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: macOS,
  );
}

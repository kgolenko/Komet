import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/frontend/screens/chats/chat/chat_controller.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/main.dart' as app show api, commentsModule;
import 'package:material_symbols_icons/symbols.dart';

import 'support/cached_chat.dart';

const _originalId = '100';
const _replyId = '900';
const _originalText = 'Synthetic original';
const _quotedText = 'Synthetic quote';
const _replyText = 'Synthetic answer';
const _originalTime = 1000;

CachedMessage _reply({
  bool deleted = false,
  int? quotedTime,
  int chatId = testChatId,
  Object? linkChatId,
}) => testMessage(
  _replyId,
  _replyText,
  10000,
  chatId: chatId,
  payload: {
    'link': {
      'type': 'REPLY',
      'chatId': ?linkChatId,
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

class _RouteObserver extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
  }
}

Finder _row(String id) => find.byKey(ValueKey('msg_$id'));

Finder _inRow(String id, Finder matching) =>
    find.descendant(of: _row(id), matching: matching);

Future<void> _tapQuote(WidgetTester tester, [String text = _quotedText]) async {
  await tester.tap(_inRow(_replyId, find.text(text)).hitTestable());
  await pumpCachedChat(tester);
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

class _CommentPushApi implements Api {
  final controller = StreamController<Packet>.broadcast();

  @override
  Stream<Packet> get pushStream => controller.stream;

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

  for (final (name, type, chatId, linkChatId)
      in <(String, String, int, Object?)>[
        ('omitted source', 'CHAT', testChatId, null),
        ('explicit current group', 'CHAT', testChatId, testChatId),
        (
          'zero source with a cached Saved Messages chat',
          'CHAT',
          testChatId,
          0,
        ),
        ('unrecognized source', 'CHANNEL', testChatId, 'invalid'),
        ('dialog sign variant', 'DIALOG', testChatId, '-$testChatId'),
        (
          'known chat with the original in the current group',
          'CHAT',
          testChatId,
          46,
        ),
        ('Saved Messages', 'DIALOG', 0, 0),
      ]) {
    testWidgets(
      'a quote scrolls and highlights in the same route with $name',
      (tester) async {
        final observer = _RouteObserver();
        await openCachedChat(
          tester,
          type,
          [
            testMessage(
              _originalId,
              _originalText,
              _originalTime,
              chatId: chatId,
            ),
            for (var index = 0; index < 35; index++)
              testMessage(
                '${200 + index}',
                'Synthetic message $index',
                1100 + index,
                chatId: chatId,
              ),
            _reply(chatId: chatId, linkChatId: linkChatId),
          ],
          visibleText: _replyText,
          chatId: chatId,
          observers: [observer],
          otherChats: {if (chatId != 0) 0: const [], 46: const []},
        );

        expect(
          _inRow(_originalId, find.text(_originalText)).hitTestable(),
          findsNothing,
        );
        await _tapQuote(tester);
        _expectHighlighted(tester);
        expect(observer.pushes, 1);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: macOS,
    );
  }

  testWidgets('opens a known other chat when only it has the original', (
    tester,
  ) async {
    const sourceChatId = 46;
    final observer = _RouteObserver();
    await openCachedChat(
      tester,
      'CHAT',
      [_reply(linkChatId: sourceChatId, quotedTime: _originalTime)],
      visibleText: _replyText,
      observers: [observer],
      otherChats: {
        sourceChatId: [
          testMessage(
            _originalId,
            _originalText,
            _originalTime,
            chatId: sourceChatId,
          ),
        ],
      },
    );

    await _tapQuote(tester);
    await pumpCachedChat(tester);

    expect(observer.pushes, 2);
    expect(
      tester.widget<ChatScreen>(find.byType(ChatScreen)).chatId,
      sourceChatId,
    );
    _expectHighlighted(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('a comment quote stays in the post thread', (tester) async {
    final server = _CommentPushApi();
    app.commentsModule.attachPushHandlers(server);
    addTearDown(() async {
      app.commentsModule.attachPushHandlers(app.api);
      await server.controller.close();
    });

    final observer = _RouteObserver();
    await openCachedChat(
      tester,
      'CHANNEL',
      [testMessage(_originalId, _originalText, _originalTime)],
      visibleText: _originalText,
      comments: true,
      observers: [observer],
      otherChats: {46: const []},
    );
    final reply = _reply(linkChatId: 46);
    server.controller.add(
      Packet(
        cmd: CmdType.ok,
        opcode: Opcode.notifMessage,
        payload: {
          'chatId': testChatId,
          'postId': _originalId,
          'message': {
            ...reply.payload!,
            'id': _replyId,
            'sender': 1002,
            'time': reply.time,
            'text': _replyText,
          },
        },
      ),
    );
    await pumpCachedChat(tester);

    await _tapQuote(tester);

    expect(observer.pushes, 1);
    expect(
      tester.widget<ChatScreen>(find.byType(ChatScreen)).commentPostId,
      _originalId,
    );
    _expectHighlighted(tester);
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets(
    'tapping a quote outside the window loads SQLite and can return',
    (tester) async {
      await openCachedChat(
        tester,
        'CHAT',
        [
          testMessage(_originalId, _originalText, _originalTime),
          for (var index = 0; index < 620; index++)
            testMessage(
              '${200 + index}',
              'Synthetic message $index',
              _originalTime,
            ),
          _reply(quotedTime: 42, linkChatId: 0),
        ],
        visibleText: _replyText,
        otherChats: {0: const []},
      );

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

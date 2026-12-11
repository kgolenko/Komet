import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/animoji.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/main.dart' as app show animojiModule, api;
import 'package:material_symbols_icons/symbols.dart';

import 'support/cached_chat.dart';

const _messageText = 'Synthetic reaction target';

Future<void> _openCachedChat(
  WidgetTester tester,
  String type,
  List<CachedMessage> messages, {
  bool comments = false,
}) => openCachedChat(
  tester,
  type,
  messages,
  visibleText: _messageText,
  comments: comments,
);

Future<void> _rightClick(WidgetTester tester, String text) async {
  await tester.tap(
    find.text(text).hitTestable(),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await pumpCachedChat(tester);
}

void main() {
  const macOS = TargetPlatformVariant({TargetPlatform.macOS});
  setUpAll(() => expect(app.api.state.name, 'disconnected'));
  tearDownAll(app.api.dispose);

  for (final type in ['DIALOG', 'CHAT', 'GROUP', 'CHANNEL']) {
    testWidgets('$type right-click offers emoji without network settings', (
      tester,
    ) async {
      await _openCachedChat(tester, type, [
        testMessage('51', _messageText, 100),
      ]);
      expect(app.animojiModule.animojis, isEmpty);
      await _rightClick(tester, _messageText);

      for (final emoji in AnimojiModule.fallbackReactions) {
        expect(find.text(emoji).hitTestable(), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: macOS);
  }

  testWidgets('the channel post keeps reactions in an offline comments view', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHANNEL', [
      testMessage('51', _messageText, 100),
    ], comments: true);
    await _rightClick(tester, _messageText);
    expect(find.text('👍').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('the side strip and expanded picker work without the network', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHAT', [
      testMessage('51', _messageText, 100),
    ]);
    await tester.tap(find.text(_messageText).hitTestable());
    await tester.pump(const Duration(milliseconds: 210));
    await pumpCachedChat(tester);

    expect(find.text('👍').hitTestable(), findsOneWidget);
    final expand = find.byIcon(Symbols.keyboard_arrow_down).hitTestable();
    expect(expand, findsOneWidget);
    await tester.tap(expand);
    await pumpCachedChat(tester);
    expect(find.text('👍').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets(
    'mobile long press opens the same reaction picker',
    (tester) async {
      await _openCachedChat(tester, 'CHAT', [
        testMessage('51', _messageText, 100),
      ]);
      await tester.longPress(find.text(_messageText).hitTestable());
      await pumpCachedChat(tester);

      expect(find.text('👍').hitTestable(), findsOneWidget);
      expect(find.text('Select message'), findsOneWidget);
      await tester.tap(find.byIcon(Symbols.keyboard_arrow_down).hitTestable());
      await pumpCachedChat(tester);
      expect(find.text('👍').hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets('a failed reaction restores the previous state and notifies', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHAT', [
      testMessage('51', _messageText, 100),
    ]);
    final bubble = tester.widget<MessageBubble>(find.byType(MessageBubble));
    final reactions = bubble.reactionsListenable!;
    final updates = <String?>[];
    reactions.addListener(() {
      updates.add(reactions.value?['yourReaction'] as String?);
    });
    await _rightClick(tester, _messageText);
    await tester.tap(find.text('👍').hitTestable());
    await pumpCachedChat(tester);

    expect(updates, ['👍', null]);
    expect(reactions.value, isNull);
    expect(find.text('Could not update the reaction'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('local and control messages cannot be reacted to', (
    tester,
  ) async {
    final control = CachedMessage.fromPushPayload(testAccountId, testChatId, {
      'id': '52',
      'time': 110,
      'sender': testAccountId,
      'attaches': [
        {
          '_type': 'CONTROL',
          'event': 'add',
          'userIds': [1002],
        },
      ],
    });
    await _openCachedChat(tester, 'CHAT', [
      testMessage('51', _messageText, 100),
      testMessage('temp_53', 'Synthetic pending message', 120),
      control,
    ]);

    final rows = {
      for (final bubble in tester.widgetList<MessageBubble>(
        find.byType(MessageBubble),
      ))
        bubble.message.id: bubble,
    };
    expect(rows['51']!.onReactionTap, isNotNull);
    expect(rows['52']!.message.isControl, isTrue);
    expect(rows['52']!.onReactionTap, isNull);
    expect(rows['temp_53']!.onReactionTap, isNull);
    await _rightClick(tester, 'Synthetic pending message');
    expect(find.text('👍'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);
}

import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_message_actions_style.dart';
import 'package:komet/frontend/widgets/attachment/file_actions.dart';
import 'package:komet/frontend/widgets/message_actions_overlay.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';

const _reply = 'Reply';

Future<void> _openMenu(
  WidgetTester tester, {
  required List<ReactionEmoji> quickReactions,
  List<ReactionEmoji>? reactionEmojis,
  Future<List<ReactionEmoji>> Function()? loadReactionEmojis,
  ValueChanged<String>? onReact,
  String? selectedReaction,
  Offset tapPoint = const Offset(100, 100),
  VoidCallback? onReply,
  ValueChanged<MessageFileAction>? onFileAction,
  MessageActionsInteraction interaction = MessageActionsInteraction.click,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => GestureDetector(
          behavior: HitTestBehavior.opaque,
          onSecondaryTapDown: (details) {
            final controller = MessageActionsController();
            showMessageActions(
              context: context,
              originRect: const Rect.fromLTWH(40, 40, 160, 48),
              tapPoint: details.globalPosition,
              isMe: false,
              messageText: 'Synthetic message',
              copyText: null,
              controller: controller,
              style: MessageActionsStyle.list,
              interaction: interaction,
              onDispose: controller.dispose,
              allowDelete: false,
              onReply: onReply ?? () {},
              onReact: onReact,
              onFileAction: onFileAction,
              selectedReaction: selectedReaction,
              quickReactions: quickReactions,
              reactionEmojis: reactionEmojis,
              loadReactionEmojis: loadReactionEmojis,
            );
          },
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );
  await tester.tapAt(
    tapPoint,
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await tester.pumpAndSettle();
}

void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.macOS});

  testWidgets('desktop file menu dispatches each action after closing', (
    tester,
  ) async {
    final selected = <MessageFileAction>[];
    for (final label in ['Download', 'Save as…', 'Show in folder']) {
      await _openMenu(
        tester,
        quickReactions: const [],
        onFileAction: selected.add,
      );
      await tester.tap(find.text(label), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.text(label), findsNothing);
    }
    expect(selected, MessageFileAction.values);
  }, variant: desktop);

  testWidgets('right-click selects the highlighted quick reaction and closes', (
    tester,
  ) async {
    final picked = <String>[];
    await _openMenu(
      tester,
      quickReactions: const [
        ReactionEmoji(emoji: '👍'),
        ReactionEmoji(emoji: '❤️'),
      ],
      selectedReaction: '❤',
      onReact: picked.add,
    );

    final heart = find.text('❤️');
    expect(
      tester.getBottomLeft(heart).dy,
      lessThan(tester.getTopLeft(find.text(_reply)).dy),
    );
    expect(
      tester.getSemantics(heart).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    expect(find.text('🔥'), findsNothing);

    await tester.tap(heart, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(picked, ['❤️']);
    expect(find.text(_reply), findsNothing);
  });

  for (final interaction in [
    MessageActionsInteraction.click,
    MessageActionsInteraction.tap,
  ]) {
    testWidgets('${interaction.name} expands to the full reaction catalog', (
      tester,
    ) async {
      const catalog = [
        ReactionEmoji(emoji: '👍'),
        ReactionEmoji(emoji: '❤️'),
        ReactionEmoji(emoji: '🔥'),
        ReactionEmoji(emoji: '🤣'),
        ReactionEmoji(emoji: '😭'),
        ReactionEmoji(emoji: '😍'),
        ReactionEmoji(emoji: '🤖'),
        ReactionEmoji(emoji: '👾'),
      ];
      final picked = <String>[];
      await _openMenu(
        tester,
        tapPoint: const Offset(120, 200),
        quickReactions: catalog.take(6).toList(),
        reactionEmojis: catalog,
        selectedReaction: '👾',
        onReact: picked.add,
        interaction: interaction,
      );

      await tester.tap(find.byIcon(Symbols.keyboard_arrow_down).hitTestable());
      await tester.pumpAndSettle();
      for (final reaction in catalog) {
        expect(find.text(reaction.emoji).hitTestable(), findsOneWidget);
      }
      final selected = find.text('👾').hitTestable();
      expect(
        tester.getSemantics(selected).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      await tester.tap(selected);
      await tester.pumpAndSettle();
      expect(picked, ['👾']);
    });
  }

  testWidgets('right-click omits reactions when picking is unavailable', (
    tester,
  ) async {
    await _openMenu(tester, quickReactions: const [ReactionEmoji(emoji: '👍')]);
    expect(find.text('👍'), findsNothing);
    expect(find.text(_reply), findsOneWidget);
  });

  testWidgets('an unavailable animation keeps its Unicode reaction visible', (
    tester,
  ) async {
    final picked = <String>[];
    await _openMenu(
      tester,
      quickReactions: const [
        ReactionEmoji(
          emoji: '👍',
          animationUrl: 'https://example.test/reaction.json',
        ),
      ],
      onReact: picked.add,
    );
    final emoji = find.text('👍').hitTestable();
    expect(emoji, findsOneWidget);
    await tester.tap(emoji);
    await tester.pumpAndSettle();
    expect(picked, ['👍']);
  });

  testWidgets('the side picker remains usable while its catalog is loading', (
    tester,
  ) async {
    final pending = Completer<List<ReactionEmoji>>();
    final picked = <String>[];
    await _openMenu(
      tester,
      tapPoint: const Offset(120, 200),
      quickReactions: const [ReactionEmoji(emoji: '👍')],
      reactionEmojis: const [ReactionEmoji(emoji: '👍')],
      loadReactionEmojis: () => pending.future,
      onReact: picked.add,
      interaction: MessageActionsInteraction.tap,
    );

    await tester.tap(find.byIcon(Symbols.keyboard_arrow_down).hitTestable());
    await tester.pumpAndSettle();
    final emoji = find.text('👍').hitTestable();
    expect(emoji, findsOneWidget);
    pending.completeError(StateError('Synthetic catalog failure'));
    await tester.pumpAndSettle();
    expect(emoji, findsOneWidget);
    await tester.tap(emoji);
    await tester.pumpAndSettle();
    expect(picked, ['👍']);
  });

  testWidgets('right-click keeps reactions visible at the window edge', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(190, 210);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _openMenu(
      tester,
      tapPoint: const Offset(188, 208),
      quickReactions: const [
        ReactionEmoji(emoji: '👍'),
        ReactionEmoji(emoji: '❤️'),
        ReactionEmoji(emoji: '🔥'),
        ReactionEmoji(emoji: '🤣'),
        ReactionEmoji(emoji: '😭'),
        ReactionEmoji(emoji: '😍'),
      ],
      onReact: (_) {},
    );

    for (final emoji in ['👍', '❤️', '🔥', '🤣', '😭', '😍']) {
      final bounds = tester.getRect(find.text(emoji).hitTestable());
      expect(bounds.left, greaterThanOrEqualTo(0));
      expect(bounds.top, greaterThanOrEqualTo(0));
      expect(bounds.right, lessThanOrEqualTo(190));
      expect(bounds.bottom, lessThanOrEqualTo(210));
    }

    tester.view.physicalSize = const Size(160, 120);
    await tester.pumpAndSettle();
    final bounds = tester.getRect(find.text('😍').hitTestable());
    expect(bounds.right, lessThanOrEqualTo(160));
    expect(bounds.bottom, lessThanOrEqualTo(120));
  });

  testWidgets('right-click allows keyboard activation of menu actions', (
    tester,
  ) async {
    var replies = 0;
    final picked = <String>[];
    await _openMenu(
      tester,
      quickReactions: const [ReactionEmoji(emoji: '👍')],
      onReact: picked.add,
      onReply: () => replies++,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(replies, 1);
    expect(picked, isEmpty);
    expect(find.text(_reply), findsNothing);
  }, variant: desktop);

  testWidgets('Escape dismisses the right-click menu', (tester) async {
    await _openMenu(tester, quickReactions: const []);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text(_reply), findsNothing);
  }, variant: desktop);
}

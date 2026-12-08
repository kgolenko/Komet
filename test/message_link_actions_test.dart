import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/storage/draft_store.dart';
import 'package:komet/core/utils/text_format.dart';
import 'package:komet/frontend/widgets/desktop_shortcuts.dart';
import 'package:komet/frontend/widgets/formatted_message_text.dart';
import 'package:komet/frontend/widgets/message_link_copy_button.dart';
import 'package:komet/frontend/widgets/message_link_editor.dart';
import 'package:komet/frontend/widgets/rich_message_controller.dart';
import 'package:komet/frontend/widgets/selectable_message_text.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _app(Widget child, {TransitionBuilder? builder}) => MaterialApp(
  locale: const Locale('en'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: ThemeData(splashFactory: InkRipple.splashFactory),
  builder: builder,
  home: Scaffold(body: Center(child: child)),
);

void main() {
  test(
    'linked drafts keep URLs and still load older plain-text drafts',
    () async {
      SharedPreferences.setMockInitialValues({
        'chat_drafts': '{"7/41":"Plain text draft"}',
      });
      final drafts = DraftStore.instance;
      await drafts.load();
      expect(drafts.getDraft(7, 41)?.text, 'Plain text draft');
      expect(drafts.getDraft(7, 41)?.links, isEmpty);
      final links = [
        const FormatRange(
          format: TextFormat.link,
          start: 0,
          length: 5,
          attributes: {'url': 'https://example.invalid/guide'},
        ),
      ];
      await drafts.set(7, 42, 'Guide', links: links);
      expect(drafts.get(7, 42), 'Guide');
      expect(drafts.getDraft(7, 42)?.links.single.url, links.single.url);
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('chat_drafts'),
        contains('https://example.invalid/guide'),
      );
      await drafts.clear(7, 42);
      expect(drafts.getDraft(7, 42), isNull);
    },
  );

  test('link targets survive edits and restore from message elements', () {
    final composer = RichMessageController(text: 'guide and notes');
    addTearDown(composer.dispose);
    composer.setLink(
      const TextSelection(baseOffset: 0, extentOffset: 5),
      'https://example.invalid/guide',
    );
    composer.setLink(
      const TextSelection(baseOffset: 10, extentOffset: 15),
      'https://example.invalid/notes',
    );
    composer.text = 'See ${composer.text}';

    final content = composer.buildContent();
    final ranges = parseFormatElements(content.elements);
    expect(ranges.map((range) => range.start), [4, 14]);
    expect(ranges.map((range) => range.url), [
      'https://example.invalid/guide',
      'https://example.invalid/notes',
    ]);

    final edit = RichMessageController(text: content.text)
      ..setFormatRanges(ranges);
    addTearDown(edit.dispose);
    edit.selection = const TextSelection.collapsed(offset: 5);
    expect(edit.linkSelection?.textInside(edit.text), 'guide');
    edit.setLink(edit.linkSelection!, 'https://example.invalid/updated');
    expect(edit.elementsForSend().first['attributes'], {
      'url': 'https://example.invalid/updated',
    });
  });

  testWidgets(
    'Command K opens the link editor for a selection',
    (tester) async {
      final composer = RichMessageController(text: 'Read the guide');
      addTearDown(composer.dispose);
      var globalSearches = 0;
      await tester.pumpWidget(
        _app(
          MessageLinkShortcuts(
            controller: composer,
            child: TextField(controller: composer, autofocus: true),
          ),
          builder: (context, child) => DesktopShortcuts(
            onCommandK: () {
              globalSearches++;
              return true;
            },
            child: child!,
          ),
        ),
      );
      await tester.pump();
      composer.selection = const TextSelection(baseOffset: 9, extentOffset: 14);

      Future<void> press() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
        await tester.pumpAndSettle();
      }

      await press();
      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(globalSearches, 0);
      final address = find.descendant(
        of: dialog,
        matching: find.byType(TextField),
      );
      await tester.enterText(address, 'javascript:alert(1)');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      await tester.enterText(address, 'example.invalid/guide');
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(composer.text, 'Read the guide');
      expect(composer.elementsForSend().single['attributes'], {
        'url': 'https://example.invalid/guide',
      });

      composer.selection = TextSelection.collapsed(
        offset: composer.text.length,
      );
      await press();
      expect(globalSearches, 1);
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'desktop formatting toggles the selected text with links disabled',
    (tester) async {
      final composer = RichMessageController(text: 'Synthetic text');
      addTearDown(composer.dispose);
      await tester.pumpWidget(
        _app(
          MessageLinkShortcuts(
            controller: composer,
            enabled: false,
            child: TextField(controller: composer, autofocus: true),
          ),
        ),
      );
      await tester.pump();
      const selection = TextSelection(baseOffset: 0, extentOffset: 9);
      composer.selection = selection;

      final macOS =
          Theme.of(tester.element(find.byType(TextField))).platform ==
          TargetPlatform.macOS;
      final modifier = macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      Future<void> press(
        LogicalKeyboardKey key, {
        bool shift = false,
        PhysicalKeyboardKey? physicalKey,
      }) async {
        await tester.sendKeyDownEvent(modifier);
        if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(key, physicalKey: physicalKey);
        if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyUpEvent(modifier);
        await tester.pump();
      }

      await press(LogicalKeyboardKey.keyB);
      await press(LogicalKeyboardKey.keyI);
      await press(LogicalKeyboardKey.keyU);
      await press(LogicalKeyboardKey.keyX, shift: true);
      await press(LogicalKeyboardKey.period, shift: true);
      await press(LogicalKeyboardKey.keyM, shift: true);
      expect(
        parseFormatElements(
          composer.elementsForSend(),
        ).map((range) => range.format),
        unorderedEquals([
          TextFormat.strong,
          TextFormat.emphasized,
          TextFormat.underline,
          TextFormat.strikethrough,
          TextFormat.quote,
          TextFormat.monospaced,
        ]),
      );
      expect(composer.selection, selection);
      await press(LogicalKeyboardKey.keyB);
      expect(composer.isFormatActive(TextFormat.strong), isFalse);
      await press(
        macOS ? LogicalKeyboardKey.greater : LogicalKeyboardKey.period,
        shift: true,
        physicalKey: PhysicalKeyboardKey.period,
      );
      expect(composer.isFormatActive(TextFormat.quote), isFalse);
      await press(LogicalKeyboardKey.keyM, shift: true);
      expect(composer.isFormatActive(TextFormat.monospaced), isFalse);
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );

  test('editing restores and serializes a monospaced text range', () {
    final composer = RichMessageController(text: 'Text and code');
    addTearDown(composer.dispose);
    composer.setFormatRanges(const [
      FormatRange(format: TextFormat.monospaced, start: 9, length: 4),
    ]);

    expect(composer.buildContent().elements, [
      {'type': 'MONOSPACED', 'from': 9, 'length': 4},
    ]);
  });

  testWidgets('each URL has one copy action with its actual address', (
    tester,
  ) async {
    const text = 'Guide and (https://example.invalid/page_(one)).';
    const ranges = [
      FormatRange(
        format: TextFormat.link,
        start: 0,
        length: 5,
        attributes: {'url': 'https://example.invalid/guide'},
      ),
      FormatRange(format: TextFormat.strong, start: 0, length: 2),
    ];
    final clipboard = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    Widget body(bool showCopy) => FormattedMessageText(
      text: text,
      ranges: ranges,
      style: const TextStyle(fontSize: 16),
      showLinkCopyButtons: showCopy,
    );

    await tester.pumpWidget(_app(IntrinsicWidth(child: body(true))));
    final buttons = find.byType(MessageLinkCopyButton);
    expect(buttons, findsNWidgets(2));
    expect(tester.getSize(buttons.first).height, lessThan(24));
    await tester.tap(buttons.first);
    await tester.pump();
    await tester.tap(buttons.last);
    await tester.pumpAndSettle();
    expect(clipboard, [
      'https://example.invalid/guide',
      'https://example.invalid/page_(one)',
    ]);

    await tester.pumpWidget(_app(body(false)));
    expect(buttons, findsNothing);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('copy icons are excluded from the selected message text', (
    tester,
  ) async {
    final selection = MessageTextSelectionController();
    const text = 'Read https://example.invalid and continue';
    await tester.pumpWidget(
      _app(
        SelectableMessageText(
          controller: selection,
          initialGlobalPosition: Offset.zero,
          showHandles: false,
          onExit: () {},
          child: const FormattedMessageText(
            text: text,
            ranges: [],
            style: TextStyle(fontSize: 16),
            showLinkCopyButtons: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    selection.selectAll();
    expect(selection.selectedText, text);
  });
}

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/utils/text_format.dart';
import 'package:komet/frontend/screens/chats/chat/chat_controller.dart';
import 'package:komet/frontend/screens/chats/chat/message_edit_controller.dart';
import 'package:komet/frontend/screens/chats/chat/view/composer_text_field.dart';
import 'package:komet/frontend/widgets/rich_message_controller.dart';
import 'package:komet/l10n/app_localizations.dart';

void main() {
  const older = CachedMessage(
    id: '10',
    accountId: 1,
    chatId: 3,
    senderId: 1,
    text: 'Earlier text',
    time: 100,
  );
  const latest = CachedMessage(
    id: '11',
    accountId: 1,
    chatId: 3,
    senderId: 1,
    text: 'Sample text',
    time: 200,
    payload: {
      'elements': [
        {'type': 'STRONG', 'from': 0, 'length': 6},
        {
          'type': 'LINK',
          'from': 7,
          'length': 4,
          'attributes': {'url': 'https://example.test/'},
        },
      ],
    },
  );
  const incoming = CachedMessage(
    id: '12',
    accountId: 1,
    chatId: 3,
    senderId: 2,
    text: 'Someone else',
    time: 300,
  );

  late ChatController chat;
  late RichMessageController draftController;
  late MessageEditController edit;
  RichMessageController text() => edit.composer;
  late FocusNode focus;
  late List<({String text, List<Map<String, dynamic>> elements})> saved;

  setUp(() {
    chat = ChatController()
      ..chatId = 3
      ..myId = 1
      ..messages = [older, latest, incoming];
    draftController = RichMessageController();
    edit = MessageEditController(draftController);
    focus = FocusNode();
    saved = [];
  });

  tearDown(() {
    focus.dispose();
    edit.dispose();
    draftController.dispose();
    chat.dispose();
  });

  Future<void> openComposer(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: ListenableBuilder(
            listenable: edit,
            builder: (context, _) => ComposerTextField(
              controller: text(),
              focusNode: focus,
              style: const TextStyle(),
              decoration: const InputDecoration(),
              onSubmit: () {
                if (!edit.beginSave()) return;
                saved.add(text().buildContent());
                edit.finishSave(success: true);
              },
              onEditPrevious: () {
                if (!edit.canEditPrevious) return false;
                final target = chat.editableMessageBefore(edit.message);
                if (target == null) return false;
                return edit.start(target);
              },
              onCancelEdit: edit.cancel,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(TextField));
    await tester.pump();
  }

  testWidgets('ArrowUp opens the latest own text and goes to earlier text', (
    tester,
  ) async {
    await openComposer(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(edit.message, latest);
    expect(text().text, latest.text);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(edit.message, older);
    expect(text().text, older.text);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(edit.message, isNull);
    expect(text().text, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Enter saves an inline edit with its remapped entities', (
    tester,
  ) async {
    await openComposer(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: 'Updated Sample text',
        selection: TextSelection.collapsed(offset: 19),
      ),
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(edit.message, isNull);
    expect(text().text, isEmpty);
    expect(saved.single.text, 'Updated Sample text');
    expect(saved.single.elements, [
      {'type': 'STRONG', 'from': 8, 'length': 6},
      {
        'type': 'LINK',
        'from': 15,
        'length': 4,
        'attributes': {'url': 'https://example.test/'},
      },
    ]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Esc restores the draft text, selection and formatting', (
    tester,
  ) async {
    await openComposer(tester);
    const draft = TextEditingValue(
      text: 'Draft text',
      selection: TextSelection(baseOffset: 0, extentOffset: 5),
    );
    text().value = draft;
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    expect(edit.message, isNull);
    expect(text().text, draft.text);

    text().value = draft;
    text().toggleFormat(TextFormat.emphasized);
    expect(edit.start(latest), isTrue);
    expect(edit.draft.value, draft);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(edit.message, isNull);
    expect(text().value, draft);
    expect(text().isFormatActive(TextFormat.emphasized), isTrue);
    expect(saved, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('empty input and Shift+Enter do not submit an edit', (
    tester,
  ) async {
    await openComposer(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect(edit.message, latest);
    expect(saved, isEmpty);

    await tester.enterText(find.byType(TextField), '  ');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(edit.message, latest);
    expect(saved, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'macOS spelling keeps rich styles and provides a correction',
    (tester) async {
      const channel = MethodChannel('ru.komet.app/composer_spellcheck');
      final messenger = tester.binding.defaultBinaryMessenger;
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return [
          {
            'startIndex': 0,
            'endIndex': 4,
            'suggestions': ['World'],
          },
        ];
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await openComposer(tester);
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasFocus, isTrue);
      text().replaceContent(
        const TextEditingValue(
          text: 'Vrld',
          selection: TextSelection.collapsed(offset: 4),
        ),
        const [FormatRange(format: TextFormat.strong, start: 0, length: 4)],
      );
      await tester.pump(const Duration(milliseconds: 260));
      await tester.pump();

      expect(calls.single.method, 'SpellCheck.initiateSpellCheck');
      expect((calls.single.arguments as List).last, 'Vrld');
      final editable = tester.state<EditableTextState>(
        find.byType(EditableText),
      );
      final root = editable.buildTextSpan();
      final word = root.children!.single as TextSpan;
      expect(word.style!.fontWeight, FontWeight.w700);
      expect(word.style!.decorationStyle, TextDecorationStyle.wavy);

      await tester.tapAt(
        tester.getTopLeft(find.byType(EditableText)) + const Offset(12, 10),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text('World'), findsOneWidget);
      await tester.tap(find.text('World'));
      expect(text().text, 'World');
      expect(text().buildContent().elements, [
        {'type': 'STRONG', 'from': 0, 'length': 5},
      ]);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  test('failed save keeps the edit and blocks overlapping saves', () {
    edit.start(latest);
    expect(edit.beginSave(), isTrue);
    expect(edit.beginSave(), isFalse);
    expect(edit.cancel(), isFalse);
    edit.finishSave(success: false);
    expect(edit.message, latest);
    expect(text().text, latest.text);
    expect(edit.cancel(), isTrue);
  });
}

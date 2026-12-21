import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/config/app_chat_chrome.dart';
import 'package:komet/core/config/app_composer_background.dart';
import 'package:komet/core/config/app_composer_style.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/frontend/screens/chats/chat/desktop_attachments.dart';
import 'package:komet/frontend/screens/chats/chat/message_edit_controller.dart';
import 'package:komet/frontend/screens/chats/chat/upload_status.dart';
import 'package:komet/frontend/screens/chats/chat/video_note_controller.dart';
import 'package:komet/frontend/screens/chats/chat/view/composer_input.dart';
import 'package:komet/frontend/screens/chats/chat/view/desktop_attachment_preview.dart';
import 'package:komet/frontend/screens/chats/chat/voice_record_controller.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/frontend/widgets/rich_message_controller.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:material_symbols_icons/symbols.dart';

class _RecordingApi extends Api {
  Map<dynamic, dynamic>? sentMessage;

  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) async {
    expect(opcode, Opcode.msgSend);
    sentMessage = payload['message'] as Map;
    return Packet(
      cmd: CmdType.ok,
      payload: {
        'message': {'id': 23},
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('accepts regular files and rejects directories and links', () async {
    final folder = await Directory.systemTemp.createTemp(
      'komet-attachment-test',
    );
    addTearDown(() => folder.delete(recursive: true));
    final photo = await File('${folder.path}/photo.PNG').writeAsBytes([1]);
    final document = await File(
      '${folder.path}/document.pdf',
    ).writeAsBytes([2]);
    final extensionless = await File(
      '${folder.path}/extensionless',
    ).writeAsBytes([3]);
    final directory = await Directory('${folder.path}/directory.pdf').create();
    final link = await Link('${folder.path}/link.pdf').create(document.path);

    final attachments = await DesktopAttachment.fromPaths([
      photo.path,
      document.path,
      extensionless.path,
      directory.path,
      link.path,
      document.path,
    ]);

    expect(attachments.map((attachment) => attachment.name), [
      'photo.PNG',
      'document.pdf',
      'extensionless',
    ]);
    expect(attachments.map((attachment) => attachment.kind), [
      DesktopAttachmentKind.photo,
      DesktopAttachmentKind.file,
      DesktopAttachmentKind.file,
    ]);
  });

  test('file sends include the caption on their attachment message', () async {
    final api = _RecordingApi();
    final messages = MessagesModule(api);

    expect(
      await messages.sendFileMessage(17, 19, caption: 'Sample caption'),
      '23',
    );
    expect(api.sentMessage?['text'], 'Sample caption');
    expect(api.sentMessage?['attaches'], [
      {'_type': 'FILE', 'fileId': 19},
    ]);

    await messages.sendFileMessage(17, 19);
    expect(api.sentMessage?.containsKey('text'), isFalse);
  });

  for (final forwarded in [false, true]) {
    testWidgets(
      'renders a caption on a ${forwarded ? 'forwarded' : 'direct'} file',
      (tester) async {
        const caption = 'Synthetic file caption';
        final source = CachedMessage.fromPushPayload(7, 17, {
          'id': 23,
          'sender': 7,
          'text': caption,
          'time': 1000,
          'attaches': [
            {'_type': 'FILE', 'fileId': 19, 'name': 'sample.pdf', 'size': 26},
          ],
        });
        final message = forwarded
            ? MessagesModule.buildForwardMessage(
                myId: 7,
                targetChatId: 29,
                sourceChatId: 17,
                source: source,
                tempId: 'temp_31',
                time: 2000,
                status: 'sent',
              )
            : source;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: MessageBubble(
                message: message,
                isMe: true,
                myId: 7,
                chatType: 'CHAT',
              ),
            ),
          ),
        );
        expect(find.text('sample.pdf'), findsOneWidget);
        expect(find.text(caption), findsOneWidget);
      },
    );
  }

  testWidgets('pending files can be removed independently', (tester) async {
    final first = DesktopAttachment.clipboardImage(
      'image-one.png',
      Uint8List(0),
    );
    final second = DesktopAttachment.clipboardImage(
      'image-two.png',
      Uint8List(0),
    );
    final attachments = [first, second];

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => DesktopAttachmentPreview(
              attachments: attachments,
              onRemove: (attachment) =>
                  setState(() => attachments.remove(attachment)),
            ),
          ),
        ),
      ),
    );

    expect(find.text('image-one.png'), findsOneWidget);
    expect(find.text('image-two.png'), findsOneWidget);
    await tester.tap(find.byTooltip('Remove image-one.png'));
    await tester.pump();
    expect(find.text('image-one.png'), findsNothing);
    expect(find.text('image-two.png'), findsOneWidget);
    expect(attachments, [second]);
  });

  testWidgets(
    'pending attachments preserve composer focus and require send',
    (tester) async {
      final reply = ValueNotifier<CachedMessage?>(null);
      final forwards = ValueNotifier<List<CachedMessage>>([]);
      final hasText = ValueNotifier(false);
      final uploadStatus = ValueNotifier(const UploadStatus());
      final clipboardReady = ValueNotifier(false);
      final controller = RichMessageController();
      final edit = MessageEditController(controller);
      final focus = FocusNode();
      late BuildContext composerContext;
      var sends = 0;
      var schedules = 0;
      final voice = VoiceRecordController(
        contextOf: () => composerContext,
        isMounted: () => composerContext.mounted,
        myId: () => 7,
        onRecorded: (_, _, _) async {},
      );
      final note = VideoNoteController(
        contextOf: () => composerContext,
        isMounted: () => composerContext.mounted,
        onRecorded: (_, _) async {},
        formatElapsed: (milliseconds) => '$milliseconds',
        bottomInset: () => 0,
      );
      addTearDown(() {
        reply.dispose();
        forwards.dispose();
        hasText.dispose();
        uploadStatus.dispose();
        clipboardReady.dispose();
        edit.dispose();
        controller.dispose();
        focus.dispose();
        voice.dispose();
        note.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Builder(
            builder: (context) {
              composerContext = context;
              return Scaffold(
                bottomNavigationBar: ValueListenableBuilder<bool>(
                  valueListenable: clipboardReady,
                  builder: (context, ready, _) => ComposerInputBar(
                    chatType: 'CHAT',
                    chrome: ChatChromeStyle.color,
                    style: ComposerStyle.materialYou,
                    background: ComposerBackground.standard,
                    attachAnim: kAlwaysDismissedAnimation,
                    replyTo: reply,
                    forwardMessages: forwards,
                    myId: 7,
                    hasText: hasText,
                    uploadStatus: uploadStatus,
                    messageEdit: edit,
                    onEditPrevious: () => false,
                    onCancelEdit: edit.cancel,
                    onSaveEdit: () {},
                    hintText: 'Message',
                    messageFocusNode: focus,
                    voiceRec: voice,
                    note: note,
                    attachmentPreview: const Text('Pending attachment'),
                    onClipboardImage: ready ? (_) {} : null,
                    onClipboardImageError: ready ? (_) {} : null,
                    onToggleStickerPanel: () {},
                    onSendText: () => sends++,
                    onScheduleMessage: () => schedules++,
                    onOpenAttach: () {},
                    onOpenAttachScheduled: () {},
                    onSendHistory: (_) async {},
                    onCancelReply: () {},
                    onCancelForward: () {},
                    formatElapsed: (milliseconds) => '$milliseconds',
                    isMuted: false,
                    onToggleMute: () {},
                    showStickerButton: false,
                    showAttachButton: false,
                  ),
                ),
              );
            },
          ),
        ),
      );

      expect(sends, 0);
      expect(find.byIcon(Symbols.send), findsOneWidget);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      final editor = tester.state<EditableTextState>(find.byType(EditableText));
      expect(focus.hasPrimaryFocus, isTrue);
      for (final ready in [true, false]) {
        clipboardReady.value = ready;
        await tester.pump();
        expect(focus.hasPrimaryFocus, isTrue);
        expect(tester.state(find.byType(EditableText)), same(editor));
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(sends, 1);

      controller.text = 'Sample caption';
      hasText.value = true;
      await tester.pump();
      await tester.longPress(find.byIcon(Symbols.send));
      expect(schedules, 0);

      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(focus.hasPrimaryFocus, isTrue);
      edit.start(
        const CachedMessage(
          id: '1',
          accountId: 7,
          chatId: 42,
          senderId: 7,
          time: 100,
          text: 'Synthetic edit target',
        ),
      );
      await tester.pump();
      expect(tester.state(find.byType(EditableText)), same(editor));
      expect(focus.hasPrimaryFocus, isTrue);
      expect(find.text('Pending attachment'), findsNothing);
      expect(find.text('Editing message'), findsOneWidget);
      expect(find.byIcon(Symbols.check), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(focus.hasPrimaryFocus, isTrue);
      expect(tester.state(find.byType(EditableText)), same(editor));
      expect(find.text('Pending attachment'), findsOneWidget);
      expect(controller.text, 'Sample caption');

      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );

  for (final modifier in [
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.controlLeft,
  ]) {
    testWidgets(
      'stages the image with ${modifier.keyLabel} and preserves text paste',
      (tester) async {
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
        const channel = MethodChannel('ru.komet.app/desktop_attachments');
        final bytes = Uint8List.fromList([1, 2, 3]);
        Uint8List? clipboardImage = bytes;
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'readClipboardImage');
          return clipboardImage;
        });
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.getData') return {'text': 'plain text'};
          if (call.method == 'Clipboard.hasStrings') return {'value': true};
          return null;
        });
        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
          messenger.setMockMethodCallHandler(SystemChannels.platform, null);
        });
        final received = <Uint8List>[];
        final field = TextEditingController();
        addTearDown(field.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DesktopImagePaste(
                readClipboard: () async => null,
                onImage: received.add,
                onError: (_) => fail('reading clipboard failed'),
                child: TextField(controller: field),
              ),
            ),
          ),
        );
        await tester.tap(find.byType(TextField));
        await tester.pump();

        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(modifier);
        await tester.pump();
        expect(received, [bytes]);
        expect(field.text, isEmpty);

        clipboardImage = null;
        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(modifier);
        await tester.pump();
        expect(received, [bytes]);
        expect(field.text, 'plain text');
      },
      variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/frontend/widgets/formatted_message_text.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/frontend/widgets/message_link_copy_button.dart';
import 'package:komet/frontend/widgets/selectable_message_text.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/models/attachment.dart';

const _caption = 'Guide for readers';
const _url = 'https://example.invalid/guide';
const _message = CachedMessage(
  id: 'synthetic-share',
  accountId: 1,
  chatId: 2,
  senderId: 1,
  text: _caption,
  time: 1000,
  attachments: [ShareAttachment(title: 'Guide preview', url: _url)],
  payload: {
    'elements': [
      {
        'type': 'LINK',
        'from': 0,
        'length': 5,
        'attributes': {'url': _url},
      },
    ],
  },
);

void main() {
  for (final allowCopy in [true, false]) {
    testWidgets(
      allowCopy
          ? 'a link preview caption can copy only the selected word'
          : 'a restricted link preview does not offer clipboard actions',
      (tester) async {
        final selection = ValueNotifier<MessageTextSelectionRequest?>(null);
        addTearDown(selection.dispose);
        final clipboard = <String>[];
        final messenger = tester.binding.defaultBinaryMessenger;
        messenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
        addTearDown(
          () =>
              messenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );

        await tester.pumpWidget(
          MaterialApp(
            locale: const Locale('en'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Center(
                child: MessageBubble(
                  message: _message,
                  isMe: true,
                  myId: 1,
                  chatType: 'DIALOG',
                  allowCopyText: allowCopy,
                  textSelection: selection,
                  onExitTextSelection: (_) => selection.value = null,
                ),
              ),
            ),
          ),
        );
        expect(find.text('Guide preview'), findsOneWidget);
        expect(
          find.byType(MessageLinkCopyButton),
          allowCopy ? findsOneWidget : findsNothing,
        );

        final caption = find.byType(FormattedMessageText);
        selection.value = MessageTextSelectionRequest(
          id: _message.id,
          position: tester.getTopLeft(caption) + const Offset(8, 8),
          granularity: MessageTextSelectionGranularity.word,
        );
        await tester.pumpAndSettle();
        expect(find.text('Select all'), findsOneWidget);
        final copy = find.text('Copy');
        if (allowCopy) {
          await tester.tap(copy);
          await tester.pumpAndSettle();
          expect(clipboard, ['Guide']);
        } else {
          expect(copy, findsNothing);
          expect(clipboard, isEmpty);
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 3));
      },
      variant: TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
      }),
    );
  }
}

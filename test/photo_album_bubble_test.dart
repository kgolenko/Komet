import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/frontend/widgets/photo_viewer.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/models/animoji.dart';
import 'package:komet/models/attachment.dart';

CachedMessage _album(List<PhotoAttachment> photos, {String? caption}) =>
    CachedMessage(
      id: '1',
      accountId: 1,
      chatId: 2,
      senderId: 1,
      text: caption,
      time: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      status: 'sent',
      attachments: photos,
    );

List<PhotoAttachment> _remote(int count) => List.generate(
  count,
  (i) => PhotoAttachment(
    baseUrl: 'https://example.com/$i.jpg',
    width: 1200,
    height: 1600,
  ),
);

List<PhotoAttachment> _local(int count) => List.generate(
  count,
  (i) => PhotoAttachment(localPath: '/tmp/photo$i.jpg', width: 1200, height: 1600),
);

Future<void> _pumpBubble(
  WidgetTester tester,
  CachedMessage message, {
  Size physicalSize = const Size(1080, 2400),
  double devicePixelRatio = 2.5,
  ValueNotifier<Map<String, dynamic>?>? reactions,
}) async {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = devicePixelRatio;
  tester.view.padding = const FakeViewPadding(top: 210, bottom: 120);
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: MessageBubble(
            message: message,
            isMe: true,
            myId: 1,
            chatType: 'DIALOG',
            reactionsListenable: reactions,
            reactionAnimojiResolver: (emoji) => Animoji(id: 1, emoji: emoji),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

int _viewerIndex(WidgetTester tester) =>
    tester.widget<PhotoViewerScreen>(find.byType(PhotoViewerScreen)).initialIndex;

Size _bubbleSize(WidgetTester tester) => tester.getSize(
  find
      .ancestor(
        of: find.byType(ClipRRect).first,
        matching: find.byType(ConstrainedBox),
      )
      .first,
);

void main() {
  testWidgets(
    'adding reactions keeps a photo album the same width',
    (tester) async {
      final reactions = ValueNotifier<Map<String, dynamic>?>(null);
      addTearDown(reactions.dispose);
      await _pumpBubble(
        tester,
        _album(const [
          PhotoAttachment(),
          PhotoAttachment(),
        ], caption: 'Caption'),
        physicalSize: const Size(1400, 800),
        devicePixelRatio: 1,
        reactions: reactions,
      );
      final tile = find.byType(AspectRatio).first;
      final initialSize = tester.getSize(tile);

      reactions.value = {
        'totalCount': 2,
        'counters': [
          {'reaction': '🔥', 'count': 2},
        ],
      };
      await tester.pump();

      expect(find.text('2'), findsOneWidget);
      expect(tester.getSize(tile), initialSize);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets('album grid ignores safe area insets', (tester) async {
    await _pumpBubble(tester, _album(_remote(4)));

    final size = _bubbleSize(tester);
    expect(size.height, closeTo(size.width, 1));
  });

  testWidgets('tapping an album photo opens the viewer at its index', (
    tester,
  ) async {
    await _pumpBubble(tester, _album(_remote(4)));

    await tester.tap(find.byType(GestureDetector).at(2));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(_viewerIndex(tester), 2);
  });

  testWidgets('the +N tile opens the viewer', (tester) async {
    await _pumpBubble(tester, _album(_remote(6)));

    expect(find.text('+2'), findsOneWidget);

    await tester.tap(find.byType(GestureDetector).at(3));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PhotoViewerScreen), findsOneWidget);
    expect(_viewerIndex(tester), 3);
  });

  testWidgets('photos still uploading open from their local file', (
    tester,
  ) async {
    await _pumpBubble(tester, _album(_local(4)));

    await tester.tap(find.byType(GestureDetector).first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PhotoViewerScreen), findsOneWidget);
  });
}

import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/frontend/widgets/photo_viewer.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/models/attachment.dart';
import 'package:material_symbols_icons/symbols.dart';

CachedMessage _message({String? text}) => CachedMessage(
  id: '77',
  accountId: 1,
  chatId: 2,
  senderId: 5,
  text: text,
  time: DateTime.now().millisecondsSinceEpoch,
  status: 'sent',
  attachments: const [],
);

Future<void> _pumpViewer(
  WidgetTester tester, {
  CachedMessage? message,
  PhotoViewerActions? actions,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PhotoViewerScreen(
        photos: const [
          PhotoAttachment(baseUrl: 'https://example.com/a.jpg'),
          PhotoAttachment(baseUrl: 'https://example.com/b.jpg'),
        ],
        message: message,
        actions: actions,
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets(
    'copies from the desktop toolbar and image context menu',
    (tester) async {
      await _pumpViewerWithoutSource(tester);

      await tester.tap(find.byTooltip('Копировать'));
      await _expectCopyFailure(tester);

      await tester.tapAt(
        tester.getCenter(find.byType(InteractiveViewer)),
        buttons: kSecondaryMouseButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Копировать'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      await _expectCopyFailure(tester);
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  for (final (platform, modifier) in [
    (TargetPlatform.macOS, LogicalKeyboardKey.metaLeft),
    (TargetPlatform.windows, LogicalKeyboardKey.controlLeft),
    (TargetPlatform.linux, LogicalKeyboardKey.controlLeft),
  ]) {
    testWidgets(
      'registers the platform copy shortcut on ${platform.name}',
      (tester) async {
        await _pumpViewerWithoutSource(tester);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.pump();
        expect(find.text('Не удалось скопировать изображение'), findsNothing);

        await tester.sendKeyDownEvent(modifier);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
        await tester.sendKeyUpEvent(modifier);
        await _expectCopyFailure(tester);
      },
      variant: TargetPlatformVariant({platform}),
    );
  }

  testWidgets(
    'does not expose media copy controls on mobile',
    (tester) async {
      await _pumpViewerWithoutSource(tester);
      expect(find.byTooltip('Копировать'), findsNothing);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(find.text('Не удалось скопировать изображение'), findsNothing);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('uses original photo only when the current page is zoomed', (
    tester,
  ) async {
    final temp = Directory.systemTemp.createTempSync('komet-photo-zoom');
    addTearDown(() => temp.deleteSync(recursive: true));
    final photo = File('${temp.path}/synthetic.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 16, height: 9)));
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: PhotoViewerScreen(
          photos: [PhotoAttachment(localPath: photo.path)],
        ),
      ),
    );

    Finder image() => find.descendant(
      of: find.byType(InteractiveViewer),
      matching: find.byType(Image),
    );
    final transform = tester
        .widget<InteractiveViewer>(find.byType(InteractiveViewer))
        .transformationController!;
    expect(tester.widget<Image>(image()).image, isA<ResizeImage>());

    transform.value = Matrix4.diagonal3Values(2, 2, 1);
    await tester.pump();
    expect(tester.widget<Image>(image()).image, isA<FileImage>());

    transform.value = Matrix4.identity();
    await tester.pump();
    expect(tester.widget<Image>(image()).image, isA<ResizeImage>());
  });

  testWidgets('shows who sent the photo and when', (tester) async {
    await _pumpViewer(tester, message: _message());

    expect(find.textContaining('сегодня в'), findsOneWidget);
  });

  testWidgets('rotate button turns the photo by 90 degrees', (tester) async {
    await _pumpViewer(tester, message: _message());

    expect(
      tester.widget<RotatedBox>(find.byType(RotatedBox).first).quarterTurns,
      0,
    );

    await tester.tap(find.byIcon(Symbols.rotate_90_degrees_ccw));
    await tester.pump();

    expect(
      tester.widget<RotatedBox>(find.byType(RotatedBox).first).quarterTurns,
      1,
    );
  });

  testWidgets('shows the photo caption when there is one', (tester) async {
    await _pumpViewer(tester, message: _message(text: 'Делу время'));

    expect(find.text('Делу время'), findsOneWidget);
  });

  testWidgets('arrows step between photos', (tester) async {
    await _pumpViewer(tester, message: _message());

    expect(find.byIcon(Symbols.chevron_left), findsNothing);
    expect(find.byIcon(Symbols.chevron_right), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.chevron_right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Symbols.chevron_left), findsOneWidget);
    expect(find.byIcon(Symbols.chevron_right), findsNothing);

    await tester.tap(find.byIcon(Symbols.chevron_left));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Symbols.chevron_right), findsOneWidget);
  });

  testWidgets('arrow keys step between photos', (tester) async {
    await _pumpViewer(tester, message: _message());

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byIcon(Symbols.chevron_left), findsOneWidget);
    expect(find.byIcon(Symbols.chevron_right), findsNothing);
  });

  testWidgets('single tap hides the chrome, another tap brings it back', (
    tester,
  ) async {
    await _pumpViewer(tester, message: _message());

    double chromeOpacity() =>
        tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

    expect(chromeOpacity(), 1);

    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump();
    expect(chromeOpacity(), 0);

    await tester.tapAt(tester.getCenter(find.byType(PageView)));
    await tester.pump();
    expect(chromeOpacity(), 1);
  });

  testWidgets('three-dot menu appears only with actions', (tester) async {
    await _pumpViewer(tester, message: _message());
    expect(find.byIcon(Symbols.more_vert), findsNothing);

    await _pumpViewer(
      tester,
      message: _message(),
      actions: PhotoViewerActions(goToMessage: (_, _) {}, delete: (_, _) {}),
    );
    expect(find.byIcon(Symbols.more_vert), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Перейти к сообщению'), findsOneWidget);
    expect(find.text('Удалить'), findsOneWidget);
    expect(find.text('Сохранить как…'), findsOneWidget);
    expect(find.text('Переслать'), findsNothing);
  });

  testWidgets('menu action closes the viewer before running', (tester) async {
    var ran = false;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => PhotoViewerScreen(
                      photos: const [
                        PhotoAttachment(baseUrl: 'https://example.com/a.jpg'),
                      ],
                      message: _message(),
                      actions: PhotoViewerActions(
                        goToMessage: (_, _) => ran = true,
                      ),
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PhotoViewerScreen), findsOneWidget);

    await tester.tap(find.byIcon(Symbols.more_vert));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Перейти к сообщению'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }

    expect(ran, isTrue);
    expect(find.byType(PhotoViewerScreen), findsNothing);
  });
}

Future<void> _pumpViewerWithoutSource(WidgetTester tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      locale: Locale('ru'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: PhotoViewerScreen(photos: [PhotoAttachment()]),
    ),
  );
  await tester.pump();
}

Future<void> _expectCopyFailure(WidgetTester tester) async {
  await tester.pump();
  expect(find.text('Не удалось скопировать изображение'), findsOneWidget);
  await tester.pump(const Duration(seconds: 3));
  await tester.pump();
}

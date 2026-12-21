import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/core/storage/chat_wallpaper_store.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/main.dart' as app show api;

import 'support/cached_chat.dart';

Future<Color> _pixel(WidgetTester tester, GlobalKey key) async {
  final boundary =
      key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = boundary.toImageSync();
  try {
    final data = (await tester.runAsync(() => image.toByteData()))!;
    final offset = (image.width * 190 + image.width ~/ 2) * 4;
    return Color.fromARGB(
      data.getUint8(offset + 3),
      data.getUint8(offset),
      data.getUint8(offset + 1),
      data.getUint8(offset + 2),
    );
  } finally {
    image.dispose();
  }
}

void main() {
  setUpAll(() => expect(app.api.state.name, 'disconnected'));
  tearDownAll(app.api.dispose);

  for (final entry in {
    'dark': TelegramPalette.dark,
    'AMOLED': AppAppearance.amoled(TelegramPalette.dark),
    'light': TelegramPalette.light,
  }.entries) {
    testWidgets(
      'chat background on opening and rapid switches in ${entry.key}',
      (tester) async {
        AppVisualStyle.current.value = VisualStyle.telegram;
        addTearDown(
          () => AppVisualStyle.current.value = VisualStyle.materialYou,
        );
        final key = GlobalKey();
        final selected = ValueNotifier<int?>(testChatId);
        addTearDown(selected.dispose);
        await openCachedChat(
          tester,
          'CHAT',
          [testMessage('1', 'Sample', 100)],
          visibleText: 'Sample',
          otherChats: {
            46: [testMessage('2', 'Other', 110, chatId: 46)],
          },
          wrapChat: (_) => Theme(
            data: ThemeData(colorScheme: entry.value),
            child: RepaintBoundary(
              key: key,
              child: ValueListenableBuilder<int?>(
                valueListenable: selected,
                builder: (_, id, _) => id == null
                    ? const ColoredBox(color: Colors.white)
                    : ChatScreen(
                        key: ValueKey(id),
                        accountId: testAccountId,
                        chatId: id,
                        name: 'Sample chat',
                        imageUrl: '',
                        chatType: 'CHAT',
                        embedded: true,
                      ),
              ),
            ),
          ),
        );
        final expected = await _pixel(tester, key);
        if (entry.value.brightness == Brightness.dark) {
          expect(expected.computeLuminance(), lessThan(0.1));
        } else {
          expect(expected.computeLuminance(), inExclusiveRange(0.6, 0.95));
        }
        selected.value = null;
        await tester.pump();
        for (final id in [46, testChatId, 46]) {
          selected.value = id;
          await tester.pump();
          expect(await _pixel(tester, key), expected);
          await tester.pump(const Duration(milliseconds: 60));
          expect(await _pixel(tester, key), expected);
        }
        await pumpCachedChat(tester);
        final store = ChatWallpaperStore.instance;
        await store.setTheme(
          testAccountId,
          kGlobalWallpaperChatId,
          'facet',
          intensity: 0,
        );
        addTearDown(() => store.clear(testAccountId, kGlobalWallpaperChatId));
        await tester.pump();
        final custom = await _pixel(tester, key);
        expect(custom, isNot(expected));
        selected.value = null;
        await tester.pump();
        selected.value = testChatId;
        await tester.pump();
        expect(await _pixel(tester, key), custom);
        await pumpCachedChat(tester);
        await store.setTheme(testAccountId, 46, 'tide', intensity: 0);
        addTearDown(() => store.clear(testAccountId, 46));
        selected.value = 46;
        await tester.pump();
        expect(await _pixel(tester, key), custom);
        await tester.pump(const Duration(milliseconds: 60));
        final interrupted = await _pixel(tester, key);
        selected.value = testChatId;
        await tester.pump();
        final resumed = await _pixel(tester, key);
        await pumpCachedChat(tester);
        expect(resumed, interrupted);
        await tester.pumpWidget(const SizedBox.shrink());
      },
      variant: const TargetPlatformVariant({TargetPlatform.macOS}),
    );
  }
}

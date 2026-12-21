import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/app_bubble_behavior.dart';
import 'package:komet/core/config/app_bubble_shape.dart';
import 'package:komet/core/config/app_chat_chrome.dart';
import 'package:komet/core/config/app_composer_background.dart';
import 'package:komet/core/config/app_composer_style.dart';
import 'package:komet/core/config/app_nav_pill_style.dart';
import 'package:komet/core/config/app_spectrum_background.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/models/animoji.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppVisualStyle.current.value = VisualStyle.materialYou;
  });

  test(
    'telegram survives reload without overwriting custom settings',
    () async {
      await AppBubbleShape.save(BubbleStyle.desktop);
      await AppBubbleBehavior.save(BubbleBehavior.immutable);
      await AppChatChrome.save(ChatChromeStyle.liquidGlass);
      await AppComposerStyle.save(ComposerStyle.glossy);
      await AppComposerBackground.save(ComposerBackground.liquidGlass);
      await AppNavPillStyle.save(NavPillStyle.liquidGlass);
      await AppSpectrumBackground.save(true);
      await AppVisualStyle.save(VisualStyle.telegram);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppVisualStyle.prefKey), 'telegram');
      AppVisualStyle.current.value = VisualStyle.glossy;
      expect(await AppVisualStyle.load(), VisualStyle.telegram);
      expect(AppVisualStyle.current.value.glossyChrome, isFalse);
      expect(AppAppearance.fontId('inter'), 'system');
      expect(AppAppearance.chatChrome, ChatChromeStyle.color);
      expect(AppAppearance.composerStyle, ComposerStyle.materialYou);
      expect(AppAppearance.composerBackground, ComposerBackground.standard);
      expect(AppAppearance.bubbleStyle, BubbleStyle.mobile);
      expect(AppAppearance.bubbleBehavior, BubbleBehavior.mutable);
      expect(AppSpectrumBackground.isEnabled, isFalse);

      await AppVisualStyle.save(VisualStyle.liquidGlass);
      expect(await AppVisualStyle.load(), VisualStyle.liquidGlass);
      expect(AppVisualStyle.current.value.glossyChrome, isTrue);
      expect(AppAppearance.fontId('inter'), 'inter');
      expect(AppAppearance.chatChrome, ChatChromeStyle.liquidGlass);
      expect(AppAppearance.composerStyle, ComposerStyle.glossy);
      expect(AppAppearance.composerBackground, ComposerBackground.liquidGlass);
      expect(AppAppearance.bubbleStyle, BubbleStyle.desktop);
      expect(AppAppearance.bubbleBehavior, BubbleBehavior.immutable);
      expect(await AppNavPillStyle.load(), NavPillStyle.liquidGlass);
      expect(AppSpectrumBackground.isEnabled, isTrue);
    },
  );

  test('unrecognized style still falls back to Material You', () async {
    SharedPreferences.setMockInitialValues({AppVisualStyle.prefKey: 'unknown'});
    expect(await AppVisualStyle.load(), VisualStyle.materialYou);
    expect(VisualStyle.materialYou.glossyChrome, isFalse);
    expect(VisualStyle.glossy.glossyChrome, isTrue);
  });

  test('telegram palette separates panels from message colors', () {
    final light = TelegramPalette.light;
    final dark = TelegramPalette.dark;
    final amoled = AppAppearance.amoled(dark);
    expect(amoled.surface, Colors.black);
    expect(amoled.surfaceContainerLowest, Colors.black);
    expect(amoled.primary, dark.primary);
    expect(
      TelegramPalette.wallpaper(amoled).colors,
      everyElement(Colors.black),
    );
    expect(
      TelegramPalette.selectedChat(amoled),
      TelegramPalette.selectedChat(dark),
    );
    expect(TelegramPalette.compose(amoled), TelegramPalette.compose(dark));
    expect(light.primary, const Color(0xFF3390EC));
    expect(light.surface, Colors.white);
    expect(TelegramPalette.selectedChat(light), const Color(0xFF419FD9));
    expect(TelegramPalette.compose(light), light.primary);
    expect(TelegramPalette.badge(light, muted: false), light.primary);
    expect(TelegramPalette.badge(light, muted: true), const Color(0xFF9EADB8));
    expect(TelegramPalette.bubble(light, false), Colors.white);
    expect(TelegramPalette.bubble(light, true), const Color(0xFFEFFDDE));
    expect(dark.primary, const Color(0xFF6AB3F2));
    expect(dark.surface, const Color(0xFF17212B));
    expect(dark.surfaceContainerLowest, const Color(0xFF0F1521));
    expect(dark.surfaceContainer, const Color(0xFF24303D));
    expect(dark.surfaceContainerHigh, const Color(0xFF202B37));
    expect(dark.onSurface, const Color(0xFFF5F5F5));
    expect(dark.onSurfaceVariant, const Color(0xFF7E91A4));
    expect(dark.outline, const Color(0xFF8696A8));
    expect(TelegramPalette.selectedChat(dark), const Color(0xFF2B5278));
    expect(TelegramPalette.compose(dark), const Color(0xFF3A7BD5));
    expect(TelegramPalette.badge(dark, muted: false), const Color(0xFF3A7BD5));
    expect(TelegramPalette.badge(dark, muted: true), const Color(0xFF3E546A));
    expect(TelegramPalette.bubbleText(dark, false), dark.onSurface);
    expect(TelegramPalette.bubbleText(dark, true), const Color(0xFFE5ECF2));
    expect(TelegramPalette.bubbleTime(dark, false), const Color(0xFF6D7F8F));
    expect(TelegramPalette.bubbleTime(dark, true), const Color(0xFF7EA8D3));
    expect(TelegramPalette.bubble(dark, false), const Color(0xFF182533));
    expect(TelegramPalette.bubble(dark, true), const Color(0xFF2B5278));
  });

  test('telegram active rows keep text, previews and icons white', () {
    for (final cs in [TelegramPalette.light, TelegramPalette.dark]) {
      final row = TelegramPalette.activeRow(cs);
      expect(row.onSurface, Colors.white);
      expect(row.onSurfaceVariant, Colors.white);
      expect(row.outline, Colors.white);
      expect(row.primary, Colors.white);
      expect(row.onPrimary, TelegramPalette.selectedChat(cs));
    }
  });

  for (final width in [280.0, 900.0]) {
    testWidgets('telegram grouped messages fit a $width pane', (tester) async {
      AppVisualStyle.current.value = VisualStyle.telegram;
      final messages = [
        for (var i = 0; i < 3; i++)
          CachedMessage(
            accountId: 1,
            chatId: 2,
            id: '$i',
            senderId: i < 2 ? 3 : 1,
            text: 'x' * 70,
            time: i * 1000,
            status: 'sent',
          ),
      ];
      final reactions = ValueNotifier<Map<String, dynamic>?>(null);
      addTearDown(reactions.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: TelegramPalette.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: width,
              child: Column(
                children: [
                  for (var i = 0; i < messages.length; i++)
                    MessageBubble(
                      message: messages[i],
                      prevMessage: i > 0 ? messages[i - 1] : null,
                      nextMessage: i < 2 ? messages[i + 1] : null,
                      myId: 1,
                      isMe: i == 2,
                      chatType: 'CHAT',
                      reactionAnimojiResolver: (emoji) => Animoji(
                        id: 1,
                        emoji: emoji,
                        iconUrl: 'https://example.com/a.png',
                      ),
                      reactionsListenable: i == 2 ? reactions : null,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(CircleAvatar), findsOneWidget);
      final bubbles = find.byWidgetPredicate(
        (w) => w is Container && w.constraints?.maxWidth == 520,
      );
      expect(bubbles, findsNWidgets(3));
      final rects = [for (var i = 0; i < 3; i++) tester.getRect(bubbles.at(i))];
      expect(rects[1].top - rects[0].bottom, 2);
      expect(rects[2].top - rects[1].bottom, 8);
      for (final rect in rects) {
        expect(rect.width, lessThanOrEqualTo(520));
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(width));
      }
      reactions.value = {
        'totalCount': 2,
        'counters': [
          {'reaction': '👍', 'count': 2},
        ],
      };
      await tester.pump();
      expect(
        tester.getTopLeft(find.text('2')).dy,
        greaterThan(rects.last.bottom),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

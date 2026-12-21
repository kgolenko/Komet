import 'dart:convert';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/core/storage/chat_wallpaper_store.dart';
import 'package:komet/core/utils/format.dart';
import 'package:komet/core/utils/wallpaper_pattern.dart';
import 'package:komet/frontend/screens/chats/chat/view/chat_transitions.dart';
import 'package:komet/frontend/widgets/chat_wallpaper_sheet.dart';
import 'package:komet/frontend/widgets/chat_wallpaper_view.dart';
import 'package:komet/frontend/widgets/message_hover_actions.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app show api;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/cached_chat.dart';

Widget _host(Widget child, {bool dark = false, String locale = 'en'}) =>
    MaterialApp(
      theme: chatFocusTheme(dark ? ThemeData.dark() : ThemeData.light()),
      locale: Locale(locale),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(body: child),
    );

void main() {
  const desktop = TargetPlatformVariant({TargetPlatform.macOS});
  tearDownAll(app.api.dispose);

  testWidgets('Russian date labels use calendar days and local month forms', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const SizedBox(), locale: 'ru'));
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(tester.element(find.byType(Scaffold)))!;
    final jan = DateTime(2030, 1, 1, 1);
    expect(formatChatDate(jan, l10n, now: jan), 'Сегодня');
    expect(formatChatDate(DateTime(2029, 12, 31, 23), l10n, now: jan), 'Вчера');
    expect(
      formatChatDate(DateTime(2029, 12, 12), l10n, now: jan),
      contains('12 декабря 2029'),
    );
    expect(
      formatChatDate(DateTime(2029, 12, 12), l10n, now: DateTime(2029, 12, 22)),
      '12 декабря',
    );
  });

  testWidgets(
    'reverse history has one divider per day and only a live append animates',
    (tester) async {
      final now = DateTime.now();
      final today = DateUtils.dateOnly(now).millisecondsSinceEpoch;
      await openCachedChat(tester, 'CHAT', [
        testMessage('1', 'Sample previous', today - 1),
        testMessage('2', 'Sample first', today),
        testMessage('3', 'Sample second', today + 1),
      ], visibleText: 'Sample second');
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Yesterday')).dy,
        lessThan(tester.getTopLeft(find.text('Sample previous')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Today')).dy,
        greaterThan(tester.getTopLeft(find.text('Sample previous')).dy),
      );
      expect(
        tester.getTopLeft(find.text('Today')).dy,
        lessThan(tester.getTopLeft(find.text('Sample first')).dy),
      );
      final animation = find.descendant(
        of: find.byType(MessageEntrance),
        matching: find.byType(TweenAnimationBuilder<double>),
      );
      expect(animation, findsNothing);
      await tester.enterText(find.byType(TextField), 'Sample new');
      await tester.pump(const Duration(milliseconds: 350));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final entrance = find.ancestor(
        of: find.text('Sample new'),
        matching: animation,
      );
      expect(entrance, findsOneWidget);
      final opacity = find
          .descendant(of: entrance, matching: find.byType(Opacity))
          .first;
      expect(
        tester.widget<Opacity>(opacity).opacity,
        inExclusiveRange(0.0, 1.0),
      );
      await pumpCachedChat(tester);
      expect(tester.widget<Opacity>(opacity).opacity, 1);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'floating day follows reverse scrolling without a mounted divider and times out',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now()).millisecondsSinceEpoch;
      await openCachedChat(tester, 'CHAT', [
        for (var i = 1; i <= 80; i++)
          testMessage('$i', 'Sample row $i', today + i),
      ], visibleText: 'Sample row 80');
      final view = tester
          .widgetList<CustomScrollView>(find.byType(CustomScrollView))
          .firstWhere((v) => v.reverse);
      final scroll = view.controller!;
      const key = ValueKey('floating-chat-date');
      scroll.jumpTo(100);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        find.descendant(of: find.byKey(key), matching: find.text('Today')),
        findsOneWidget,
      );
      await tester.pump(const Duration(milliseconds: 950));
      scroll.jumpTo(50);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.byKey(key), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byKey(key), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'mouse actions keep geometry and respect selection and keyboard focus',
    (tester) async {
      final selection = ValueNotifier<Object?>(null);
      addTearDown(selection.dispose);
      final calls = <String>[];
      const bubble = Text('Synthetic bubble');
      await tester.pumpWidget(
        _host(
          Center(
            child: MessageActionScope(
              selection: selection,
              onReply: () => calls.add('reply'),
              onReact: () => calls.add('react'),
              onMenu: (_) => calls.add('menu'),
              child: Builder(
                builder: (context) =>
                    MessageActionScope.wrap(context, false, bubble),
              ),
            ),
          ),
        ),
      );
      final pos = tester.getCenter(find.byWidget(bubble));
      final reply = find.byTooltip('Reply').hitTestable();
      await tester.tapAt(pos);
      await tester.pumpAndSettle();
      expect(reply, findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(pos);
      await tester.pumpAndSettle();
      expect(tester.getCenter(find.byWidget(bubble)), pos);
      expect(reply, findsOneWidget);
      for (final name in ['Reply', 'Quick reaction', 'More actions']) {
        await tester.tap(find.byTooltip(name), kind: PointerDeviceKind.mouse);
      }
      expect(calls, ['reply', 'react', 'menu']);
      selection.value = Object();
      await tester.pumpAndSettle();
      expect(reply, findsNothing);
      await mouse.removePointer();
      selection.value = null;
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(reply, findsOneWidget);
      final theme = Theme.of(tester.element(reply));
      expect(
        theme.iconButtonTheme.style!.side!.resolve({
          WidgetState.focused,
        })!.color,
        theme.colorScheme.primary,
      );
    },
    variant: desktop,
  );

  testWidgets(
    'touch platform skips hover controls and reduced motion skips entrance',
    (tester) async {
      final selection = ValueNotifier<Object?>(null);
      addTearDown(selection.dispose);
      await tester.pumpWidget(
        _host(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: MessageActionScope(
              selection: selection,
              onReply: () {},
              onReact: () {},
              onMenu: (_) {},
              child: Builder(
                builder: (context) => MessageActionScope.wrap(
                  context,
                  true,
                  const MessageEntrance(
                    animate: true,
                    child: Text('Sample motion'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      expect(find.byType(MessageHoverActions), findsNothing);
      expect(
        find.descendant(
          of: find.byType(MessageEntrance),
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      expect(find.text('Sample motion'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgets(
    'desktop hover invokes the chat reply composer and the existing menu',
    (tester) async {
      AppVisualStyle.current.value = VisualStyle.telegram;
      addTearDown(() => AppVisualStyle.current.value = VisualStyle.materialYou);
      await openCachedChat(tester, 'CHAT', [
        testMessage('7', 'Sample hover', DateTime.now().millisecondsSinceEpoch),
      ], visibleText: 'Sample hover');
      expect(find.byType(DefaultChatWallpaper), findsOneWidget);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer();
      await mouse.moveTo(tester.getCenter(find.text('Sample hover')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      await tester.tap(
        find.byTooltip('Reply').hitTestable(),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('Sample hover'), findsNWidgets(2));
      await mouse.moveTo(tester.getCenter(find.text('Sample hover').first));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 160));
      await tester.tap(
        find.byTooltip('More actions').hitTestable(),
        kind: PointerDeviceKind.mouse,
      );
      await pumpCachedChat(tester);
      expect(find.text('Copy').hitTestable(), findsOneWidget);
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox.shrink());
    },
    variant: desktop,
  );

  testWidgets(
    'wallpaper gallery stores pattern adjustments and follows brightness',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ChatWallpaperStore.instance;
      await store.load();
      AppVisualStyle.current.value = VisualStyle.telegram;
      addTearDown(() => AppVisualStyle.current.value = VisualStyle.materialYou);
      await tester.pumpWidget(
        _host(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final pick = await showChatWallpaperSheet(
                  context,
                  current: null,
                );
                final selected = pick!.wallpaper!;
                await store.setTheme(
                  1,
                  2,
                  selected.themeId!,
                  intensity: selected.intensity,
                  patternBlur: selected.patternBlur,
                );
              },
              child: const Text('Test picker'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Test picker'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tide'));
      await tester.pumpAndSettle();
      final sliders = tester.widgetList<Slider>(find.byType(Slider));
      sliders.first.onChanged!(0.7);
      sliders.last.onChanged!(0.3);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(jsonDecode(prefs.getString('chat_wallpapers')!)['1/2'], {
        'theme': 'tide',
        'intensity': 0.7,
        'patternBlur': 0.3,
      });
      final wallpaper = store.get(1, 2)!;
      final colors = <List<Color>>[];
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          _host(ChatWallpaperView(wallpaper: wallpaper), dark: dark),
        );
        await tester.pumpAndSettle();
        final pattern = tester.widget<WallpaperPatternView>(
          find.byType(WallpaperPatternView),
        );
        expect(pattern.motif, WallpaperPattern.tide);
        expect(pattern.intensity, 0.7);
        expect(pattern.blur, 0.3);
        colors.add(pattern.colors);
      }
      expect(colors.first, isNot(colors.last));
    },
  );

  testWidgets(
    'pane fades the outgoing frame once and restores the reverse scroll offset',
    (tester) async {
      Widget pane(int id) {
        final key = GlobalKey();
        return _host(
          ChatPaneTransition(
            key: ValueKey(id),
            boundaryKey: key,
            chatId: id,
            child: RepaintBoundary(
              key: key,
              child: ListView.builder(
                key: PageStorageKey(id),
                reverse: true,
                itemExtent: 50,
                itemCount: 40,
                itemBuilder: (_, i) => Text('Sample $i'),
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(pane(1));
      await tester.pumpAndSettle();
      ScrollPosition position() =>
          tester.state<ScrollableState>(find.byType(Scrollable)).position;
      position().jumpTo(200);
      await tester.pumpAndSettle();
      await tester.pumpWidget(pane(2));
      expect(find.byType(RawImage), findsOneWidget);
      expect(position().pixels, 0);
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pump();
      expect(find.byType(RawImage), findsNothing);
      await tester.pumpWidget(pane(1));
      await tester.pumpAndSettle();
      expect(position().pixels, 200);
    },
  );
}

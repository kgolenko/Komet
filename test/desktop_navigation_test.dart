import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/frontend/screens/chats/chat_list_screen.dart';
import 'package:komet/frontend/screens/chats/search_screen.dart';
import 'package:komet/frontend/widgets/adaptive_panes.dart';
import 'package:komet/frontend/widgets/adaptive_shell.dart';
import 'package:komet/frontend/widgets/chat_menu_overlay.dart';
import 'package:komet/frontend/widgets/desktop_shortcuts.dart';
import 'package:komet/frontend/widgets/sliding_pill_nav.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app show api;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NavigationPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  final String directory;

  _NavigationPathProvider(this.directory);

  @override
  Future<String?> getApplicationSupportPath() async => directory;
}

Future<void> _useLocalDatabase(
  WidgetTester tester,
  List<Map<String, dynamic>> chats,
) async {
  final directory = Directory.systemTemp.createTempSync(
    'komet_navigation_test',
  );
  final previousProvider = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _NavigationPathProvider(directory.path);
  addTearDown(() async {
    await AppDatabase.close();
    PathProviderPlatform.instance = previousProvider;
    directory.deleteSync(recursive: true);
  });
  await tester.runAsync(() async {
    expect(app.api.state, SessionState.disconnected);
    await AppDatabase.init();
    await AppDatabase.saveProfile(ProfileData.stub(1));
    await AppDatabase.saveChats(chats);
  });
}

void main() {
  final macOS = TargetPlatformVariant({TargetPlatform.macOS});

  testWidgets('desktop shortcuts receive keys from the active editor', (
    tester,
  ) async {
    final actions = <String>[];
    bool record(String action) {
      actions.add(action);
      return true;
    }

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DesktopShortcuts(
          onCommandK: () => record('global search'),
          onChatSearch: () => record('chat search'),
          onNextUnreadChat: () => record('next unread chat'),
          onEscape: () => record('close'),
          child: child!,
        ),
        home: const Scaffold(body: TextField(autofocus: true)),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(actions, isEmpty);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(actions, [
      'global search',
      'chat search',
      'next unread chat',
      'close',
    ]);
  }, variant: macOS);

  testWidgets('Escape dismisses the menu before the chat and restores focus', (
    tester,
  ) async {
    final editorFocus = FocusNode();
    addTearDown(editorFocus.dispose);
    const editor = ValueKey('editor');
    var chatCloses = 0;

    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => DesktopShortcuts(
          onEscape: () {
            chatCloses++;
            return true;
          },
          child: child!,
        ),
        home: Scaffold(
          body: TextField(key: editor, autofocus: true, focusNode: editorFocus),
        ),
      ),
    );
    await tester.pump();
    expect(editorFocus.hasFocus, isTrue);
    showChatMenu(
      context: tester.element(find.byKey(editor)),
      anchorRect: const Rect.fromLTWH(32, 40, 140, 32),
      items: [ChatMenuItem(icon: Icons.copy, label: 'Menu item', onTap: () {})],
    );
    await tester.pumpAndSettle();
    expect(find.text('Menu item'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Menu item'), findsNothing);
    expect(chatCloses, 0);
    expect(editorFocus.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(chatCloses, 1);
  }, variant: macOS);

  testWidgets(
    'search keeps typing focus and opens the visible selected result',
    (tester) async {
      await _useLocalDatabase(tester, [
        for (var i = 1; i <= 14; i++)
          {
            'id': i + 10,
            'account_id': 1,
            'type': 'CHAT',
            'title': 'Synthetic row $i',
            'last_event_time': i,
            'cached_at': 1,
          },
      ]);

      DesktopChatSelection? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  opened = await Navigator.of(context)
                      .push<DesktopChatSelection>(
                        MaterialPageRoute(
                          builder: (_) =>
                              const SearchScreen(returnChatSelection: true),
                        ),
                      );
                },
                child: const Text('Open search'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => AppDatabase.loadActiveProfile());

      final field = find.byType(TextField);
      Future<void> query(String text) async {
        await tester.enterText(field, text);
        await tester.pump(const Duration(milliseconds: 300));
        await tester.runAsync(() async {
          await AppDatabase.searchChatsByTitle(1, text);
          await AppDatabase.searchContacts(1, text);
        });
        await tester.pump();
      }

      Finder selectedRow(String text) => find.ancestor(
        of: find.text(text),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && widget.properties.selected == true,
        ),
      );

      await query('Synthetic row');
      expect(selectedRow('Synthetic row 14'), findsOneWidget);
      for (var i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
      }
      expect(selectedRow('Synthetic row 2'), findsOneWidget);
      expect(
        tester.getRect(selectedRow('Synthetic row 2')).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(ListView)).bottom),
      );
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(selectedRow('Synthetic row 3'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened?.chatId, 13);

      await tester.tap(find.text('Open search'));
      await tester.pumpAndSettle();
      await tester.runAsync(() => AppDatabase.loadActiveProfile());
      await query('Synthetic row');
      await tester.enterText(field, 'Synthetic row 1');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(opened?.chatId, 13);
      await query('Synthetic row 2');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opened?.chatId, 12);
    },
    variant: macOS,
  );

  testWidgets(
    'telegram updates the active row in the narrow desktop sidebar',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      AppVisualStyle.current.value = VisualStyle.telegram;
      addTearDown(() => AppVisualStyle.current.value = VisualStyle.materialYou);
      await _useLocalDatabase(tester, [
        for (var i = 1; i <= 2; i++)
          {
            'id': i,
            'account_id': 1,
            'type': 'CHAT',
            'title': 'Synthetic $i',
            'last_event_time': i,
            'cached_at': 1,
            'last_msg_id': i,
            'last_msg_time': i,
            'unread_count': 1,
            'participants': '{}',
          },
      ]);
      final active = ValueNotifier<int>(1);
      addTearDown(active.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(colorScheme: TelegramPalette.light),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              width: AdaptivePanes.minPrimaryWidth,
              child: ValueListenableBuilder<int>(
                valueListenable: active,
                builder: (_, id, _) => ChatListScreen(
                  activeChatId: id,
                  onChatSelected: (chat) => active.value = chat.chatId,
                ),
              ),
            ),
          ),
        ),
      );
      final first = find.text('Synthetic 1');
      final second = find.text('Synthetic 2');
      for (
        var attempt = 0;
        attempt < 12 && first.evaluate().isEmpty;
        attempt++
      ) {
        await tester.runAsync(() => AppDatabase.loadChats(1));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final nav = find.byType(SlidingPillNav);
      expect(
        tester.getSize(nav),
        const Size(AdaptivePanes.minPrimaryWidth, SlidingPillNav.flatHeight),
      );
      expect(tester.widget<SlidingPillNav>(nav).flat, isTrue);
      Text navLabel(String label) => tester.widget<Text>(
        find.descendant(of: nav, matching: find.text(label)),
      );
      expect(navLabel('Чаты').style?.color, TelegramPalette.light.primary);
      expect(navLabel('Звонки').style?.color, TelegramPalette.light.outline);
      expect(
        find.descendant(of: nav, matching: find.byType(AnimatedPositioned)),
        findsNothing,
      );
      expect(tester.widget<Text>(first).style?.color, Colors.white);
      expect(
        tester.widget<Text>(second).style?.color,
        TelegramPalette.light.onSurface,
      );
      await tester.tap(second);
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(second).style?.color, Colors.white);
      expect(
        tester.widget<Text>(first).style?.color,
        TelegramPalette.light.onSurface,
      );
      expect(tester.takeException(), isNull);
    },
    variant: macOS,
  );

  testWidgets('right-click and next unread use the same loaded chat rows', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _useLocalDatabase(tester, [
      for (var i = 1; i <= 3; i++)
        {
          'id': i + 20,
          'account_id': 1,
          'type': 'CHAT',
          'title': 'Synthetic chat $i',
          'last_event_time': i,
          'cached_at': 1,
          'last_msg_id': i + 30,
          'last_msg_time': i,
          'unread_count': i == 3 ? 0 : 1,
          'participants': '{}',
        },
    ]);

    final selected = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChatListScreen(
          onChatSelected: (chat) => selected.add(chat.chatId),
        ),
      ),
    );
    final row = find.text('Synthetic chat 2');
    for (var attempt = 0; attempt < 12 && row.evaluate().isEmpty; attempt++) {
      await tester.runAsync(() => AppDatabase.loadChats(1));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(row, findsOneWidget);
    expect(ChatListScreen.openNextUnreadChat(), isTrue);
    expect(selected, [22]);

    await tester.tap(
      row,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Закрепить'), findsOneWidget);
    expect(find.text('В архив'), findsOneWidget);
    expect(find.text('Отключить уведомления'), findsOneWidget);
    final markRead = find.text('Отметить прочитанным');
    expect(markRead, findsOneWidget);
    expect(selected, [22]);

    await tester.tap(markRead);
    await tester.pumpAndSettle();
    for (var attempt = 0; attempt < 12; attempt++) {
      await tester.runAsync(() => AppDatabase.loadChats(1));
      await tester.pump();
    }
    expect(ChatListScreen.openNextUnreadChat(), isTrue);
    expect(selected, [22, 21]);
  }, variant: macOS);

  testWidgets('resizing an active chat keeps its editor and history', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 700);
    addTearDown(tester.view.reset);
    const editor = ValueKey('editor');
    const history = ValueKey('history');

    await tester.pumpWidget(
      MaterialApp(
        home: LayoutBuilder(
          builder: (context, constraints) => AdaptivePanes(
            split: constraints.maxWidth >= AdaptivePanes.desktopBreakpoint,
            detailOpen: true,
            primaryWidth: 300,
            dividerWidth: 10,
            primary: const Text('Chats'),
            divider: const SizedBox.expand(),
            detail: Material(
              child: Column(
                children: [
                  const TextField(key: editor),
                  Expanded(
                    child: ListView.builder(
                      key: history,
                      itemExtent: 40,
                      itemCount: 80,
                      itemBuilder: (context, index) => Text('Message $index'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byKey(editor), 'Draft message');
    final editorFinder = find.descendant(
      of: find.byKey(editor),
      matching: find.byType(EditableText),
    );
    final editState = tester.state<EditableTextState>(editorFinder);
    final scrollFinder = find.descendant(
      of: find.byKey(history),
      matching: find.byType(Scrollable),
    );
    final scrollState = tester.state<ScrollableState>(scrollFinder);
    scrollState.position.jumpTo(640);
    await tester.pump();
    expect(find.text('Chats'), findsOneWidget);

    Future<void> resize(double width) async {
      tester.view.physicalSize = Size(width, 700);
      await tester.pump();
      expect(tester.state(editorFinder), same(editState));
      expect(editState.widget.controller.text, 'Draft message');
      expect(tester.state(scrollFinder), same(scrollState));
      expect(scrollState.position.pixels, 640);
    }

    await resize(740);
    expect(find.text('Chats'), findsNothing);
    await resize(1100);
    expect(find.text('Chats'), findsOneWidget);
  }, variant: macOS);
}

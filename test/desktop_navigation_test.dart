import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/core/storage/draft_store.dart';
import 'package:komet/frontend/screens/chats/chat_list_screen.dart';
import 'package:komet/frontend/screens/chats/search_screen.dart';
import 'package:komet/frontend/widgets/max_link_nav.dart';
import 'package:komet/frontend/widgets/adaptive_panes.dart';
import 'package:komet/frontend/widgets/adaptive_shell.dart';
import 'package:komet/frontend/widgets/chat_menu_overlay.dart';
import 'package:komet/frontend/widgets/desktop_shortcuts.dart';
import 'package:komet/frontend/widgets/sliding_pill_nav.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app show api;
import 'package:material_symbols_icons/symbols.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SearchApi extends Fake implements Api {
  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) async => Packet(
    cmd: CmdType.ok,
    payload: {
      'result': [
        if (opcode == Opcode.chatSearch)
          {
            'chatId': 41,
            'message': {'id': 42, 'time': 43, 'text': 'Synthetic hit'},
          },
      ],
    },
  );
}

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

  testWidgets('embedded message and contact results select a conversation', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _useLocalDatabase(tester, [
      {
        'id': 41,
        'account_id': 1,
        'type': 'CHAT',
        'title': 'Synthetic group',
        'last_event_time': 1,
        'cached_at': 1,
      },
    ]);
    await tester.runAsync(
      () => AppDatabase.saveContacts([
        {
          'id': 51,
          'account_id': 1,
          'first_name': 'Synthetic contact',
          'phone': 123,
        },
      ]),
    );
    final query = TextEditingController(text: 'Synthetic');
    final focus = FocusNode();
    addTearDown(query.dispose);
    addTearDown(focus.dispose);
    final selected = <DesktopChatSelection>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SearchPanel(
            embedded: true,
            searchApi: _SearchApi(),
            controller: query,
            focusNode: focus,
            onChatSelected: selected.add,
            onClose: null,
            builder: (results) => results,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    final message = find.text('Synthetic hit');
    for (
      var attempt = 0;
      attempt < 12 && message.evaluate().isEmpty;
      attempt++
    ) {
      await tester.runAsync(() => AppDatabase.loadChats(1));
      await tester.pump();
    }
    await tester.tap(message);
    expect(selected.single.chatId, 41);
    expect(selected.single.initialMessageId, '42');
    expect(selected.single.initialMessageTime, 43);
    await tester.tap(find.text('Synthetic contact'));
    await tester.runAsync(() => AppDatabase.loadChats(1));
    await tester.pump();
    expect(selected.last.chatId, 1 ^ 51);
    expect(selected.last.chatType, 'DIALOG');
    expect(message, findsOneWidget);
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isFalse,
    );
  }, variant: macOS);

  testWidgets(
    'wide search stays beside the chat and narrow search uses a route',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final compact = defaultTargetPlatform == TargetPlatform.linux;
      final command = compact
          ? LogicalKeyboardKey.controlLeft
          : LogicalKeyboardKey.metaLeft;
      if (compact) {
        AppVisualStyle.current.value = VisualStyle.telegram;
        addTearDown(
          () => AppVisualStyle.current.value = VisualStyle.materialYou,
        );
      }
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(
        AdaptivePanes.desktopBreakpoint,
        720,
      );
      addTearDown(tester.view.reset);
      await _useLocalDatabase(tester, [
        for (var id = 31; id <= 32; id++)
          {
            'id': id,
            'account_id': 1,
            'type': 'CHAT',
            'title': 'Synthetic chat $id',
            'last_event_time': id,
            'cached_at': 1,
            'last_msg_id': id,
            'last_msg_time': id,
            'participants': '{}',
          },
      ]);
      final selected = <DesktopChatSelection>[];
      final detailFocus = FocusNode();
      addTearDown(detailFocus.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => DesktopShortcuts(
            onCommandK: ChatListScreen.openSearch,
            onEscape: ChatListScreen.closeSearch,
            child: child!,
          ),
          home: Row(
            children: [
              SizedBox(
                width: compact ? AdaptivePanes.minPrimaryWidth : 380,
                child: ChatListScreen(onChatSelected: selected.add),
              ),
              Expanded(
                child: Focus(
                  focusNode: detailFocus,
                  child: const Text('Synthetic detail'),
                ),
              ),
            ],
          ),
        ),
      );
      final row = find.text('Synthetic chat 31');
      final other = find.text('Synthetic chat 32');
      for (var attempt = 0; attempt < 12 && row.evaluate().isEmpty; attempt++) {
        await tester.runAsync(() => AppDatabase.loadChats(1));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(row).dy,
        greaterThan(tester.getTopLeft(other).dy),
      );
      await DraftStore.instance.set(1, 31, 'Synthetic draft');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(row).dy, lessThan(tester.getTopLeft(other).dy));
      await DraftStore.instance.clear(1, 31);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(row).dy,
        greaterThan(tester.getTopLeft(other).dy),
      );

      final field = find.byType(TextField);
      final detail = find.text('Synthetic detail');
      final detailRect = tester.getRect(detail);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      await tester.tap(field);
      await tester.pumpAndSettle();
      expect(find.text('Начните вводить запрос'), findsOneWidget);
      expect(row, findsNothing);
      expect(navigator.canPop(), isFalse);
      await tester.enterText(field, 'chat 31');
      await tester.pump(const Duration(milliseconds: 300));
      for (var attempt = 0; attempt < 12 && row.evaluate().isEmpty; attempt++) {
        await tester.runAsync(() => AppDatabase.loadChats(1));
        await tester.pump();
      }
      expect(tester.getRect(row).right, lessThan(380));
      expect(other, findsNothing);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(selected.single.chatId, 31);
      expect(navigator.canPop(), isFalse);
      expect(tester.getRect(detail), detailRect);
      expect(row, findsOneWidget);
      expect(other, findsNothing);
      detailFocus.requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(other, findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, isEmpty);

      await tester.sendKeyDownEvent(command);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(command);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
      expect(other, findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(other, findsOneWidget);

      await tester.tap(field);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Symbols.close));
      await tester.pumpAndSettle();
      expect(other, findsOneWidget);

      final context = tester.element(detail);
      await tester.runAsync(
        () => openChatAtMessage(context, 32, messageId: '33', messageTime: 34),
      );
      await tester.pumpAndSettle();
      expect(selected.last.chatId, 32);
      expect(selected.last.initialMessageId, '33');
      expect(navigator.canPop(), isFalse);

      tester.view.physicalSize = const Size(
        AdaptivePanes.desktopBreakpoint - 1,
        720,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Symbols.search));
      await tester.pumpAndSettle();
      expect(find.byType(SearchScreen), findsOneWidget);
      expect(navigator.canPop(), isTrue);
      await tester.runAsync(() => AppDatabase.loadActiveProfile());
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.linux,
    }),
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

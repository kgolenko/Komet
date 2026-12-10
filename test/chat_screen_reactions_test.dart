import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/animoji.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/cache/message_session_cache.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/frontend/widgets/message_bubble.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app show animojiModule, api;
import 'package:material_symbols_icons/symbols.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountId = 1001;
const _chatId = 45;
const _messageText = 'Synthetic reaction target';

class _TestPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TestPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

CachedMessage _message(String id, String text, int time) => CachedMessage(
  id: id,
  accountId: _accountId,
  chatId: _chatId,
  senderId: _accountId,
  text: text,
  time: time,
);

Future<void> _openCachedChat(
  WidgetTester tester,
  String type,
  List<CachedMessage> messages, {
  bool comments = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  MacOSFlutterLocalNotificationsPlugin.registerWith();
  const notificationPlugin = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(notificationPlugin, (_) async => null);
  addTearDown(
    () => messenger.setMockMethodCallHandler(notificationPlugin, null),
  );

  final directory = Directory.systemTemp.createTempSync('komet_reactions_test');
  final provider = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _TestPathProvider(directory.path);
  addTearDown(() async {
    MessageSessionCache.clearAll();
    chats.resetForAccountSwitch();
    await AppDatabase.close();
    PathProviderPlatform.instance = provider;
    directory.deleteSync(recursive: true);
  });

  await tester.runAsync(() async {
    await AppDatabase.init();
    await AppDatabase.saveProfile(ProfileData.stub(_accountId));
    await AppDatabase.saveChats([
      CachedChat(
        id: _chatId,
        accountId: _accountId,
        type: type,
        title: 'Synthetic chat',
        unreadCount: 0,
        lastEventTime: messages.last.time,
        lastMsgTime: messages.last.time,
        lastMsgId: int.tryParse(messages.last.id),
        cachedAt: 100,
        dontDisturbUntil: ChatsModule.muteOff,
        isOnline: false,
        seenTime: 0,
        participants: const {},
      ).toDbRow(),
    ]);
    await AppDatabase.saveMessages(messages.map((m) => m.toDbRow()).toList());
    chats.markHistoryFetched(_chatId);
  });

  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ChatScreen(
        chatId: _chatId,
        name: 'Synthetic chat',
        imageUrl: '',
        chatType: type,
        embedded: true,
        commentPostId: comments ? messages.first.id : null,
        postMessage: comments ? messages.first : null,
      ),
    ),
  );

  final target = find.text(_messageText).hitTestable();
  for (var frame = 0; frame < 12 && target.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => AppDatabase.sumUnread(_accountId));
  }
  expect(target, findsOneWidget);
  await tester.runAsync(() => AppDatabase.sumUnread(_accountId));
  await _pumpMenu(tester);
}

Future<void> _pumpMenu(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _rightClick(WidgetTester tester, String text) async {
  await tester.tap(
    find.text(text).hitTestable(),
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await _pumpMenu(tester);
}

void main() {
  const macOS = TargetPlatformVariant({TargetPlatform.macOS});
  setUpAll(() => expect(app.api.state.name, 'disconnected'));
  tearDownAll(app.api.dispose);

  for (final type in ['DIALOG', 'CHAT', 'GROUP', 'CHANNEL']) {
    testWidgets('$type right-click offers emoji without network settings', (
      tester,
    ) async {
      await _openCachedChat(tester, type, [_message('51', _messageText, 100)]);
      expect(app.animojiModule.animojis, isEmpty);
      await _rightClick(tester, _messageText);

      for (final emoji in AnimojiModule.fallbackReactions) {
        expect(find.text(emoji).hitTestable(), findsOneWidget);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    }, variant: macOS);
  }

  testWidgets('the channel post keeps reactions in an offline comments view', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHANNEL', [
      _message('51', _messageText, 100),
    ], comments: true);
    await _rightClick(tester, _messageText);
    expect(find.text('👍').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('the side strip and expanded picker work without the network', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHAT', [_message('51', _messageText, 100)]);
    await tester.tap(find.text(_messageText).hitTestable());
    await tester.pump(const Duration(milliseconds: 210));
    await _pumpMenu(tester);

    expect(find.text('👍').hitTestable(), findsOneWidget);
    final expand = find.byIcon(Symbols.keyboard_arrow_down).hitTestable();
    expect(expand, findsOneWidget);
    await tester.tap(expand);
    await _pumpMenu(tester);
    expect(find.text('👍').hitTestable(), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('a failed reaction restores the previous state and notifies', (
    tester,
  ) async {
    await _openCachedChat(tester, 'CHAT', [_message('51', _messageText, 100)]);
    final bubble = tester.widget<MessageBubble>(find.byType(MessageBubble));
    final reactions = bubble.reactionsListenable!;
    final updates = <String?>[];
    reactions.addListener(() {
      updates.add(reactions.value?['yourReaction'] as String?);
    });
    await _rightClick(tester, _messageText);
    await tester.tap(find.text('👍').hitTestable());
    await _pumpMenu(tester);

    expect(updates, ['👍', null]);
    expect(reactions.value, isNull);
    expect(find.text('Could not update the reaction'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);

  testWidgets('local and control messages cannot be reacted to', (
    tester,
  ) async {
    final control = CachedMessage.fromPushPayload(_accountId, _chatId, {
      'id': '52',
      'time': 110,
      'sender': _accountId,
      'attaches': [
        {
          '_type': 'CONTROL',
          'event': 'add',
          'userIds': [1002],
        },
      ],
    });
    await _openCachedChat(tester, 'CHAT', [
      _message('51', _messageText, 100),
      _message('temp_53', 'Synthetic pending message', 120),
      control,
    ]);

    final rows = {
      for (final bubble in tester.widgetList<MessageBubble>(
        find.byType(MessageBubble),
      ))
        bubble.message.id: bubble,
    };
    expect(rows['51']!.onReactionTap, isNotNull);
    expect(rows['52']!.message.isControl, isTrue);
    expect(rows['52']!.onReactionTap, isNull);
    expect(rows['temp_53']!.onReactionTap, isNull);
    await _rightClick(tester, 'Synthetic pending message');
    expect(find.text('👍'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  }, variant: macOS);
}

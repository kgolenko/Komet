import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/cache/message_session_cache.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

const testAccountId = 1001;
const testChatId = 45;

class _TestPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _TestPathProvider(this.path);

  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

CachedMessage testMessage(
  String id,
  String text,
  int time, {
  Map<String, dynamic>? payload,
}) => CachedMessage(
  id: id,
  accountId: testAccountId,
  chatId: testChatId,
  senderId: testAccountId,
  text: text,
  time: time,
  payload: payload,
);

Future<void> openCachedChat(
  WidgetTester tester,
  String type,
  List<CachedMessage> messages, {
  required String visibleText,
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

  final directory = Directory.systemTemp.createTempSync(
    'komet_cached_chat_test',
  );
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
    await AppDatabase.saveProfile(ProfileData.stub(testAccountId));
    await AppDatabase.saveChats([
      CachedChat(
        id: testChatId,
        accountId: testAccountId,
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
    chats.markHistoryFetched(testChatId);
  });

  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ChatScreen(
        chatId: testChatId,
        name: 'Synthetic chat',
        imageUrl: '',
        chatType: type,
        embedded: true,
        commentPostId: comments ? messages.first.id : null,
        postMessage: comments ? messages.first : null,
      ),
    ),
  );

  final target = find.text(visibleText).hitTestable();
  for (var frame = 0; frame < 12 && target.evaluate().isEmpty; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(() => AppDatabase.sumUnread(testAccountId));
  }
  expect(target, findsOneWidget);
  await tester.runAsync(() => AppDatabase.sumUnread(testAccountId));
  await pumpCachedChat(tester);
}

Future<void> pumpCachedChat(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.runAsync(() => AppDatabase.sumUnread(testAccountId));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

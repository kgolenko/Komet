import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/backend/modules/account/account_models.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/core/push/macos_notifications.dart';
import 'package:komet/core/storage/app_database.dart';
import 'package:komet/core/storage/token_storage.dart';
import 'package:komet/frontend/screens/chats/chat_screen.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app show api;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountId = 1001;
const _chatId = -2001;
const _newMessage = 'New message';

class _NotificationPathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _NotificationPathProvider(this.directory);

  final String directory;

  @override
  Future<String?> getApplicationSupportPath() async => directory;
}

class _DeferredReadApi extends Api {
  final sent = Completer<void>();
  final response = Completer<Packet>();

  @override
  Future<Packet> sendRequest(
    int opcode,
    Map<dynamic, dynamic> payload, {
    bool silent = false,
  }) {
    sent.complete();
    return response.future;
  }
}

CachedChat _chat({bool muted = false}) => CachedChat(
  id: _chatId,
  accountId: _accountId,
  type: 'CHAT',
  title: 'Synthetic group',
  unreadCount: 1,
  lastEventTime: 100,
  cachedAt: 100,
  dontDisturbUntil: muted ? ChatsModule.muteForever : ChatsModule.muteOff,
  isOnline: false,
  seenTime: 0,
  participants: const {},
);

CachedMessage _message({int senderId = 1002}) => CachedMessage(
  id: '3001',
  accountId: _accountId,
  chatId: _chatId,
  senderId: senderId,
  text: '  Synthetic notification body  ',
  time: 100,
);

Future<void> _openTestDatabase() async {
  final directory = Directory.systemTemp.createTempSync(
    'komet_notifications_test',
  );
  final previousProvider = PathProviderPlatform.instance;
  PathProviderPlatform.instance = _NotificationPathProvider(directory.path);
  addTearDown(() async {
    await AppDatabase.close();
    PathProviderPlatform.instance = previousProvider;
    directory.deleteSync(recursive: true);
  });

  await AppDatabase.init();
  await AppDatabase.saveProfile(ProfileData.stub(_accountId));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Dock clears when a read overlaps a pending badge update', () async {
    SharedPreferences.setMockInitialValues({});
    await _openTestDatabase();
    const channel = MethodChannel('ru.komet.app/desktop_notifications');
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      plugin,
      (call) async => call.method == 'initialize' ? true : null,
    );
    final initialBadge = Completer<void>();
    final unreadBadge = Completer<void>();
    final acknowledgeUnreadBadge = Completer<void>();
    final clearedBadge = Completer<void>();
    final badgeCounts = <int>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'setBadge');
      final count = call.arguments as int;
      badgeCounts.add(count);
      if (count == 1) {
        unreadBadge.complete();
        await acknowledgeUnreadBadge.future;
      } else if (!initialBadge.isCompleted) {
        initialBadge.complete();
      } else {
        clearedBadge.complete();
      }
      return null;
    });

    final notifications = MacOSNotifications(
      openChat: (_, _) async {},
      visibleChatId: () => null,
      newMessageLabel: () => _newMessage,
    );
    addTearDown(() {
      notifications.dispose();
      messenger.setMockMethodCallHandler(channel, null);
      messenger.setMockMethodCallHandler(plugin, null);
    });
    notifications.start();
    await initialBadge.future;

    await AppDatabase.saveChats([_chat().toDbRow()]);
    await TokenStorage.setActiveAccount(_accountId);
    await unreadBadge.future;

    final api = Api();
    addTearDown(api.dispose);
    await chats.markRead(api, _accountId, _chatId, '3001', 100);
    expect(await AppDatabase.sumUnread(_accountId), 0);
    await Future<void>.delayed(Duration.zero);
    acknowledgeUnreadBadge.complete();

    await clearedBadge.future.timeout(
      const Duration(seconds: 1),
      onTimeout: () {},
    );
    expect(badgeCounts, [0, 1, 0]);
  });

  test(
    'the unread count updates before a read receipt is acknowledged',
    () async {
      await _openTestDatabase();
      await AppDatabase.saveChats([
        _chat().copyWith(lastMsgId: 3001, lastMsgTime: 100).toDbRow(),
      ]);
      final api = _DeferredReadApi();
      addTearDown(api.dispose);
      final read = chats.markReadUpTo(
        api,
        _accountId,
        _chatId,
        '3001',
        100,
        remaining: 0,
      );
      await api.sent.future;
      final unreadBeforeAck = await AppDatabase.sumUnread(_accountId);

      await AppDatabase.saveChats([
        _chat()
            .copyWith(
              lastMsgId: 3002,
              lastMsgTime: 200,
              participants: {_accountId: 100},
            )
            .toDbRow(),
      ]);
      api.response.complete(Packet(cmd: CmdType.ok));
      await read;

      expect(unreadBeforeAck, 0);
      expect(await AppDatabase.sumUnread(_accountId), 1);
    },
  );

  testWidgets(
    'returning to a retained macOS chat clears its visible unread message',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      MacOSFlutterLocalNotificationsPlugin.registerWith();
      const notificationPlugin = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        notificationPlugin,
        (_) async => null,
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          notificationPlugin,
          null,
        );
      });
      final messages = [
        _message(),
        CachedMessage(
          id: '3002',
          accountId: _accountId,
          chatId: _chatId,
          senderId: 1002,
          text: 'Synthetic unread message',
          time: 200,
        ),
      ];
      await tester.runAsync(() async {
        expect(app.api.state, SessionState.disconnected);
        await _openTestDatabase();
        await AppDatabase.saveChats([
          _chat()
              .copyWith(
                type: 'DIALOG',
                lastMsgId: 3002,
                lastMsgTime: 200,
                participants: {_accountId: 100},
              )
              .toDbRow(),
        ]);
        await AppDatabase.saveMessages(
          messages.map((m) => m.toDbRow()).toList(),
        );
        chats.markHistoryFetched(_chatId);
      });
      addTearDown(chats.resetForAccountSwitch);

      final chatVisible = ValueNotifier(true);
      addTearDown(chatVisible.dispose);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ValueListenableBuilder<bool>(
            valueListenable: chatVisible,
            builder: (context, visible, chat) => Offstage(
              offstage: !visible,
              child: TickerMode(enabled: visible, child: chat!),
            ),
            child: const ChatScreen(
              chatId: _chatId,
              name: 'Synthetic group',
              imageUrl: '',
              chatType: 'DIALOG',
              embedded: true,
            ),
          ),
        ),
      );

      final message = find.text('Synthetic unread message');
      Future<int> pumpReadChecks() async {
        var unread = 1;
        for (var frame = 0; frame < 12 && unread != 0; frame++) {
          await tester.pump(const Duration(milliseconds: 400));
          unread = (await tester.runAsync(
            () => AppDatabase.sumUnread(_accountId),
          ))!;
        }
        return unread;
      }

      expect(await pumpReadChecks(), 1);
      expect(message, findsOneWidget);

      chatVisible.value = false;
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await pumpReadChecks(), 1);
      expect(message, findsNothing);

      chatVisible.value = true;
      expect(await pumpReadChecks(), 0);
      expect(message, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() => AppDatabase.sumUnread(_accountId));
      await tester.pump();
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );

  test(
    'account changes can refresh the badge after switching and clearing',
    () async {
      SharedPreferences.setMockInitialValues({});

      final switched = TokenStorage.activeAccountChanges.first.then(
        (_) => TokenStorage.getActiveAccountId(),
      );
      await TokenStorage.setActiveAccount(_accountId);
      expect(await switched, _accountId);

      final cleared = TokenStorage.activeAccountChanges.first.then(
        (_) => TokenStorage.getActiveAccountId(),
      );
      await TokenStorage.clearActiveAccount();
      expect(await cleared, isNull);
    },
  );

  test('a signed chat ID survives the notification payload', () {
    const destination = (accountId: _accountId, chatId: _chatId);

    expect(
      decodeMacOSNotificationPayload(
        encodeMacOSNotificationPayload(destination),
      ),
      destination,
    );
    expect(decodeMacOSNotificationPayload('1001/0'), isNull);
    expect(decodeMacOSNotificationPayload('bad/-2001'), isNull);
  });

  test('muted chats, own messages, and the visible chat produce no banner', () {
    final config = PrivacyConfig.fromMap({'PUSH_DETAILS': true});

    expect(
      macOSMessageNotification(
        _message(),
        _chat(muted: true),
        config,
        newMessageLabel: _newMessage,
      ),
      isNull,
    );
    expect(
      macOSMessageNotification(
        _message(senderId: _accountId),
        _chat(),
        config,
        newMessageLabel: _newMessage,
      ),
      isNull,
    );
    expect(
      macOSMessageNotification(
        _message(),
        _chat(),
        config,
        newMessageLabel: _newMessage,
        visibleChatId: _chatId,
      ),
      isNull,
    );
  });

  test('a disabled account setting suppresses the banner entirely', () {
    final config = PrivacyConfig.fromMap({'CHATS_PUSH_NOTIFICATION': 'OFF'});

    expect(
      macOSMessageNotification(
        _message(),
        _chat(),
        config,
        newMessageLabel: _newMessage,
      ),
      isNull,
    );
  });

  test(
    'privacy hides the sender, chat and body, while sound can be disabled',
    () {
      final config = PrivacyConfig.fromMap({
        'PUSH_DETAILS': false,
        'PUSH_SOUND': '',
        'CHATS_PUSH_SOUND': '',
      });

      expect(
        macOSMessageNotification(
          _message(),
          _chat(),
          config,
          newMessageLabel: _newMessage,
        ),
        (title: 'Komet', body: _newMessage, sound: false),
      );
    },
  );

  test('a group message in the background shows its chat and preview', () {
    final config = PrivacyConfig.fromMap({'PUSH_DETAILS': true});

    expect(
      macOSMessageNotification(
        _message(),
        _chat(),
        config,
        newMessageLabel: _newMessage,
      ),
      (
        title: 'Synthetic group',
        body: 'Synthetic notification body',
        sound: true,
      ),
    );
    expect(
      macOSMessageNotification(
        _message(),
        _chat(),
        config,
        newMessageLabel: _newMessage,
        encrypted: true,
      ),
      (title: 'Komet', body: _newMessage, sound: true),
    );
  });
}

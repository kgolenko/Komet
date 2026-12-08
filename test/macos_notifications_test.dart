import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/modules/account/account_models.dart';
import 'package:komet/backend/modules/chats.dart';
import 'package:komet/backend/modules/messages.dart';
import 'package:komet/core/push/macos_notifications.dart';
import 'package:komet/core/storage/token_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _accountId = 1001;
const _chatId = -2001;
const _newMessage = 'New message';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

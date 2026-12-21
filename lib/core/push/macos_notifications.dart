import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../backend/modules/account/account_models.dart';
import '../../backend/modules/chat_preview.dart';
import '../../backend/modules/chats.dart';
import '../../backend/modules/messages.dart';
import '../../l10n/app_localizations.dart';
import '../config/desktop_notification_settings.dart';
import '../storage/app_database.dart';
import '../storage/chat_encryption_store.dart';
import '../storage/token_storage.dart';
import '../utils/logger.dart';
import 'macos_notification_actions.dart';

export 'macos_notification_actions.dart';

({String title, String body, bool sound})? macOSMessageNotification(
  CachedMessage message,
  CachedChat chat,
  PrivacyConfig config, {
  required String newMessageLabel,
  int? visibleChatId,
  bool encrypted = false,
}) {
  if (message.senderId <= 0 ||
      message.senderId == message.accountId ||
      message.chatId == 0 ||
      message.chatId == visibleChatId ||
      message.time <= (chat.participants[message.accountId] ?? 0) ||
      chat.isMuted ||
      config.chatsPushNotification != 'ON') {
    return null;
  }

  final sound = config.chatsPushSound.isNotEmpty || config.pushSound.isNotEmpty;
  if (!config.pushDetails || encrypted) {
    return (title: 'Komet', body: newMessageLabel, sound: sound);
  }

  final sender = ContactCache.get(message.senderId);
  final title = chat.type == 'DIALOG'
      ? (sender ?? chat.title)
      : (chat.title ?? sender);
  final text = message.text?.trim();
  final body = text != null && text.isNotEmpty
      ? text
      : attachPreviewLabel(message.payload?['attaches']) ?? newMessageLabel;
  return (title: title ?? 'Komet', body: body, sound: sound);
}

class MacOSNotifications {
  MacOSNotifications({
    required Future<void> Function(int accountId, int chatId) openChat,
    required int? Function() visibleChatId,
    required AppLocalizations Function() labels,
    required void Function(String) showNotice,
    required Future<void> Function(MacOSNotificationMessage, String) sendReply,
    required Future<void> Function(MacOSNotificationMessage) markRead,
  }) : _openChat = openChat,
       _visibleChatId = visibleChatId,
       _labels = labels,
       _showNotice = showNotice,
       _sendReply = sendReply,
       _markRead = markRead;

  static const _window = MethodChannel('ru.komet.app/desktop_notifications');

  final Future<void> Function(int accountId, int chatId) _openChat;
  final int? Function() _visibleChatId;
  static const _messagesCategory = 'komet.messages';
  static const _readOnlyCategory = 'komet.readOnly';
  final AppLocalizations Function() _labels;
  final void Function(String) _showNotice;
  final Future<void> Function(MacOSNotificationMessage, String) _sendReply;
  final Future<void> Function(MacOSNotificationMessage) _markRead;
  Timer? _muteExpiry;
  final _plugin = MacOSFlutterLocalNotificationsPlugin();

  StreamSubscription<MessageEvent>? _messages;
  StreamSubscription<void>? _accountChanges;
  Future<void>? _initialization;
  Future<bool?>? _permission;
  MacOSNotificationDestination? _pendingChat;
  bool _disposed = false;
  bool _navigationReady = false;
  int _badgeRevision = 0;
  Future<void> _badgeRefresh = Future.value();
  int? _lastBadge;

  void start() {
    DesktopNotificationSettings.includeMuted.current.addListener(
      _requestBadgeRefresh,
    );
    DesktopNotificationSettings.runInBackground.current.addListener(
      _configureMenu,
    );
    _configureMenu();
    _initialization = _initialize();
    _messages = chats.messageEvents.listen((event) {
      if (event is MessageAddedEvent) unawaited(_showMessage(event.message));
    });
    _accountChanges = TokenStorage.activeAccountChanges.listen((_) {
      _requestBadgeRefresh();
      unawaited(_flushPendingChat());
    });
    chats.chatsChanged.addListener(_requestBadgeRefresh);
    _requestBadgeRefresh();
  }

  void refreshLocale() {
    _configureMenu();
    _lastBadge = null;
    _requestBadgeRefresh();
    _initialization = _initialize(readLaunch: false);
  }

  Future<void> _configureMenu() async {
    final labels = _labels();
    try {
      await _window.invokeMethod<void>('configureMenu', {
        'open': labels.notificationsOpen,
        'settings': labels.notificationsSettings,
        'quit': labels.notificationsQuit,
        'background': DesktopNotificationSettings.runInBackground.current.value,
      });
    } catch (e) {
      logger.w('macOS status menu: $e');
    }
  }

  Future<void> _initialize({bool readLaunch = true}) async {
    try {
      final labels = _labels();
      const locked = {DarwinNotificationActionOption.authenticationRequired};
      final read = DarwinNotificationAction.plain(
        macOSReadAction,
        labels.notificationsRead,
        options: locked,
      );
      await _plugin.initialize(
        settings: DarwinInitializationSettings(
          notificationCategories: [
            DarwinNotificationCategory(
              _messagesCategory,
              actions: [
                DarwinNotificationAction.text(
                  macOSReplyAction,
                  labels.msgActionsReply,
                  buttonTitle: labels.cloudStorageSend,
                  placeholder: labels.chatReplyMessage,
                  options: locked,
                ),
                read,
              ],
            ),
            DarwinNotificationCategory(_readOnlyCategory, actions: [read]),
          ],
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
          defaultPresentBadge: false,
        ),
        onDidReceiveNotificationResponse: _onResponse,
      );
      if (!readLaunch) return;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final response = launch?.notificationResponse;
      if (launch?.didNotificationLaunchApp == true && response != null) {
        _onResponse(response);
      }
    } catch (e) {
      logger.w('macOS notifications initialization: $e');
    }
  }

  void onLogin() {
    _requestBadgeRefresh();
    unawaited(_preparePermissions());
    unawaited(_flushPendingChat());
  }

  void markNavigationReady() {
    _navigationReady = true;
    unawaited(_flushPendingChat());
  }

  Future<PrivacyConfig> _loadConfig(int accountId) async {
    final raw = await AppDatabase.getPrivacyConfig(accountId);
    return raw == null ? PrivacyConfig.empty() : PrivacyConfig.fromJson(raw);
  }

  Future<void> _preparePermissions() async {
    try {
      final accountId = await TokenStorage.getActiveAccountId();
      if (accountId == null) return;
      final config = await _loadConfig(accountId);
      if (!_disposed && config.chatsPushNotification == 'ON') {
        await _requestPermissions();
      }
    } catch (e) {
      logger.w('macOS notification permissions: $e');
    }
  }

  Future<bool?> _requestPermissions() async {
    await _initialization;
    return _permission ??= _askPermission();
  }

  Future<bool?> _askPermission() async {
    if (await _window.invokeMethod<bool>('needsPermission') == true &&
        !_disposed) {
      _showNotice(_labels().notificationsPermissionHint);
    }
    return _plugin.requestPermissions(alert: true, sound: true, badge: true);
  }

  Future<void> onEnabled() async {
    try {
      _permission = null;
      if (await _requestPermissions() != true && !_disposed) {
        _showNotice(_labels().notificationsPermissionDenied);
      }
    } catch (e) {
      logger.w('macOS notification permissions: $e');
      if (!_disposed) _showNotice(_labels().notificationsPermissionDenied);
    }
  }

  Future<int?> _focusedChatId() async {
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed ||
        _visibleChatId() == null) {
      return null;
    }
    final isKeyWindow = await _window.invokeMethod<bool>('isKeyWindow');
    return isKeyWindow == true ? _visibleChatId() : null;
  }

  Future<void> _showMessage(CachedMessage message) async {
    if (message.senderId <= 0 || message.senderId == message.accountId) return;
    try {
      final accountId = message.accountId;
      final chatId = message.chatId;
      if (await TokenStorage.getActiveAccountId() != accountId) return;

      final initialConfig = await _loadConfig(accountId);
      if (initialConfig.chatsPushNotification != 'ON') return;
      final unblocked = await _requestPermissions();
      if (unblocked != true) {
        final settings = await _plugin.checkPermissions();
        if (settings?.isEnabled != true) return;
      }

      final rows = await chats.getChat(accountId, chatId);
      if (rows.isEmpty) return;
      final config = await _loadConfig(accountId);
      final focusedChatId = await _focusedChatId();
      final stillActive = await TokenStorage.getActiveAccountId() == accountId;
      if (_disposed || !stillActive) return;

      final encrypted = ChatEncryptionStore.instance.isEnabled(
        accountId,
        chatId,
      );
      final notification = macOSMessageNotification(
        message,
        rows.first,
        config,
        newMessageLabel: _labels().notificationsNewMessage,
        visibleChatId: focusedChatId,
        encrypted: encrypted,
      );
      if (notification == null) return;

      final target = (accountId: accountId, chatId: chatId);
      final thread = encodeMacOSNotificationPayload(target);
      final id = int.tryParse(message.id);
      final payload = id == null || id <= 0
          ? thread
          : encodeMacOSMessage((target: target, id: id, time: message.time));
      await _plugin.show(
        id: payload.hashCode & 0x7fffffff,
        title: notification.title,
        body: notification.body,
        notificationDetails: DarwinNotificationDetails(
          presentSound: notification.sound,
          threadIdentifier: thread,
          categoryIdentifier: payload == thread
              ? null
              : encrypted || rows.first.confirmBeforeSend
              ? _readOnlyCategory
              : _messagesCategory,
        ),
        payload: payload,
      );
    } catch (e) {
      logger.w('macOS message notification: $e');
    }
  }

  void _onResponse(NotificationResponse response) {
    if (_disposed) return;
    if (response.notificationResponseType ==
        NotificationResponseType.selectedNotificationAction) {
      unawaited(_handleAction(response));
      return;
    }
    final target =
        decodeMacOSMessage(response.payload)?.target ??
        decodeMacOSNotificationPayload(response.payload);
    if (target == null) return;
    _pendingChat = target;
    unawaited(_activateWindow());
    unawaited(_flushPendingChat());
  }

  Future<void> _handleAction(NotificationResponse response) async {
    try {
      final accountId = await TokenStorage.getActiveAccountId();
      if (_disposed) return;
      await handleMacOSAction(
        response,
        activeAccountId: accountId,
        sendReply: _sendReply,
        markRead: _markRead,
      );
    } catch (e) {
      if (_disposed) return;
      logger.w('macOS notification action failed: ${e.runtimeType}');
      final label = response.actionId == macOSReplyAction
          ? _labels().notificationsReplyFailed
          : _labels().notificationsReadFailed;
      try {
        await _plugin.show(
          id: response.id ?? 0,
          title: 'Komet',
          body: label,
          payload: response.payload,
        );
      } catch (_) {
        _showNotice(label);
      }
    }
  }

  Future<void> _activateWindow() async {
    try {
      await _window.invokeMethod<void>('activate');
    } catch (e) {
      logger.w('macOS notification window activation: $e');
    }
  }

  Future<void> _flushPendingChat() async {
    final target = _pendingChat;
    if (_disposed || !_navigationReady || target == null) return;
    try {
      final accountId = await TokenStorage.getActiveAccountId();
      if (_disposed || accountId == null || _pendingChat != target) return;
      _pendingChat = null;
      if (accountId == target.accountId) {
        await _openChat(accountId, target.chatId);
      }
    } catch (e) {
      logger.w('macOS notification navigation: $e');
    }
  }

  void _requestBadgeRefresh() {
    final revision = ++_badgeRevision;
    _badgeRefresh = _badgeRefresh.then((_) => _refreshBadge(revision));
  }

  Future<void> _refreshBadge(int revision) async {
    if (_disposed || revision != _badgeRevision) return;
    try {
      final accountId = await TokenStorage.getActiveAccountId();
      final groups = accountId == null
          ? const <({int unread, int mutedUntil})>[]
          : await AppDatabase.unreadByMuteTime(accountId);
      if (_disposed || revision != _badgeRevision) return;
      final now = DateTime.now().millisecondsSinceEpoch;
      final (:count, :nextExpiry) = macOSUnreadBadge(
        groups,
        includeMuted: DesktopNotificationSettings.includeMuted.current.value,
        now: now,
      );
      _muteExpiry?.cancel();
      if (nextExpiry != null) {
        _muteExpiry = Timer(
          Duration(milliseconds: nextExpiry - now),
          _requestBadgeRefresh,
        );
      }
      if (count == _lastBadge) return;
      await _window.invokeMethod<void>('setBadge', {
        'count': count,
        'label': _labels().notificationsUnread(count),
      });
      _lastBadge = count;
    } catch (e) {
      logger.w('macOS Dock badge: $e');
    }
  }

  void dispose() {
    _disposed = true;
    _muteExpiry?.cancel();
    DesktopNotificationSettings.includeMuted.current.removeListener(
      _requestBadgeRefresh,
    );
    DesktopNotificationSettings.runInBackground.current.removeListener(
      _configureMenu,
    );
    chats.chatsChanged.removeListener(_requestBadgeRefresh);
    unawaited(_messages?.cancel());
    unawaited(_accountChanges?.cancel());
  }
}

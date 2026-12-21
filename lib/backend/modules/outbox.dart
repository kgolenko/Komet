import 'dart:async';

import '../../core/protocol/packet.dart';
import '../../core/storage/app_database.dart';
import '../../core/storage/token_storage.dart';
import '../../core/utils/logger.dart';
import '../api.dart';
import 'chats.dart';
import 'messages.dart';

class OutboxService {
  OutboxService._();

  static final OutboxService instance = OutboxService._();

  Api? _api;
  MessagesModule? _messages;
  bool _flushing = false;

  void init(Api api, MessagesModule messages) {
    if (_api != null) return;
    _api = api;
    _messages = messages;
    api.stateStream.listen((state) {
      if (state == SessionState.online) unawaited(flush());
    });
    if (api.state == SessionState.online) unawaited(flush());
  }

  Future<void> flush() async {
    if (_flushing) return;
    final api = _api;
    final messages = _messages;
    if (api == null || messages == null) return;
    if (api.state != SessionState.online) return;

    _flushing = true;
    try {
      final accountId = await TokenStorage.getActiveAccountId();
      if (accountId == null) return;

      final rows = await AppDatabase.loadPendingMessages(accountId);
      final refreshed = <int>{};
      for (final row in rows) {
        if (api.state != SessionState.online) break;
        final pending = CachedMessage.fromDbRow(row);
        if (pending.text?.isNotEmpty != true) continue;
        if (refreshed.add(pending.chatId)) {
          try {
            await messages.fetchHistory(
              accountId,
              pending.chatId,
              silent: true,
            );
          } catch (e) {
            logger.w('Outbox: не удалось обновить историю: $e');
          }
        }
        final current = await AppDatabase.loadMessage(
          accountId,
          pending.chatId,
          pending.id,
        );
        if (current?['status'] != 'pending') continue;
        if (api.state != SessionState.online) break;
        await send(messages, pending);
      }
    } catch (e) {
      logger.e('Outbox flush: $e');
    } finally {
      _flushing = false;
    }
  }

  static Future<String> send(
    MessagesModule messages,
    CachedMessage pending,
  ) async {
    final reply = pending.replyInfo;
    final elements = _elementsFromPayload(pending.payload);
    final accountId = pending.accountId;
    final chatId = pending.chatId;
    final text = pending.text!;
    String id;
    String status;
    try {
      final response = messages.sendMessage(
        accountId,
        chatId,
        text,
        tempId: pending.id,
        replyToMessageId: int.tryParse(reply?.messageId ?? ''),
        replySourceChatId: reply?.chatId,
        elements: elements,
      );
      var fromPush = false;
      id = await chats.waitForOutgoing(pending, response, (message) {
        fromPush = true;
        return message.id;
      });
      if (fromPush) return id;
      status = id.isEmpty ? 'pending' : 'sent';
    } catch (e) {
      id = '';
      status = isPermanentSendFailure(e) ? 'error' : 'pending';
      logger.w('Outbox: отправка ${pending.id} не удалась: $e');
    }
    final result = id.isEmpty
        ? pending.copyWith(status: status)
        : pending.confirmedAs(id);
    try {
      final updated = id.isEmpty
          ? await AppDatabase.updateOutgoingStatus(
              accountId,
              chatId,
              pending.id,
              status,
            )
          : await AppDatabase.settleOutgoing(pending.id, result.toDbRow());
      if (updated) {
        await chats.applyOutgoing(
          accountId,
          chatId,
          messageId: result.id,
          time: result.time,
          text: text,
          status: status,
          elements: elements,
        );
      }
    } catch (e) {
      logger.w('Outbox: не удалось сохранить статус сообщения: $e');
    }
    chats.emitMessageSent(chatId, pending.id, result);
    return result.id;
  }

  static List<Map<String, dynamic>> _elementsFromPayload(
    Map<String, dynamic>? payload,
  ) {
    final raw = payload?['elements'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }
}

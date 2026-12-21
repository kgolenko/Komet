import 'dart:async';

import 'package:flutter/foundation.dart';

import '../cache/notifier_cache.dart';
import '../storage/chat_encryption_store.dart';
import 'chat_crypto_service.dart';

enum MessageDecryptionState { decrypted, wrongKey }

@immutable
class MessageDecryption {
  final String? plaintext;
  final MessageDecryptionState state;

  const MessageDecryption.decrypted(String this.plaintext)
    : state = MessageDecryptionState.decrypted;

  const MessageDecryption.wrongKey()
    : plaintext = null,
      state = MessageDecryptionState.wrongKey;

  bool get isDecrypted => state == MessageDecryptionState.decrypted;
}

class MessageDecryptionCache {
  MessageDecryptionCache._() {
    ChatEncryptionStore.instance.revision.addListener(clear);
  }

  static final MessageDecryptionCache instance = MessageDecryptionCache._();

  static const int _maxEntries = 1000;

  final _entries = NotifierCache<String, MessageDecryption?>(_maxEntries);
  int _generation = 0;
  int get size => _entries.length;
  final Set<String> _inFlight = {};

  ValueListenable<MessageDecryption?> listenableFor(String messageId) =>
      _entryFor(messageId);

  ValueNotifier<MessageDecryption?> _entryFor(String messageId) =>
      _entries.obtain(messageId, () => null);

  void seed(String messageId, String plaintext) {
    _entryFor(messageId).value = MessageDecryption.decrypted(plaintext);
  }

  void adopt(String fromMessageId, String toMessageId) {
    final value = _entries[fromMessageId]?.value;
    if (value != null) _entryFor(toMessageId).value = value;
  }

  void request({
    required int accountId,
    required int chatId,
    required String messageId,
    required String cipherText,
  }) {
    if (cipherText.isEmpty) return;
    if (!ChatCryptoService.instance.isEnabled(accountId, chatId)) return;
    if (_entryFor(messageId).value != null) return;
    if (!_inFlight.add(messageId)) return;
    unawaited(_resolve(accountId, chatId, messageId, cipherText));
  }

  Future<void> _resolve(
    int accountId,
    int chatId,
    String messageId,
    String cipherText,
  ) async {
    final generation = _generation;
    try {
      final crypto = ChatCryptoService.instance;
      final result = await crypto.decrypt(accountId, chatId, cipherText);
      if (generation != _generation) return;
      if (result.isOk) {
        _entryFor(messageId).value = MessageDecryption.decrypted(result.text!);
        return;
      }
      switch (result.failure) {
        case CryptoFailure.wrongKey:
          _entryFor(messageId).value = const MessageDecryption.wrongKey();
        case CryptoFailure.noKey:
          if (await crypto.looksEncrypted(cipherText) &&
              generation == _generation) {
            _entryFor(messageId).value = const MessageDecryption.wrongKey();
          }
        case CryptoFailure.notEncrypted:
        case CryptoFailure.malformed:
        case CryptoFailure.unavailable:
        case null:
          break;
      }
    } finally {
      if (generation == _generation) _inFlight.remove(messageId);
    }
  }

  void clear() {
    _generation++;
    _entries.removeIdle();
    for (final entry in _entries.values) {
      entry.value = null;
    }
    _inFlight.clear();
  }
}

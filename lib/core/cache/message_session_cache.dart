import '../../backend/modules/messages.dart';
import '../utils/retained_size.dart';

class CachedChatMessages {
  final List<CachedMessage> messages;
  final bool reachedStart;
  final int _estimatedBytes;

  const CachedChatMessages._(
    this.messages,
    this.reachedStart,
    this._estimatedBytes,
  );
}

class MessageSessionCache {
  static const int _capacity = 8;
  static const int _messagesPerChat = 100;
  static const int _byteBudget = 16 * 1024 * 1024;

  static final _store = <(int, int), CachedChatMessages>{};
  static int _bytes = 0;
  static int _generation = 0;
  static (int, int)? _warming;
  static int _warmGeneration = 0;

  static Future<void> warm(
    int accountId,
    int chatId,
    Future<List<CachedMessage>> Function() read,
  ) async {
    final key = (accountId, chatId);
    if (_warming != null || _store.containsKey(key)) return;
    final generation = ++_warmGeneration;
    _warming = key;
    try {
      final messages = await read();
      if (generation == _warmGeneration &&
          _warming == key &&
          !_store.containsKey(key)) {
        save(accountId, chatId, messages, reachedStart: false);
      }
    } finally {
      if (generation == _warmGeneration && _warming == key) _warming = null;
    }
  }

  static int get length => _store.length;
  static int get estimatedBytes => _bytes;
  static int get generation => _generation;

  static CachedChatMessages? get(int accountId, int chatId) {
    final key = (accountId, chatId);
    final entry = _store.remove(key);
    if (entry == null) return null;
    _store[key] = entry;
    return entry;
  }

  static void save(
    int accountId,
    int chatId,
    List<CachedMessage> messages, {
    required bool reachedStart,
  }) {
    final key = (accountId, chatId);
    _remove(key);
    final recent = <CachedMessage>[];
    var bytes = 0;
    var truncated = false;
    for (final message in messages.reversed) {
      if (message.id.startsWith('temp_')) continue;
      if (recent.length == _messagesPerChat) {
        truncated = true;
        break;
      }
      final size = _estimateMessage(message, _byteBudget - bytes);
      if (size > _byteBudget - bytes) {
        truncated = true;
        break;
      }
      bytes += size;
      recent.add(message);
    }
    if (recent.isEmpty) return;

    _store[key] = CachedChatMessages._(
      List.unmodifiable(recent.reversed),
      reachedStart && !truncated,
      bytes,
    );
    _bytes += bytes;
    while (_store.length > _capacity || _bytes > _byteBudget) {
      _remove(_store.keys.first);
    }
  }

  static int _estimateMessage(CachedMessage message, int limit) {
    var bytes = 160 + 2 * (message.id.length + (message.text?.length ?? 0));
    bytes += estimatedRetainedBytes(message.payload, limit: limit - bytes);
    bytes += estimatedRetainedBytes(message.editHistory, limit: limit - bytes);
    final attachments = message.attachments;
    if (attachments != null) {
      for (final attachment in attachments) {
        bytes += 192 + 2 * (attachment.previewData?.length ?? 0);
      }
    }
    return bytes;
  }

  static void _remove((int, int) key) {
    _bytes -= _store.remove(key)?._estimatedBytes ?? 0;
  }

  static void remove(int accountId, int chatId) {
    if (_warming == (accountId, chatId)) _warming = null;
    _remove((accountId, chatId));
  }

  static void clearAll({bool accountChanged = true}) {
    _warming = null;
    _store.clear();
    _bytes = 0;
    if (accountChanged) _generation++;
  }
}

import 'package:flutter/foundation.dart';

import '../../backend/api.dart';
import '../../models/bot_info.dart';
import '../../models/chat_info.dart';
import '../../models/contact_info.dart';
import '../protocol/opcode_map.dart';
import '../storage/chat_members_store.dart';
import 'request_cache.dart';

Api? _api;

void attachInfoCacheApi(Api api) {
  _api = api;
}

typedef InfoCache<T> = RequestCache<int, T>;

Map<String, int> get infoCacheSizes => {
  'contacts': ContactInfoFetch._cache.length,
  'presence': PresenceFetch._cache.length,
  'livePresence': PresenceFetch._live.length,
  'bots': BotInfoFetch._cache.length,
  'chats': ChatInfoFetch._cache.length,
};

class ContactInfoFetch {
  static final _cache = InfoCache<ContactInfo>(
    ttl: const Duration(minutes: 5),
    fetcher: _fetch,
  );

  static Future<ContactInfo?> get(int id, {bool forceRefresh = false}) =>
      _cache.get(id, forceRefresh: forceRefresh);

  static ContactInfo? peek(int id, {bool allowStale = false}) =>
      _cache.peek(id, allowStale: allowStale);

  static void invalidate(int id) => _cache.invalidate(id);
  static void clear() => _cache.clear();

  static void putContact(int id, Map<dynamic, dynamic> contact) {
    _cache.putValue(
      id,
      ContactInfo.fromMap(Map<String, dynamic>.from(contact)),
    );
  }

  static Future<Map<int, ContactInfo>> getMany(
    List<int> ids, {
    bool forceRefresh = false,
  }) => _cache.getMany(ids, _fetchBatch, forceRefresh: forceRefresh);

  static Future<Map<int, ContactInfo>> forApi(
    Api api,
    List<int> ids, {
    bool forceRefresh = false,
  }) {
    if (!identical(api, _api)) return _request(api, ids);
    return getMany(ids, forceRefresh: forceRefresh);
  }

  static Future<ContactInfo?> _fetch(int id) async =>
      (await _fetchBatch([id]))[id];

  static Future<Map<int, ContactInfo>> _fetchBatch(List<int> ids) async {
    final api = _api;
    if (api == null || api.state != SessionState.online) return {};
    return _request(api, ids);
  }

  static Future<Map<int, ContactInfo>> _request(Api api, List<int> ids) async {
    final resp = await api.sendRequest(Opcode.contactInfo, {'contactIds': ids});
    final data = resp.payload;
    final contacts = data is Map ? data['contacts'] : null;
    if (contacts is! List) return {};
    return {
      for (final c in contacts.whereType<Map>())
        if (c['id'] is int)
          c['id'] as int: ContactInfo.fromMap(Map<String, dynamic>.from(c)),
    };
  }
}

class PresenceFetch {
  static final _cache = InfoCache<Map<String, dynamic>>(
    ttl: const Duration(seconds: 60),
    fetcher: _fetch,
  );

  static Future<Map<String, dynamic>?> get(
    int id, {
    bool forceRefresh = false,
  }) => _cache.get(id, forceRefresh: forceRefresh);

  static Map<String, dynamic>? peek(int id) => _cache.peek(id);

  static const _liveCapacity = 1000;
  static final Map<int, Map<String, dynamic>> _live = {};
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static Map<String, dynamic>? live(int id) {
    final cached = _cache.peek(id);
    final live = _live.remove(id);
    if (live != null) _live[id] = live;
    return live ?? cached;
  }

  static void _putLive(int id, Map<String, dynamic> presence) {
    _live.remove(id);
    _live[id] = presence;
    if (_live.length > _liveCapacity) _live.remove(_live.keys.first);
  }

  static bool isOnline(int id) => (live(id)?['status'] as int?) == 1;

  static void apply(int id, Map<String, dynamic> presence) {
    if (id <= 0) return;
    _putLive(id, presence);
    _cache.putValue(id, presence);
    revision.value++;
  }

  static void invalidate(int id) => _cache.invalidate(id);

  static void clear() {
    _cache.clear();
    _live.clear();
    revision.value++;
  }

  static void primeAll(Map<dynamic, dynamic> presence) {
    final now = DateTime.now();
    presence.forEach((key, value) {
      if (value is! Map) return;
      final id = key is int ? key : int.tryParse(key.toString());
      if (id == null) return;
      final map = Map<String, dynamic>.from(value);
      _cache.putValue(id, map, at: now);
      _putLive(id, map);
    });
    revision.value++;
  }

  static Future<Map<String, dynamic>?> _fetch(int id) async {
    final results = await _fetchBatch([id]);
    return results[id];
  }

  static Future<Map<int, Map<String, dynamic>>> getMany(
    List<int> ids, {
    bool forceRefresh = false,
  }) async {
    final result = await _cache.getMany(
      ids,
      _fetchBatch,
      forceRefresh: forceRefresh,
    );
    var changed = false;
    for (final entry in result.entries) {
      if (!identical(_cache.peek(entry.key), entry.value)) continue;
      if (!identical(_live[entry.key], entry.value)) {
        _putLive(entry.key, entry.value);
        changed = true;
      }
    }
    if (changed) revision.value++;
    return result;
  }

  static const _batchSize = 100;

  static Future<void> ensureFor(Iterable<int> ids) async {
    final generation = _cache.generation;
    final wanted = <int>{};
    for (final id in ids) {
      if (id <= 0) continue;
      if (_cache.peek(id) != null) continue;
      wanted.add(id);
    }
    if (wanted.isEmpty) return;
    final list = wanted.toList();
    for (var i = 0; i < list.length; i += _batchSize) {
      if (_cache.generation != generation) return;
      final chunk = list.sublist(
        i,
        i + _batchSize > list.length ? list.length : i + _batchSize,
      );
      await getMany(chunk);
    }
  }

  static Future<Map<int, Map<String, dynamic>>> _fetchBatch(
    List<int> ids,
  ) async {
    final api = _api;
    if (api == null || api.state != SessionState.online || ids.isEmpty) {
      return const {};
    }
    final resp = await api.sendRequest(Opcode.contactPresence, {
      'contactIds': ids,
    });
    final data = resp.payload;
    if (data is! Map) return const {};
    final presence = data['presence'];
    if (presence is! Map) return const {};
    final out = <int, Map<String, dynamic>>{};
    for (final id in ids) {
      final entry = presence[id.toString()] ?? presence[id];
      if (entry is Map) {
        out[id] = Map<String, dynamic>.from(entry);
      }
    }
    return out;
  }
}

class BotInfoFetch {
  static final _cache = InfoCache<BotInfo>(
    ttl: const Duration(minutes: 30),
    fetcher: _fetch,
  );

  static Future<BotInfo?> get(int botId, {bool forceRefresh = false}) =>
      _cache.get(botId, forceRefresh: forceRefresh);

  static BotInfo? peek(int botId) => _cache.peek(botId);

  static List<BotCommand> commandsOf(int botId) =>
      _cache.peek(botId)?.commands ?? const [];

  static void invalidate(int botId) => _cache.invalidate(botId);
  static void clear() => _cache.clear();

  static Future<BotInfo?> _fetch(int botId) async {
    final generation = _cache.generation;
    final api = _api;
    if (api == null || api.state != SessionState.online) return null;
    final resp = await api.sendRequest(Opcode.botInfo, {'botId': botId});
    if (_cache.generation != generation) return null;
    final data = resp.payload;
    if (data is! Map) return null;
    final info = BotInfo.fromPayload(botId, Map<String, dynamic>.from(data));
    final contact = info.contact;
    if (contact != null) ContactInfoFetch.putContact(botId, contact.raw);
    return info;
  }
}

class ChatInfoFetch {
  static final _cache = InfoCache<ChatInfo>(
    capacity: 128,
    onFetched: (_, info) =>
        ChatMembersStore.instance.applyChatPayload(info.raw),
    ttl: const Duration(minutes: 5),
    fetcher: _fetch,
  );

  static Future<ChatInfo?> get(
    int id, {
    bool forceRefresh = false,
    bool staleWhileRevalidate = false,
  }) => _cache.get(
    id,
    forceRefresh: forceRefresh,
    staleWhileRevalidate: staleWhileRevalidate,
  );

  static ChatInfo? peek(int id, {bool allowStale = false}) =>
      _cache.peek(id, allowStale: allowStale);

  static void invalidate(int id) => _cache.invalidate(id);
  static void clear() => _cache.clear();

  static Future<ChatInfo?> _fetch(int id) async {
    final generation = _cache.generation;
    final api = _api;
    if (api == null || api.state != SessionState.online) return null;
    final resp = await api.sendRequest(Opcode.chatInfo, {
      'chatIds': [id],
    });
    if (_cache.generation != generation) return null;
    final data = resp.payload;
    if (data is! Map) return null;
    final chats = data['chats'];
    if (chats is! List || chats.isEmpty) return null;
    final first = chats.first;
    if (first is! Map) return null;
    return ChatInfo.fromMap(Map<String, dynamic>.from(first));
  }
}

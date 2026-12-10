import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../backend/api.dart';
import '../../models/bot_info.dart';
import '../../models/chat_info.dart';
import '../../models/contact_info.dart';
import '../protocol/opcode_map.dart';
import '../storage/chat_members_store.dart';

Api? _api;

void attachInfoCacheApi(Api api) {
  _api = api;
}

class _Entry<T> {
  T? value;
  DateTime? fetchedAt;
  DateTime? failedAt;
  Future<T?>? inFlight;
}

class InfoCache<T> {
  final Duration ttl;
  final Duration failureBackoff;
  final int capacity;
  final Future<T?> Function(int id) fetcher;
  final Map<int, _Entry<T>> _entries = {};
  int _generation = 0;

  int get generation => _generation;

  InfoCache({
    required this.ttl,
    required this.fetcher,
    this.failureBackoff = const Duration(seconds: 10),
    this.capacity = 1000,
  }) : assert(capacity > 0);

  _Entry<T> _entryFor(int id) {
    final existing = _entries.remove(id);
    if (existing != null) return _entries[id] = existing;

    final now = DateTime.now();
    _entries.removeWhere(
      (_, entry) =>
          entry.inFlight == null &&
          (entry.fetchedAt == null ||
              now.difference(entry.fetchedAt!) >= ttl) &&
          (entry.failedAt == null ||
              now.difference(entry.failedAt!) >= failureBackoff),
    );
    if (_entries.length >= capacity) {
      final idle = _entries.entries.where(
        (entry) => entry.value.inFlight == null,
      );
      _entries.remove(idle.firstOrNull?.key ?? _entries.keys.first);
    }
    return _entries[id] = _Entry<T>();
  }

  bool _isFresh(_Entry<T> e) {
    if (e.fetchedAt == null) return false;
    return DateTime.now().difference(e.fetchedAt!) < ttl;
  }

  bool _isInFailureBackoff(_Entry<T> e) {
    if (e.failedAt == null) return false;
    return DateTime.now().difference(e.failedAt!) < failureBackoff;
  }

  Future<T?> get(int id, {bool forceRefresh = false}) {
    final entry = _entryFor(id);

    if (!forceRefresh && _isFresh(entry)) {
      return Future.value(entry.value);
    }
    if (!forceRefresh && _isInFailureBackoff(entry)) {
      return Future.value(null);
    }
    if (entry.inFlight != null) return entry.inFlight!;

    final future = _runFetch(entry, id);
    entry.inFlight = future;
    return future;
  }

  Future<T?> _runFetch(_Entry<T> entry, int id) async {
    try {
      final result = await fetcher(id);
      entry.value = result;
      entry.fetchedAt = DateTime.now();
      entry.failedAt = null;
      return result;
    } catch (_) {
      entry.failedAt = DateTime.now();
      return null;
    } finally {
      entry.inFlight = null;
    }
  }

  T? peek(int id) {
    final entry = _entries[id];
    if (entry == null || !_isFresh(entry)) return null;
    _entries.remove(id);
    _entries[id] = entry;
    return entry.value;
  }

  void invalidate(int id) => _entries.remove(id);
  void clear() {
    _entries.clear();
    _generation++;
  }

  void putValue(int id, T value, {DateTime? at}) {
    final entry = _entryFor(id);
    entry.value = value;
    entry.fetchedAt = at ?? DateTime.now();
    entry.failedAt = null;
  }

  void markFailed(int id, {DateTime? at}) {
    final entry = _entryFor(id);
    entry.failedAt = at ?? DateTime.now();
  }
}

class ContactInfoFetch {
  static final _cache = InfoCache<ContactInfo>(
    ttl: const Duration(minutes: 5),
    fetcher: _fetch,
  );

  static Future<ContactInfo?> get(int id, {bool forceRefresh = false}) =>
      _cache.get(id, forceRefresh: forceRefresh);

  static ContactInfo? peek(int id) => _cache.peek(id);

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
  }) async {
    final generation = _cache.generation;
    final result = <int, ContactInfo>{};
    final missing = <int>[];
    for (final id in ids) {
      if (!forceRefresh) {
        final cached = _cache.peek(id);
        if (cached != null) {
          result[id] = cached;
          continue;
        }
      }
      missing.add(id);
    }
    if (missing.isEmpty) return result;

    final api = _api;
    if (api == null || api.state != SessionState.online) return result;
    try {
      final resp = await api.sendRequest(Opcode.contactInfo, {
        'contactIds': missing,
      });
      if (_cache.generation != generation) return const {};
      final data = resp.payload;
      final contacts = data is Map ? data['contacts'] : null;
      if (contacts is List) {
        final now = DateTime.now();
        for (final c in contacts.whereType<Map>()) {
          final id = c['id'];
          if (id is! int) continue;
          final info = ContactInfo.fromMap(Map<String, dynamic>.from(c));
          _cache.putValue(id, info, at: now);
          result[id] = info;
        }
      }
    } catch (_) {}
    return result;
  }

  static Future<ContactInfo?> _fetch(int id) async {
    final api = _api;
    if (api == null || api.state != SessionState.online) return null;
    final resp = await api.sendRequest(Opcode.contactInfo, {
      'contactIds': [id],
    });
    final data = resp.payload;
    if (data is! Map) return null;
    final contacts = data['contacts'];
    if (contacts is! List || contacts.isEmpty) return null;
    final first = contacts.first;
    if (first is! Map) return null;
    return ContactInfo.fromMap(Map<String, dynamic>.from(first));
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
    final generation = _cache.generation;
    final result = <int, Map<String, dynamic>>{};
    final missing = <int>[];
    for (final id in ids) {
      if (!forceRefresh) {
        final cached = _cache.peek(id);
        if (cached != null) {
          result[id] = cached;
          continue;
        }
      }
      missing.add(id);
    }
    if (missing.isNotEmpty) {
      final fetched = await _fetchBatch(missing);
      if (_cache.generation != generation) return const {};
      final now = DateTime.now();
      var changed = false;
      for (final id in missing) {
        final value = fetched[id];
        if (value != null) {
          _cache.putValue(id, value, at: now);
          _putLive(id, value);
          result[id] = value;
          changed = true;
        } else {
          _cache.markFailed(id, at: now);
        }
      }
      if (changed) revision.value++;
    }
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
    ttl: const Duration(minutes: 5),
    fetcher: _fetch,
  );

  static Future<ChatInfo?> get(int id, {bool forceRefresh = false}) =>
      _cache.get(id, forceRefresh: forceRefresh);

  static ChatInfo? peek(int id) => _cache.peek(id);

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
    ChatMembersStore.instance.applyChatPayload(first);
    return ChatInfo.fromMap(Map<String, dynamic>.from(first));
  }
}

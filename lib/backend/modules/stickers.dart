import 'dart:async';

import '../api.dart';
import '../../core/cache/request_cache.dart';
import '../../core/protocol/opcode_map.dart';
import '../../core/protocol/packet.dart';
import '../../core/utils/logger.dart';
import '../../models/sticker.dart';

class StickersModule {
  final Api _api;

  StickersModule(this._api) {
    _subscription = _api.pushStream
        .where((p) => p.opcode == Opcode.notifAssetsUpdate)
        .listen(_handleAssetsPush);
  }

  late final StreamSubscription<Packet> _subscription;
  int _generation = 0;
  final Map<int, StickerSet> _sets = {};
  late final _packs = RequestCache<int, StickerSet>(
    capacity: 256,
    ttl: const Duration(minutes: 30),
    fetcher: (id) async => (await _fetchSets([id]))[id],
    onFetched: (id, set) {
      if (_sets.containsKey(id)) _sets[id] = set;
    },
  );

  int get packCount => _packs.length;
  int get stickerCount => _stickers.length;
  int get catalogCount => _sets.length;

  void clear() {
    _generation++;
    _loading = null;
    _favoritesLoading = null;
    _sets.clear();
    _packs.clear();
    _stickers.clear();
    _itemRequests.clear();
    _orderedSetIds = [];
    _favoriteSetIds = [];
    _recentStickerIds = [];
  }

  Future<void> dispose() {
    clear();
    return _subscription.cancel();
  }

  final Map<int, StickerItem> _stickers = {};
  final _itemRequests = <String, Future<void>>{};
  List<int> _orderedSetIds = [];
  List<int> _favoriteSetIds = [];
  List<int> _recentStickerIds = [];

  Future<void>? _loading;
  Future<void>? _favoritesLoading;

  List<StickerSet> get sets =>
      _orderedSetIds.map((id) => _sets[id]).whereType<StickerSet>().toList();

  List<int> get favoriteSetIds => _favoriteSetIds;
  List<int> get recentStickerIds => _recentStickerIds;
  StickerItem? cachedSticker(int id) => _stickers[id];
  StickerSet? cachedSet(int id) =>
      _packs.peek(id, allowStale: true) ?? _sets[id];
  bool isFavorite(int setId) => _favoriteSetIds.contains(setId);

  Future<void> ensureLoaded() {
    final generation = _generation;
    return _loading ??= _loadSections().catchError((Object e) {
      if (generation == _generation) _loading = null;
      throw e;
    });
  }

  Future<void> ensureFavoritesLoaded() {
    final generation = _generation;
    return _favoritesLoading ??= _loadFavorites().catchError((Object e) {
      if (generation == _generation) _favoritesLoading = null;
      throw e;
    });
  }

  Future<void> _loadFavorites() async {
    final generation = _generation;
    final favIds = <int>[];
    final fav = await _api.sendRequestMap(Opcode.assetsUpdate, {
      'type': 'FAVORITE_STICKER',
      'sync': 0,
    });
    if (fav != null) {
      final sections = fav['sections'];
      if (sections is List) {
        for (final s in sections) {
          if (s is Map && s['id'] == 'FAVORITE_STICKER_SETS') {
            _appendIntList(favIds, s['stickerSets']);
          }
        }
      }
    }
    if (generation == _generation) _favoriteSetIds = favIds;
  }

  Future<void> _loadSections() async {
    final generation = _generation;
    final newSetIds = <int>[];
    int marker = 0;

    final stickerData = await _api.sendRequestMap(Opcode.assetsUpdate, {
      'type': 'STICKER',
      'sync': 0,
    });
    if (generation != _generation) return;
    if (stickerData != null) {
      final sections = stickerData['sections'];
      if (sections is List) {
        for (final s in sections) {
          if (s is! Map) continue;
          if (s['id'] == 'NEW_STICKER_SETS') {
            _appendIntList(newSetIds, s['stickerSets']);
            final m = s['marker'];
            if (m is int) marker = m;
          } else if (s['type'] == 'RECENTS') {
            _parseRecents(s['recentsList']);
          }
        }
      }
    }

    var guard = 0;
    while (marker != 0 && guard < 50) {
      guard++;
      final page = await _api.sendRequestMap(Opcode.assetsGet, {
        'sectionId': 'NEW_STICKER_SETS',
        'from': marker,
        'count': 100,
      });
      if (generation != _generation) return;
      if (page == null) break;
      final before = newSetIds.length;
      _appendIntList(newSetIds, page['stickerSets']);
      if (newSetIds.length == before) break;
      final m = page['marker'];
      marker = m is int ? m : 0;
    }

    await ensureFavoritesLoaded();
    if (generation != _generation) return;

    final ordered = <int>[];
    final seen = <int>{};
    for (final id in [..._favoriteSetIds, ...newSetIds]) {
      if (seen.add(id)) ordered.add(id);
    }
    _orderedSetIds = ordered;
    logger.i(
      'Стикеры: ${ordered.length} паков, ${_recentStickerIds.length} недавних',
    );

    for (final batch in _chunk(ordered, 100)) {
      final loaded = await _packs.getMany(batch, _fetchSets);
      if (generation != _generation) return;
      _sets.addAll(loaded);
    }
  }

  Future<Map<int, StickerSet>> _fetchSets(List<int> ids) async {
    final map = await _api.sendRequestMap(Opcode.assetsGetByIds, {
      'type': 'STICKER_SET',
      'ids': ids,
    });
    final list = map?['stickerSets'];
    if (list is! List) return {};
    return {
      for (final e in list.whereType<Map>())
        if (e['id'] is int) e['id'] as int: StickerSet.fromMap(e),
    };
  }

  Future<List<StickerItem>> ensureStickers(List<int> stickerIds) async {
    final generation = _generation;
    final missing = stickerIds
        .where((id) => !_stickers.containsKey(id))
        .toSet()
        .toList();
    for (final batch in _chunk(missing, 100)) {
      final key = batch.join(',');
      await _itemRequests.putIfAbsent(
        key,
        () => _loadItems(batch, generation).whenComplete(() {
          if (generation == _generation) _itemRequests.remove(key);
        }),
      );
      if (generation != _generation) return [];
    }
    return stickerIds
        .map((id) => _stickers[id])
        .whereType<StickerItem>()
        .toList();
  }

  Future<void> _loadItems(List<int> batch, int generation) async {
    final map = await _api.sendRequestMap(Opcode.assetsGetByIds, {
      'type': 'STICKER',
      'ids': batch,
    });
    if (generation != _generation) return;
    final list = map?['stickers'];
    if (list is! List) return;
    for (final e in list.whereType<Map>()) {
      if (e['id'] is int) _stickers[e['id'] as int] = StickerItem.fromMap(e);
    }
  }

  Future<StickerSet?> ensureSet(int setId) =>
      _packs.get(setId, staleWhileRevalidate: true);

  Future<void> ensureAllStickersLoaded() {
    final ids = <int>{..._recentStickerIds};
    for (final set in _sets.values) {
      ids.addAll(set.stickerIds);
    }
    return ensureStickers(ids.toList());
  }

  List<StickerItem> searchByTags(Set<String> emojiTargets) {
    if (emojiTargets.isEmpty) return const [];
    final result = <StickerItem>[];
    for (final sticker in _stickers.values) {
      for (final tag in sticker.tags) {
        if (emojiTargets.contains(_stripVariation(tag))) {
          result.add(sticker);
          break;
        }
      }
    }
    return result;
  }

  static String _stripVariation(String s) => s.replaceAll('️', '');

  void cacheSet(StickerSet set) {
    _packs.putValue(set.id, set);
    if (_orderedSetIds.contains(set.id)) _sets[set.id] = set;
  }

  Future<StickerSet?> resolveSetByLink(String link) async {
    final generation = _generation;
    final map = await _api.sendRequestMap(Opcode.linkInfo, {'link': link});
    if (generation != _generation || map == null) return null;
    final raw = map['stickerSet'];
    if (raw is! Map || raw['id'] is! int) return null;
    final set = StickerSet.fromMap(raw);
    cacheSet(set);
    return set;
  }

  Future<int?> resolveSetId(int stickerId) async {
    await ensureStickers([stickerId]);
    return _stickers[stickerId]?.setId;
  }

  Future<bool> favoriteSet(int setId) async {
    final generation = _generation;
    final map = await _api.sendRequestMap(Opcode.assetsAdd, {
      'type': 'FAVORITE_STICKER_SET',
      'id': setId,
    });
    final ok = map != null && map['success'] == true;
    if (generation == _generation && ok) _markFavorite(setId, true);
    return ok;
  }

  Future<bool> unfavoriteSet(int setId) async {
    final generation = _generation;
    final map = await _api.sendRequestMap(Opcode.assetsRemove, {
      'type': 'FAVORITE_STICKER_SET',
      'ids': [setId],
    });
    final ok = map != null && map['success'] == true;
    if (generation == _generation && ok) _markFavorite(setId, false);
    return ok;
  }

  void _handleAssetsPush(Packet push) {
    final payload = push.payload;
    if (payload is! Map) return;
    if (payload['type'] == 'STICKER_SET' || payload['type'] == 'STICKER') {
      clear();
      return;
    }
    if (payload['type'] != 'FAVORITE_STICKER_SET') return;
    final id = payload['id'];
    if (id is! int) return;
    switch (payload['updateType']) {
      case 'ADDED':
        _markFavorite(id, true);
      case 'REMOVED':
        _markFavorite(id, false);
    }
  }

  void _markFavorite(int setId, bool favorite) {
    if (favorite) {
      if (!_favoriteSetIds.contains(setId)) {
        _favoriteSetIds = [setId, ..._favoriteSetIds];
      }
    } else {
      if (_favoriteSetIds.contains(setId)) {
        _favoriteSetIds = _favoriteSetIds.where((id) => id != setId).toList();
      }
    }
  }

  void _parseRecents(dynamic list) {
    if (list is! List) return;
    final ids = <int>[];
    for (final e in list) {
      if (e is Map && e['type'] == 'STICKER') {
        final sid = e['stickerId'] ?? e['id'];
        if (sid is int) ids.add(sid);
      }
    }
    _recentStickerIds = ids;
  }

  void _appendIntList(List<int> target, dynamic raw) {
    if (raw is! List) return;
    for (final e in raw) {
      if (e is int) target.add(e);
    }
  }

  Iterable<List<T>> _chunk<T>(List<T> list, int size) sync* {
    for (var i = 0; i < list.length; i += size) {
      yield list.sublist(i, i + size > list.length ? list.length : i + size);
    }
  }
}

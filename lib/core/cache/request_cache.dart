import 'dart:async';

class _Entry<T> {
  T? value;
  DateTime? fetchedAt;
  DateTime? failedAt;
  Future<T?>? inFlight;
}

class RequestCache<K, T> {
  final void Function(K, T)? onFetched;
  final Duration ttl;
  final Duration failureBackoff;
  final int capacity;
  final Future<T?> Function(K id) fetcher;
  final Map<K, _Entry<T>> _entries = {};
  final _pending = <K, _Entry<T>>{};
  int _generation = 0;

  int get length => _entries.length;
  int get generation => _generation;

  RequestCache({
    required this.ttl,
    this.onFetched,
    required this.fetcher,
    this.failureBackoff = const Duration(seconds: 10),
    this.capacity = 1000,
  }) : assert(capacity > 0);

  _Entry<T> _entryFor(K id) {
    final existing = _entries.remove(id);
    if (existing != null) return _entries[id] = existing;

    if (_entries.length >= capacity) {
      final now = DateTime.now();
      final expired = _entries.entries.where((entry) {
        final fetched = entry.value.fetchedAt;
        final failed = entry.value.failedAt;
        return entry.value.inFlight == null &&
            (fetched == null || now.difference(fetched) >= ttl) &&
            (failed == null || now.difference(failed) >= failureBackoff);
      });
      _entries.remove(expired.firstOrNull?.key ?? _entries.keys.first);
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

  Future<T?> get(
    K id, {
    bool forceRefresh = false,
    bool staleWhileRevalidate = false,
    Future<T?> Function(K)? load,
  }) {
    final entry = _pending[id] ?? _entryFor(id);
    if (!forceRefresh && _isFresh(entry)) return Future.value(entry.value);
    final stale = !forceRefresh && staleWhileRevalidate ? entry.value : null;
    if (!forceRefresh && _isInFailureBackoff(entry)) return Future.value(stale);
    _pending[id] = entry;
    final future = entry.inFlight ??= _runFetch(entry, id, load ?? fetcher);
    return stale == null ? future : Future.value(stale);
  }

  Future<Map<K, T>> getMany(
    Iterable<K> ids,
    Future<Map<K, T>> Function(List<K>) fetchBatch, {
    bool forceRefresh = false,
    bool staleWhileRevalidate = false,
  }) async {
    final generation = _generation;
    final batch = Completer<Map<K, T>>();
    final missing = <K>[];
    final result = <K, T>{};
    final pending = <Future<void>>[];
    for (final id in ids.toSet()) {
      final cached = forceRefresh ? null : peek(id);
      if (cached != null) {
        result[id] = cached;
        continue;
      }
      final request = get(
        id,
        forceRefresh: forceRefresh,
        staleWhileRevalidate: staleWhileRevalidate,
        load: (key) {
          missing.add(key);
          return batch.future.then((values) => values[key]);
        },
      );
      pending.add(
        request.then((value) {
          if (value != null) result[id] = value;
        }),
      );
    }
    if (missing.isNotEmpty) {
      batch.complete(Future.sync(() => fetchBatch(missing)));
    }
    await Future.wait(pending);
    return generation == _generation ? result : {};
  }

  Future<T?> _runFetch(
    _Entry<T> entry,
    K id,
    Future<T?> Function(K) load,
  ) async {
    final generation = _generation;
    try {
      final result = await Future.sync(() => load(id));
      if (generation != _generation) return null;
      if (!identical(_pending[id], entry)) return _entries[id]?.value;
      if (result == null) {
        entry.failedAt = DateTime.now();
        return null;
      }
      onFetched?.call(id, result);
      entry.value = result;
      entry.fetchedAt = DateTime.now();
      entry.failedAt = null;
      return result;
    } catch (_) {
      entry.failedAt = DateTime.now();
      return null;
    } finally {
      if (identical(_pending[id], entry)) _pending.remove(id);
      entry.inFlight = null;
    }
  }

  T? peek(K id, {bool allowStale = false}) {
    final entry = _entries[id];
    if (entry == null || (!allowStale && !_isFresh(entry))) return null;
    _entries.remove(id);
    _entries[id] = entry;
    return entry.value;
  }

  void invalidateWhere(bool Function(K) matches) {
    _pending.removeWhere((key, _) => matches(key));
    _entries.removeWhere((key, _) => matches(key));
  }

  void invalidate(K id) {
    _pending.remove(id);
    _entries.remove(id);
  }

  void clear() {
    _pending.clear();
    _entries.clear();
    _generation++;
  }

  void putValue(K id, T value, {DateTime? at}) {
    invalidate(id);
    final entry = _entryFor(id);
    entry.value = value;
    entry.fetchedAt = at ?? DateTime.now();
    entry.failedAt = null;
  }

  void markFailed(K id, {DateTime? at}) {
    final entry = _entryFor(id);
    entry.failedAt = at ?? DateTime.now();
  }
}

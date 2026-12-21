import 'package:flutter/foundation.dart';

class NotifierCache<K, V> {
  NotifierCache(this.capacity);

  final int capacity;
  final _entries = <K, _CachedNotifier<V>>{};

  int get length => _entries.length;
  Iterable<ValueNotifier<V>> get values => _entries.values.toList();
  ValueNotifier<V>? operator [](K key) => _entries[key];

  ValueNotifier<V> obtain(K key, V Function() create) {
    final existing = _entries.remove(key);
    if (existing != null) return _entries[key] = existing;
    _trim(capacity - 1);
    return _entries[key] = _CachedNotifier(create(), () => _trim(capacity));
  }

  void _trim(int limit) {
    if (_entries.length <= limit) return;
    final idle = _entries.entries
        .where((entry) => !entry.value.observed)
        .take(_entries.length - limit)
        .map((entry) => entry.key)
        .toList();
    for (final key in idle) {
      _entries.remove(key);
    }
  }

  void removeIdle() => _trim(0);
}

class _CachedNotifier<V> extends ValueNotifier<V> {
  _CachedNotifier(super.value, this.onIdle);
  final VoidCallback onIdle;

  bool get observed => hasListeners;

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (!hasListeners) onIdle();
  }
}

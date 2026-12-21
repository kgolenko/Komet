class RlottieMemoryBudget {
  RlottieMemoryBudget({required this.readyLimit, required this.workLimit});

  final int readyLimit;
  final int workLimit;
  final _frames = <Object, _FrameReservation>{};
  int _readyBytes = 0;
  int _workBytes = 0;
  int _workers = 0;

  int get readyBytes => _readyBytes;

  bool reserveWork(int bytes) {
    if (_workers >= 2 || bytes <= 0 || _workBytes + bytes > workLimit) {
      return false;
    }
    _workers++;
    _workBytes += bytes;
    return true;
  }

  void releaseWork(int bytes) {
    _workers--;
    _workBytes -= bytes;
  }

  bool reserveFrames(Object key, int bytes, void Function() onEvict) {
    final current = _frames[key];
    final additional = bytes - (current?.bytes ?? 0);
    if (bytes <= 0 || bytes > readyLimit) return false;
    if (_readyBytes + additional > readyLimit) {
      final candidates = _frames.entries
          .where((entry) => !entry.value.active && entry.key != key)
          .toList();
      for (final candidate in candidates) {
        discard(candidate.key);
        candidate.value.onEvict();
        if (_readyBytes + additional <= readyLimit) break;
      }
    }
    if (_readyBytes + additional > readyLimit) return false;
    _frames[key] = _FrameReservation(bytes, onEvict);
    _readyBytes += additional;
    return true;
  }

  void setActive(Object key, bool active) {
    final reservation = _frames.remove(key);
    if (reservation == null) return;
    _frames[key] = reservation..active = active;
  }

  void trimIdle(int limit) {
    if (_readyBytes <= limit) return;
    for (final entry in _frames.entries.toList()) {
      if (entry.value.active) continue;
      discard(entry.key);
      entry.value.onEvict();
      if (_readyBytes <= limit) break;
    }
  }

  void discard(Object key) {
    _readyBytes -= _frames.remove(key)?.bytes ?? 0;
  }
}

class _FrameReservation {
  _FrameReservation(this.bytes, this.onEvict);

  final int bytes;
  final void Function() onEvict;
  bool active = true;
}

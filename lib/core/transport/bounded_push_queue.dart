import 'dart:async';
import 'dart:collection';

import '../protocol/opcode_map.dart';
import '../protocol/packet.dart';
import '../utils/logger.dart';
import '../utils/retained_size.dart';

enum PushAdmission { accepted, presenceSkipped, overflow, resyncing }

class BoundedPushQueue {
  BoundedPushQueue({
    required Future<void> Function(Packet) handle,
    this.maxPackets = 256,
    this.maxBytes = 8 * 1024 * 1024,
  }) : _handle = handle,
       assert(maxPackets > 0),
       assert(maxBytes > 64);

  final Future<void> Function(Packet) _handle;
  final int maxPackets;
  final int maxBytes;
  final _waiting = Queue<_QueuedPush>();
  final _presence = <int, _QueuedPush>{};

  Completer<void>? _work;
  _QueuedPush? _active;
  int _bytes = 0;
  bool _draining = false;
  bool _overflowed = false;
  bool _paused = false;

  Future<void> get drained => _work?.future ?? Future.value();
  int get retainedPackets => _waiting.length + (_active == null ? 0 : 1);
  int get retainedBytes => _bytes;

  PushAdmission add(Packet packet) {
    if (_overflowed) return PushAdmission.resyncing;

    final isPresence = packet.opcode == Opcode.notifPresence;
    final payload = packet.payload;
    final userId = isPresence && payload is Map ? payload['userId'] : null;
    if (isPresence && userId is! int) return PushAdmission.presenceSkipped;

    final previous = userId is int ? _presence[userId] : null;
    if (previous != null) _removePresence(previous);
    final bytes = 64 + estimatedRetainedBytes(payload, limit: maxBytes - 64);
    if (!isPresence && bytes <= maxBytes) {
      while (!_fits(bytes) && _presence.isNotEmpty) {
        _removePresence(_presence.values.first);
      }
    }
    if (!_fits(bytes)) {
      if (isPresence) return PushAdmission.presenceSkipped;
      _overflowed = true;
      return PushAdmission.overflow;
    }

    final entry = _QueuedPush(packet, bytes, userId is int ? userId : null);
    if (entry.userId case final id?) _presence[id] = entry;
    _waiting.addLast(entry);
    _bytes += bytes;
    _work ??= Completer<void>();
    _pump();
    return PushAdmission.accepted;
  }

  bool _fits(int bytes) =>
      retainedPackets < maxPackets && bytes <= maxBytes - _bytes;

  void _removePresence(_QueuedPush entry) {
    _presence.remove(entry.userId);
    _waiting.remove(entry);
    _bytes -= entry.bytes;
  }

  void setPaused(bool paused) {
    _paused = paused;
    _pump();
  }

  void resumeAdmissions() => _overflowed = false;

  void reset() {
    _waiting.clear();
    _presence.clear();
    _bytes = _active?.bytes ?? 0;
    _overflowed = false;
    _paused = false;
    _finishIfIdle();
  }

  void _pump() {
    if (!_paused && !_draining && _waiting.isNotEmpty) unawaited(_drain());
  }

  Future<void> _drain() async {
    _draining = true;
    try {
      while (!_paused && _waiting.isNotEmpty) {
        final entry = _waiting.removeFirst();
        if (entry.userId case final id?) _presence.remove(id);
        _active = entry;
        try {
          await _handle(entry.packet);
        } catch (error) {
          logger.w('Could not apply chat push ${entry.packet.opcode}: $error');
        } finally {
          _bytes -= entry.bytes;
          _active = null;
        }
      }
    } finally {
      _draining = false;
      _finishIfIdle();
    }
  }

  void _finishIfIdle() {
    if (retainedPackets != 0) return;
    _work?.complete();
    _work = null;
  }
}

class _QueuedPush {
  const _QueuedPush(this.packet, this.bytes, this.userId);

  final Packet packet;
  final int bytes;
  final int? userId;
}

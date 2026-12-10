import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../protocol/opcode_map.dart';
import '../utils/log_redact.dart';

enum TrafficDirection { outgoing, incoming, event }

class TrafficEntry {
  TrafficEntry._({
    required this.id,
    required this.direction,
    required this.time,
    required this.label,
    this.opcode,
    this.seq,
    this.cmd,
    this.byteSize,
    this.detail,
    String? payloadJson,
  }) : _payloadJson = payloadJson;

  final int id;
  final TrafficDirection direction;
  final DateTime time;
  final String label;
  final int? opcode;
  final int? seq;
  final int? cmd;
  final int? byteSize;
  final String? detail;
  final String? _payloadJson;

  bool get hasPayload => _payloadJson != null;
  Object? get payload => hasPayload ? jsonDecode(_payloadJson!) : null;
  String get prettyPayload =>
      const JsonEncoder.withIndent('  ').convert(payload);

  int get retainedBytes =>
      256 +
      _utf8Length(label) +
      _utf8Length(detail ?? '') +
      _utf8Length(_payloadJson ?? '');

  String toJsonLine() {
    final metadata = jsonEncode({
      'time': time.toIso8601String(),
      'direction': direction.name,
      'label': label,
      'opcode': ?opcode,
      'seq': ?seq,
      'cmd': ?cmd,
      'jsonBytes': ?byteSize,
      'detail': ?detail,
    });
    final payload = _payloadJson;
    if (payload == null) return metadata;
    return '${metadata.substring(0, metadata.length - 1)},"payload":$payload}';
  }
}

class TrafficMonitor extends ChangeNotifier {
  TrafficMonitor();
  static final TrafficMonitor instance = TrafficMonitor();

  static const maxEntryBytes = 8 * 1024;
  static const maxBufferBytes = 4 * 1024 * 1024;
  static const _maxEntries = 2000;
  static const _prefKey = 'dev_traffic_capture';

  final _entries = ListQueue<(TrafficEntry, int)>();
  int _nextId = 0;
  int _clearedThrough = 0;
  int _retainedBytes = 0;
  String? _activeEndpoint;
  bool _notifyScheduled = false;
  bool truncated = false;

  final captureEnabled = ValueNotifier(false);

  bool get enabled => captureEnabled.value;
  String? get activeEndpoint => _activeEndpoint;
  bool get hasEntries =>
      _entries.isNotEmpty && _entries.last.$1.id > _clearedThrough;
  List<TrafficEntry> get entries => [
    for (final (entry, _) in _entries)
      if (entry.id > _clearedThrough) entry,
  ];
  List<TrafficEntry> get sessionEntries => [
    for (final (entry, _) in _entries) entry,
  ];

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    captureEnabled.value = prefs.getBool(_prefKey) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    if (captureEnabled.value != value) {
      captureEnabled.value = value;
      notifyListeners();
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
  }

  void clear() {
    _clearedThrough = _nextId;
    notifyListeners();
  }

  Iterable<String> _exportChunks() sync* {
    final snapshot = entries;
    final header = jsonEncode({
      'tool': 'Komet traffic monitor',
      'exportedAt': DateTime.now().toIso8601String(),
      'endpoint': _activeEndpoint,
      'entryCount': snapshot.length,
      'sensitiveDataRedacted': true,
    });
    yield '${header.substring(0, header.length - 1)},"entries":[';
    for (var i = 0; i < snapshot.length; i++) {
      if (i > 0) yield ',';
      yield snapshot[i].toJsonLine();
    }
    yield ']}';
  }

  Future<void> writeExport(File file) async {
    final output = await file.open(mode: FileMode.write);
    try {
      final chunk = StringBuffer();
      for (final line in _exportChunks()) {
        chunk.write(line);
        if (chunk.length < 64 * 1024) continue;
        await output.writeString(chunk.toString());
        chunk.clear();
      }
      if (chunk.isNotEmpty) await output.writeString(chunk.toString());
    } finally {
      await output.close();
    }
  }

  void recordWire({
    required bool outgoing,
    required int opcode,
    required int seq,
    required int cmd,
    required String json,
  }) {
    final bytes = _utf8Length(json);
    final label = Opcode.name(opcode);
    final payloadLimit = maxEntryBytes - 256 - _utf8Length(label);
    String? payload;
    if (enabled && bytes <= payloadLimit) {
      try {
        final decoded = jsonDecode(json);
        if (decoded is Map || decoded is List) {
          final encoded = jsonEncode(redactForLog(decoded, hidePhone: true));
          if (_utf8Length(encoded) <= payloadLimit) payload = encoded;
        }
      } on FormatException {
        payload = null;
      }
    }
    _add(
      TrafficEntry._(
        id: ++_nextId,
        direction: outgoing
            ? TrafficDirection.outgoing
            : TrafficDirection.incoming,
        time: DateTime.now(),
        label: label,
        opcode: opcode,
        seq: seq,
        cmd: cmd,
        byteSize: bytes,
        payloadJson: payload,
      ),
    );
  }

  void recordEvent(String label, {String? detail, String? endpoint}) {
    if (endpoint != null) _activeEndpoint = endpoint;
    _add(
      TrafficEntry._(
        id: ++_nextId,
        direction: TrafficDirection.event,
        time: DateTime.now(),
        label: _shortLabel(label),
        detail: detail == null ? null : _shortLabel(detail),
      ),
    );
  }

  String _shortLabel(String value) =>
      value.length <= 512 ? value : value.substring(0, 512);

  void _add(TrafficEntry entry) {
    final bytes = entry.retainedBytes;
    _entries.addLast((entry, bytes));
    _retainedBytes += bytes;
    while (_retainedBytes > maxBufferBytes || _entries.length > _maxEntries) {
      _retainedBytes -= _entries.removeFirst().$2;
      truncated = true;
    }
    if (_notifyScheduled || !hasListeners) return;
    _notifyScheduled = true;
    Future.microtask(() {
      _notifyScheduled = false;
      if (hasListeners) notifyListeners();
    });
  }

  @override
  void dispose() {
    captureEnabled.dispose();
    super.dispose();
  }
}

int _utf8Length(String value) {
  var bytes = value.length;
  for (var i = 0; i < value.length; i++) {
    final unit = value.codeUnitAt(i);
    if (unit <= 0x7f) continue;
    if (unit <= 0x7ff) {
      bytes++;
    } else if (unit >= 0xd800 &&
        unit <= 0xdbff &&
        i + 1 < value.length &&
        (value.codeUnitAt(i + 1) & 0xfc00) == 0xdc00) {
      bytes += 2;
      i++;
    } else {
      bytes += 2;
    }
  }
  return bytes;
}

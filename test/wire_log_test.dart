import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/transport/traffic_monitor.dart';

void main() {
  late TrafficMonitor monitor;

  setUp(() {
    monitor = TrafficMonitor();
  });

  tearDown(() => monitor.dispose());

  test('keeps metadata only when payload capture is disabled', () {
    monitor.recordWire(
      outgoing: true,
      opcode: 1,
      seq: 2,
      cmd: 0,
      json: '{"text":"т"}',
    );
    final entry = monitor.entries.single;
    expect(entry.seq, 2);
    expect(entry.byteSize, utf8.encode('{"text":"т"}').length);
    expect(entry.payload, isNull);
  });

  test('redacts stored payload and omits oversized and invalid JSON', () {
    monitor.captureEnabled.value = true;
    monitor.recordWire(
      outgoing: true,
      opcode: 1,
      seq: 1,
      cmd: 0,
      json: '{"token":"synthetic-secret","n":3}',
    );
    monitor.recordWire(
      outgoing: true,
      opcode: 1,
      seq: 2,
      cmd: 0,
      json: '{"sample":"${'ж' * 4500}"}',
    );
    monitor.recordWire(
      outgoing: true,
      opcode: 1,
      seq: 3,
      cmd: 0,
      json: 'synthetic-secret',
    );
    final entries = monitor.entries;
    expect(entries.first.payload, {'token': '***', 'n': 3});
    expect(entries[1].payload, isNull);
    expect(entries[2].payload, isNull);
    expect(entries.first.toJsonLine(), isNot(contains('synthetic-secret')));
  });

  test('evicts old records under the byte limit', () {
    monitor.captureEnabled.value = true;
    final json = '{"sample":"${'a' * 7600}"}';
    for (var i = 0; i < 1000; i++) {
      monitor.recordWire(
        outgoing: false,
        opcode: 1,
        seq: i,
        cmd: 1,
        json: json,
      );
    }
    final sizes = monitor.entries.map((entry) => entry.retainedBytes).toList();
    expect(sizes.every((size) => size <= 8192), isTrue);
    expect(sizes.reduce((a, b) => a + b), lessThanOrEqualTo(4 * 1024 * 1024));
    expect(monitor.entries.first.seq, greaterThan(0));
    expect(monitor.entries.last.seq, 999);
  });
}

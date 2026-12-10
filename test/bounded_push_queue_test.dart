import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/protocol/opcode_map.dart';
import 'package:komet/core/protocol/packet.dart';
import 'package:komet/core/transport/bounded_push_queue.dart';

void main() {
  test(
    'packet limit includes the in-flight write and preserves FIFO',
    () async {
      final gate = Completer<void>();
      final delivered = <int>[];
      final queue = BoundedPushQueue(
        maxPackets: 3,
        handle: (packet) async {
          if (packet.seq == 1) await gate.future;
          delivered.add(packet.seq);
        },
      );

      expect(
        queue.add(Packet(seq: 1, opcode: Opcode.notifMessage)),
        PushAdmission.accepted,
      );
      expect(
        queue.add(Packet(seq: 2, opcode: Opcode.notifMsgDelete)),
        PushAdmission.accepted,
      );
      expect(
        queue.add(Packet(seq: 3, opcode: Opcode.notifMsgReactionsChanged)),
        PushAdmission.accepted,
      );
      expect(
        queue.add(Packet(seq: 4, opcode: Opcode.notifMark)),
        PushAdmission.overflow,
      );
      expect(
        queue.add(Packet(seq: 5, opcode: Opcode.notifMessage)),
        PushAdmission.resyncing,
      );
      expect(queue.retainedPackets, 3);

      gate.complete();
      await queue.drained;
      expect(delivered, [1, 2, 3]);
      queue.resumeAdmissions();
      expect(
        queue.add(Packet(seq: 6, opcode: Opcode.notifMark)),
        PushAdmission.accepted,
      );
      await queue.drained;
      expect(delivered, [1, 2, 3, 6]);
    },
  );

  test('byte limit begins recovery even with packet slots available', () async {
    final queue = BoundedPushQueue(
      maxPackets: 20,
      maxBytes: 1024,
      handle: (_) async {},
    );
    queue.setPaused(true);
    final body = List.filled(300, 'x').join();

    expect(
      queue.add(Packet(opcode: Opcode.notifMessage, payload: body)),
      PushAdmission.accepted,
    );
    expect(
      queue.add(Packet(opcode: Opcode.notifMessage, payload: body)),
      PushAdmission.overflow,
    );
    expect(queue.retainedBytes, lessThanOrEqualTo(1024));
    expect(queue.retainedPackets, 1);

    queue.setPaused(false);
    await queue.drained;
    expect(queue.retainedBytes, 0);
  });

  test(
    'presence is coalesced by user and yields capacity to ordered pushes',
    () async {
      final seen = <int>[];
      final queue = BoundedPushQueue(
        maxPackets: 3,
        handle: (packet) async {
          seen.add(packet.seq);
        },
      );
      queue.setPaused(true);
      queue.add(
        Packet(seq: 1, opcode: Opcode.notifPresence, payload: {'userId': 5}),
      );
      queue.add(Packet(seq: 2, opcode: Opcode.notifMessage));
      queue.add(
        Packet(seq: 3, opcode: Opcode.notifPresence, payload: {'userId': 5}),
      );
      queue.add(
        Packet(seq: 4, opcode: Opcode.notifPresence, payload: {'userId': 6}),
      );
      expect(queue.retainedPackets, 3);
      expect(
        queue.add(Packet(seq: 5, opcode: Opcode.notifMsgDelete)),
        PushAdmission.accepted,
      );

      queue.setPaused(false);
      await queue.drained;
      expect(seen, [2, 4, 5]);
    },
  );
}

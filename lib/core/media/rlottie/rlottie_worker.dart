import 'dart:ffi';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';

import 'rlottie_ffi.dart';

class RenderJob {
  const RenderJob(this.id, this.json, this.cacheKey, this.px, this.libPath);

  final int id;
  final String json;
  final String cacheKey;
  final int px;
  final String? libPath;
}

class ClipMeta {
  const ClipMeta(this.jobId, this.totalFrame, this.durationMs);

  final int jobId;
  final int totalFrame;
  final int durationMs;
}

class RenderNext {
  const RenderNext(this.jobId, this.index, this.frameCount);

  final int jobId;
  final int index;
  final int frameCount;
}

class RenderedFrame {
  const RenderedFrame(this.jobId, this.index, this.data);

  final int jobId;
  final int index;
  final TransferableTypedData data;
}

class RenderDone {
  const RenderDone(this.jobId);
  final int jobId;
}

class RenderError {
  const RenderError(this.jobId, this.message);
  final int jobId;
  final String message;
}

class CancelJob {
  const CancelJob(this.jobId);
  final int jobId;
}

void rlottieWorkerMain(SendPort toMain) {
  final port = ReceivePort();
  toMain.send(port.sendPort);

  _RenderingClip? clip;
  RlottieBindings? bindings;
  String? boundLibPath;

  void finish(_RenderingClip current) {
    current.close();
    clip = null;
    toMain.send(RenderDone(current.job.id));
  }

  port.listen((message) {
    if (message is RenderJob) {
      try {
        if (bindings == null || boundLibPath != message.libPath) {
          bindings = RlottieBindings.open(path: message.libPath);
          boundLibPath = message.libPath;
        }
        final rl = bindings;
        if (rl == null) throw StateError('rlottie unavailable');
        final anim = rl.loadFromData(message.json, message.cacheKey);
        if (anim == null) throw StateError('rlottie parse failed');
        final current = _RenderingClip(message, rl, anim);
        clip = current;
        toMain.send(current.metadata());
      } catch (error) {
        clip?.close();
        clip = null;
        toMain.send(RenderError(message.id, error.toString()));
      }
      return;
    }

    final current = clip;
    if (current == null) return;
    if (message is CancelJob && message.jobId == current.job.id) {
      finish(current);
    } else if (message is RenderNext && message.jobId == current.job.id) {
      try {
        toMain.send(current.render(message));
        if (message.index + 1 >= message.frameCount) finish(current);
      } catch (error) {
        current.close();
        clip = null;
        toMain.send(RenderError(current.job.id, error.toString()));
      }
    }
  });
}

class _RenderingClip {
  _RenderingClip(this.job, this.bindings, this.animation);

  final RenderJob job;
  final RlottieBindings bindings;
  final Pointer<Void> animation;
  Pointer<Uint32>? _buffer;
  late final int _total = bindings.totalFrame(animation);

  ClipMeta metadata() {
    if (_total <= 0) throw StateError('rlottie clip has no frames');
    final fps = bindings.frameRate(animation);
    final duration = fps.isFinite && fps > 0
        ? math.max(1, (_total / fps * 1000).round())
        : 1000;
    final count = fps > 30 && _total > 1
        ? (duration * 30 / 1000).round().clamp(2, _total)
        : _total;
    return ClipMeta(job.id, count, duration);
  }

  RenderedFrame render(RenderNext request) {
    final pixels = job.px * job.px;
    final buffer = _buffer ??= calloc<Uint32>(pixels);
    final src = request.frameCount == 1
        ? 0
        : (request.index * (_total - 1) / (request.frameCount - 1)).round();
    bindings.render(animation, src, buffer, job.px);
    final bytes = buffer.cast<Uint8>().asTypedList(pixels * 4);
    return RenderedFrame(
      job.id,
      request.index,
      TransferableTypedData.fromList([bytes]),
    );
  }

  void close() {
    final buffer = _buffer;
    if (buffer != null) calloc.free(buffer);
    bindings.destroy(animation);
  }
}

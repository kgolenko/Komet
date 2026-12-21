import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../utils/logger.dart';
import 'rlottie_disk_cache.dart';
import 'rlottie_ffi.dart';
import 'rlottie_memory_budget.dart';
import 'rlottie_worker.dart';

class RlottieClip {
  RlottieClip({required this.key, required this.px});

  final String key;
  final int px;
  final ValueNotifier<int> ready = ValueNotifier(0);
  final List<ui.Image> _images = [];
  int frameCount = 0;
  int durationMs = 1000;
  int _active = 0;

  ui.Image? frameAt(int index) =>
      _images.isEmpty ? null : _images[index.clamp(0, _images.length - 1)];

  void _append(ui.Image image) {
    _images.add(image);
    ready.value = _images.length;
  }

  void _dispose() {
    for (final image in _images) {
      image.dispose();
    }
    _images.clear();
    ready.dispose();
  }
}

class _Job {
  _Job(this.id, this.url, this.clip, this.inlineJson, this.firstFrameOnly);

  final int id;
  final String url;
  final RlottieClip clip;
  final ready = Completer<RlottieClip?>();
  final finished = Completer<void>();
  String? inlineJson;
  final bool firstFrameOnly;
  bool running = false;
  bool cancelled = false;
  bool keep = false;
  SendPort? worker;
}

class _Worker {
  _Worker(this.port, this.events);

  final SendPort port;
  final StreamIterator<dynamic> events;

  static Future<_Worker> spawn() async {
    final receive = ReceivePort();
    final events = StreamIterator(receive);
    try {
      await Isolate.spawn(rlottieWorkerMain, receive.sendPort);
      if (!await events.moveNext()) throw StateError('rlottie worker stopped');
      return _Worker(events.current as SendPort, events);
    } catch (_) {
      await events.cancel();
      receive.close();
      rethrow;
    }
  }

  Future<dynamic> next(int jobId) async {
    if (!await events.moveNext()) throw StateError('rlottie worker stopped');
    final event = events.current;
    if (event is RenderError && event.jobId == jobId) {
      throw _WorkerRenderException(event.message);
    }
    return event;
  }

  Future<void> drain(int jobId) async {
    while (await events.moveNext()) {
      final event = events.current;
      if (event is RenderDone && event.jobId == jobId ||
          event is RenderError && event.jobId == jobId) {
        return;
      }
    }
  }
}

class RlottieEngine {
  RlottieEngine._();
  static final RlottieEngine instance = RlottieEngine._();
  static String? debugLibraryPath;

  static const maxModelCount = 32;
  static const maxReadyBytes = 64 * 1024 * 1024;
  static const maxWorkBytes = 16 * 1024 * 1024;
  static const _maxClipBytes = maxReadyBytes ~/ 8;
  static const _workPerJob = maxWorkBytes ~/ 2;

  final _budget = RlottieMemoryBudget(
    readyLimit: maxReadyBytes,
    workLimit: maxWorkBytes,
  );
  final _clips = <String, _Job>{};
  final _queue = ListQueue<_Job>();
  final _idleSlots = <int>{0, 1};
  final _workers = <int, _Worker>{};

  int get reservedBytes => _budget.readyBytes;
  int get activeClips =>
      _clips.values.where((job) => job.clip._active > 0).length;
  int get frameCount =>
      _clips.values.fold(0, (sum, job) => sum + job.clip._images.length);
  void clearIdle() => _budget.trimIdle(0);

  void _trimReleasedFrames() {
    if (defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      _budget.trimIdle(16 * 1024 * 1024);
    }
  }

  int _nextId = 0;
  bool? _available;

  bool get available => _available ??= () {
    final bindings = RlottieBindings.open(path: debugLibraryPath);
    if (bindings == null) return false;
    bindings.configureModelCache(maxModelCount);
    return true;
  }();

  Future<RlottieClip?> acquire(
    String url,
    int px, {
    String? inlineJson,
    ValueListenable<bool>? cancellation,
    bool firstFrameOnly = false,
  }) async {
    if (!available || !_validSize(px) || cancellation?.value == true) {
      return null;
    }
    final job = _enqueue(
      url,
      px,
      inlineJson: inlineJson,
      background: firstFrameOnly,
      firstFrameOnly: firstFrameOnly,
    );
    final cancelled = Completer<RlottieClip?>();
    void onCancel() {
      if (cancellation!.value && !cancelled.isCompleted) {
        cancelled.complete(null);
      }
    }

    cancellation?.addListener(onCancel);
    RlottieClip? clip;
    try {
      final result = cancellation == null
          ? await job.ready.future
          : await Future.any([job.ready.future, cancelled.future]);
      if (cancellation?.value != true) clip = result;
      return clip;
    } finally {
      cancellation?.removeListener(onCancel);
      if (clip == null) release(job.clip);
    }
  }

  Future<void> prewarm(String url, int px) async {
    if (!available || !_validSize(px)) return;
    final job = _enqueue(url, px, background: true);
    await job.finished.future;
    release(job.clip);
  }

  bool _validSize(int px) => px > 0 && px <= 384;

  _Job _enqueue(
    String url,
    int px, {
    String? inlineJson,
    bool background = false,
    bool firstFrameOnly = false,
  }) {
    final fullKey = '$url@$px';
    final key = firstFrameOnly ? '$fullKey:first' : fullKey;
    var job = _clips[key];
    if (job == null) {
      job = _Job(
        ++_nextId,
        url,
        RlottieClip(key: key, px: px),
        inlineJson,
        firstFrameOnly,
      );
      _clips[key] = job;
      _queue.addLast(job);
    }
    job.clip._active++;
    _budget.setActive(job.id, true);
    if (!job.running && !job.finished.isCompleted && !background) {
      _queue.remove(job);
      _queue.addFirst(job);
    }
    _startNext();
    return job;
  }

  void _startNext() {
    while (_queue.isNotEmpty &&
        _idleSlots.isNotEmpty &&
        _budget.reserveWork(_workPerJob)) {
      final job = _queue.removeFirst()..running = true;
      final slot = _idleSlots.first;
      _idleSlots.remove(slot);
      unawaited(_run(job, slot));
    }
  }

  void release(RlottieClip clip) {
    assert(clip._active > 0);
    if (--clip._active != 0) return;
    final job = _clips[clip.key];
    if (job == null || !identical(job.clip, clip)) return;
    if (job.finished.isCompleted) {
      _budget.setActive(job.id, false);
      _trimReleasedFrames();
      return;
    }
    if (job.keep) {
      _budget.setActive(job.id, true);
      return;
    }
    job.cancelled = true;
    _clips.remove(clip.key);
    job.worker?.send(CancelJob(job.id));
    if (!job.running) {
      _queue.remove(job);
      _finish(job);
    }
  }

  Future<void> _run(_Job job, int slot) async {
    try {
      final inlineJson = job.inlineJson;
      job.inlineJson = null;
      if (inlineJson == null && await _readDisk(job)) return;
      if (job.cancelled) return;
      final json = inlineJson ?? await _fetchJson(job.url);
      if (json == null || job.cancelled) return;
      final worker = _workers[slot] ??= await _Worker.spawn();
      if (job.cancelled) return;
      job.worker = worker.port;
      await _render(
        job,
        worker,
        json,
        persist: inlineJson == null && !job.firstFrameOnly,
      );
    } catch (error) {
      if (!job.cancelled) logger.w('rlottie load failed: $error');
    } finally {
      _finish(job);
      _budget.releaseWork(_workPerJob);
      _idleSlots.add(slot);
      _startNext();
    }
  }

  bool _reserve(_Job job, int requested, int durationMs) {
    final clip = job.clip;
    final frameBytes = clip.px * clip.px * 4;
    final count = job.firstFrameOnly
        ? 1
        : math.min(requested, _maxClipBytes ~/ frameBytes);
    if (!_budget.reserveFrames(job.id, count * frameBytes, () {
      if (identical(_clips[clip.key], job)) _clips.remove(clip.key);
      clip._dispose();
    })) {
      return false;
    }
    clip.frameCount = count;
    clip.durationMs = durationMs;
    return true;
  }

  Future<bool> _readDisk(_Job job) async {
    final clip = job.clip;
    final disk = await RlottieDiskCache.instance.open(job.url, clip.px);
    if (disk == null) return false;
    try {
      if (job.cancelled) return true;
      if (!_reserve(job, disk.frameCount, disk.durationMs)) return true;
      for (var i = 0; i < clip.frameCount && !job.cancelled; i++) {
        final source = clip.frameCount == 1
            ? 0
            : (i * (disk.frameCount - 1) / (clip.frameCount - 1)).round();
        await _decodeFrame(job, await disk.readFrame(source));
      }
      return true;
    } finally {
      await disk.close();
    }
  }

  Future<void> _render(
    _Job job,
    _Worker worker,
    String json, {
    required bool persist,
  }) async {
    final clip = job.clip;
    DiskClipWriter? disk;
    var ended = false;
    try {
      worker.port.send(
        RenderJob(job.id, json, job.url, clip.px, debugLibraryPath),
      );
      final meta = await worker.next(job.id);
      if (meta is RenderDone) {
        ended = true;
        return;
      }
      if (job.cancelled ||
          meta is! ClipMeta ||
          !_reserve(job, meta.totalFrame, meta.durationMs)) {
        return;
      }
      if (persist) {
        disk = await RlottieDiskCache.instance.create(
          url: job.url,
          px: clip.px,
          frameCount: clip.frameCount,
          frameRate: clip.frameCount * 1000 / clip.durationMs,
          durationMs: clip.durationMs,
        );
      }
      for (var i = 0; i < clip.frameCount && !job.cancelled; i++) {
        worker.port.send(RenderNext(job.id, i, clip.frameCount));
        final event = await worker.next(job.id);
        if (event is RenderDone) {
          ended = true;
          return;
        }
        if (event is! RenderedFrame || job.cancelled) return;
        final bytes = event.data.materialize().asUint8List();
        await _decodeFrame(job, bytes);
        if (disk != null && !job.cancelled) {
          try {
            await disk.writeFrame(bytes);
          } catch (_) {
            await disk.close(complete: false);
            disk = null;
          }
        }
      }
      if (!job.cancelled) {
        await worker.next(job.id);
        ended = true;
      }
    } on _WorkerRenderException {
      ended = true;
      rethrow;
    } finally {
      job.worker = null;
      if (!ended) {
        worker.port.send(CancelJob(job.id));
        await worker.drain(job.id);
      }
      await disk?.close(
        complete: !job.cancelled && clip.ready.value == clip.frameCount,
      );
    }
  }

  Future<void> _decodeFrame(_Job job, Uint8List bytes) async {
    if (job.cancelled) return;
    final clip = job.clip;
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    try {
      if (job.cancelled) return;
      final descriptor = ui.ImageDescriptor.raw(
        buffer,
        width: clip.px,
        height: clip.px,
        pixelFormat: ui.PixelFormat.bgra8888,
      );
      try {
        final codec = await descriptor.instantiateCodec();
        try {
          final frame = await codec.getNextFrame();
          if (job.cancelled || !identical(_clips[clip.key], job)) {
            frame.image.dispose();
            return;
          }
          clip._append(frame.image);
          if (!job.ready.isCompleted) job.ready.complete(clip);
          if (clip.ready.value == clip.frameCount) job.keep = true;
        } finally {
          codec.dispose();
        }
      } finally {
        descriptor.dispose();
      }
    } finally {
      buffer.dispose();
    }
  }

  void _finish(_Job job) {
    final clip = job.clip;
    final count = clip.ready.value;
    if (job.cancelled || count == 0) {
      if (identical(_clips[clip.key], job)) _clips.remove(clip.key);
      _budget.discard(job.id);
      clip._dispose();
    } else {
      clip.frameCount = count;
      _budget.setActive(job.id, clip._active > 0);
      if (clip._active == 0) _trimReleasedFrames();
    }
    if (!job.ready.isCompleted) job.ready.complete(null);
    job.finished.complete();
  }

  Future<String?> _fetchJson(String url) async {
    try {
      final file = await DefaultCacheManager().getSingleFile(url);
      if (await file.length() > 1024 * 1024) return null;
      return file.readAsString();
    } catch (error) {
      logger.w('rlottie fetch failed: $error');
      return null;
    }
  }
}

class _WorkerRenderException implements Exception {
  const _WorkerRenderException(this.message);

  final String message;

  @override
  String toString() => message;
}

import 'dart:async';
import 'dart:collection';
import 'dart:io';

import '../utils/media_cache.dart';

class VideoNotePreloader {
  static const int autoLoadMaxMs = 30000;
  static const int _maxConcurrent = 2;
  static const int _maxQueued = 8;

  static int _running = 0;
  static final Queue<_PreloadJob> _queue = Queue();

  static int get running => _running;
  static int get queued => _queue.length;

  static bool autoLoads(int? durationMs) =>
      durationMs != null && durationMs > 0 && durationMs <= autoLoadMaxMs;

  static Future<File?> load(
    String cacheName,
    Future<String?> Function() resolveUrl, {
    bool priority = false,
    Object? owner,
    void Function(double progress)? onProgress,
    bool Function()? cancelled,
  }) async {
    if (cancelled?.call() ?? false) return null;
    final job = _PreloadJob(
      cacheName,
      resolveUrl,
      onProgress,
      cancelled,
      owner,
    );
    if (_queue.length >= _maxQueued) {
      if (!priority) return null;
      final previous = _queue.where((job) => job.owner != null).firstOrNull;
      if (previous == null) return null;
      _queue.remove(previous);
      previous.result.complete(null);
    }
    if (priority) {
      _queue.addFirst(job);
    } else {
      _queue.addLast(job);
    }
    _pump();
    return job.result.future;
  }

  static void cancel(Object owner) {
    final cancelled = _queue.where((job) => job.owner == owner).toList();
    _queue.removeWhere((job) => job.owner == owner);
    for (final job in cancelled) {
      job.result.complete(null);
    }
  }

  static void _pump() {
    while (_running < _maxConcurrent && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      _running++;
      _run(job).whenComplete(() {
        _running--;
        _pump();
      });
    }
  }

  static Future<void> _run(_PreloadJob job) async {
    if (job.cancelled?.call() ?? false) {
      job.result.complete(null);
      return;
    }
    File? file;
    try {
      file = await MediaCache.existing(
        job.cacheName,
        category: MediaCategory.videoNotes,
      );
      final url = file == null && !(job.cancelled?.call() ?? false)
          ? await job.resolveUrl()
          : null;
      if (url != null && url.isNotEmpty && !(job.cancelled?.call() ?? false)) {
        file = await MediaCache.getOrDownload(
          job.cacheName,
          url,
          category: MediaCategory.videoNotes,
          onProgress: job.onProgress,
        );
      }
    } catch (_) {
      file = null;
    }
    if (!job.result.isCompleted) job.result.complete(file);
  }
}

class _PreloadJob {
  _PreloadJob(
    this.cacheName,
    this.resolveUrl,
    this.onProgress,
    this.cancelled,
    this.owner,
  );

  final Object? owner;
  final String cacheName;
  final Future<String?> Function() resolveUrl;
  final void Function(double progress)? onProgress;
  final bool Function()? cancelled;
  final Completer<File?> result = Completer<File?>();
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../cache/notifier_cache.dart';
import '../config/app_media_cache.dart';
import '../storage/app_instance.dart';
import 'media_cache_storage.dart';

export 'media_cache_storage.dart' show MediaCategory;

class MediaCache {
  static int get maxBytes => AppMediaCacheLimit.current.value;
  static const _frameLimit = 256 * 1024 * 1024;
  static Future<MediaCacheStorage>? _storage;
  static Future<void> _mutations = Future.value();
  static Timer? _timer;
  static Map<MediaCategory, int>? _sizes;
  static final Map<String, Future<File?>> _inFlight = {};
  static final Map<String, int> _readers = {};
  static final Set<String> _present = {};
  static final _presence = NotifierCache<String, bool>(256);
  static int get presenceCount => _presence.length;
  static final _removed = StreamController<String>.broadcast();
  static Stream<String> get removed => _removed.stream;

  @visibleForTesting
  static void resetForTesting() {
    _storage = null;
    _sizes = null;
    _timer?.cancel();
    _timer = null;
    _present.clear();
    _presence.removeIdle();
  }

  static Future<MediaCacheStorage> _open() async {
    try {
      final support = await getApplicationSupportDirectory();
      return await MediaCacheStorage.prepare(support.path, AppInstance.suffix);
    } catch (_) {
      _storage = null;
      rethrow;
    }
  }

  static Future<MediaCacheStorage> get _store => _storage ??= _open();

  static Future<T> _enqueue<T>(Future<T> Function() task) {
    final result = _mutations.then((_) => task());
    _mutations = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static void startMaintenance() {
    if (_timer != null) return;
    maintain().ignore();
    _timer = Timer.periodic(
      const Duration(days: 1),
      (_) => maintain().ignore(),
    );
  }

  static String _key(String name, MediaCategory? category) {
    final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
    final safe = cleaned.isEmpty || cleaned == '.' || cleaned == '..'
        ? 'file'
        : cleaned;
    return p.join((category ?? MediaCategory.forName(safe)).folder, safe);
  }

  static Future<File> fileFor(String name, {MediaCategory? category}) async {
    final storage = await _store;
    return File(p.join(storage.root, _key(name, category)));
  }

  static Future<List<File>> files() async {
    final scan = await (await _store).scan();
    return [for (final entry in scan.entries) File(entry.path)];
  }

  static VoidCallback retain(File file) {
    final path = file.path;
    _readers.update(path, (count) => count + 1, ifAbsent: () => 1);
    var released = false;
    return () {
      if (released) return;
      released = true;
      final remaining = _readers[path]! - 1;
      if (remaining == 0) {
        _readers.remove(path);
      } else {
        _readers[path] = remaining;
      }
    };
  }

  static Future<File?> existing(String name, {MediaCategory? category}) =>
      _lookup(name, category, touch: true);

  static Future<File?> _lookup(
    String name,
    MediaCategory? category, {
    required bool touch,
  }) async {
    final file = await fileFor(name, category: category);
    final release = retain(file);
    try {
      final stat = await file.stat();
      if (stat.type == FileSystemEntityType.file && stat.size > 0) {
        if (touch) await file.setLastModified(DateTime.now());
        _mark(file, true);
        return file;
      }
    } on FileSystemException {
      if (await file.exists()) {
        _mark(file, true);
        return file;
      }
    } finally {
      release();
    }
    _mark(file, false);
    return null;
  }

  static Future<File?> getOrDownload(
    String name,
    String url, {
    MediaCategory? category,
    void Function(double progress)? onProgress,
  }) async {
    final cached = await existing(name, category: category);
    if (cached != null) return cached;
    final file = await fileFor(name, category: category);
    final running = _inFlight[file.path];
    if (running != null) return running;
    final future = _download(file, url, onProgress);
    _inFlight[file.path] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(file.path);
    }
  }

  static Future<File?> _download(
    File file,
    String url,
    void Function(double progress)? onProgress,
  ) async {
    final part = File('${file.path}.part');
    final client = HttpClient();
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) return null;
      final total = response.contentLength;
      var received = 0;
      await response
          .map((chunk) {
            received += chunk.length;
            if (total > 0) onProgress?.call(received / total);
            return chunk;
          })
          .pipe(part.openWrite());
      if (received == 0) return null;
      await publish(part, file);
      return file;
    } catch (_) {
      return null;
    } finally {
      client.close();
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {}
    }
  }

  static Future<void> publish(File part, File file) => _enqueue(() async {
    final storage = await _store;
    final category = MediaCategory.values.singleWhere(
      (c) => storage.folder(c) == file.parent.path,
    );
    final previous = await file.stat();
    final size = await part.length();
    await part.rename(file.path);
    _mark(file, true);
    final sizes = _sizes;
    if (sizes != null) {
      sizes[category] =
          sizes[category]! +
          size -
          (previous.type == FileSystemEntityType.file ? previous.size : 0);
      if (!_overLimit(sizes)) return;
    }
    await _clean(keep: file.path);
  });

  static Future<Map<MediaCategory, int>> sizes({bool refresh = false}) =>
      _enqueue(() async {
        if (refresh || _sizes == null) {
          _sizes = (await (await _store).scan()).sizes;
        }
        return Map.unmodifiable(_sizes!);
      });

  static Future<int> currentSize() async => _total(await sizes());

  static int _total(Map<MediaCategory, int> sizes) =>
      sizes.values.fold(0, (sum, value) => sum + value);

  static bool _overLimit(Map<MediaCategory, int> sizes) =>
      (maxBytes > 0 && _total(sizes) > maxBytes) ||
      sizes[MediaCategory.stickersAnimations]! > _frameLimit;

  static Future<int> clear({Set<MediaCategory>? categories}) {
    final selected = categories?.toSet() ?? MediaCategory.values.toSet();
    return _enqueue(() => _clean(selected: selected));
  }

  static Future<int> maintain({DateTime? now}) =>
      _enqueue(() => _clean(now: now ?? DateTime.now()));

  static Future<int> enforceLimit() => _enqueue(() => _clean());

  static Future<int> _clean({
    Set<MediaCategory>? selected,
    DateTime? now,
    String? keep,
  }) async {
    final storage = await _store;
    final scan = await storage.scan(
      selected: selected,
      cutoffs: {
        if (now != null)
          for (final category in MediaCategory.values)
            if (category.group?.setting.current.value.days case final int days)
              category: now.subtract(Duration(days: days)),
      },
    );
    final sizes = _sizes = scan.sizes;
    var freed = 0;

    Future<void> remove(CacheEntry entry) async {
      final path = entry.path;
      if (path == keep ||
          _readers.containsKey(path) ||
          _inFlight.containsKey(path)) {
        return;
      }
      final file = File(path);
      try {
        final stat = await file.stat();
        if (stat.modified != entry.modified ||
            stat.size != entry.size ||
            _readers.containsKey(path) ||
            _inFlight.containsKey(path)) {
          return;
        }
        await file.delete();
        sizes[entry.category] = sizes[entry.category]! - entry.size;
        freed += entry.size;
        _mark(file, false);
        if (_removed.hasListener) _removed.add(path);
      } on FileSystemException {
        return;
      }
    }

    for (final entry in scan.expired) {
      await remove(entry);
    }
    if (selected == null && _overLimit(sizes)) {
      for (final entry in scan.entries) {
        if (!_overLimit(sizes)) break;
        if (entry.category == MediaCategory.stickersAnimations ||
            (maxBytes > 0 && _total(sizes) > maxBytes)) {
          await remove(entry);
        }
      }
    }
    return freed;
  }

  static ValueListenable<bool> presence(
    String name, {
    MediaCategory? category,
  }) {
    final key = _key(name, category);
    return _presence.obtain(key, () {
      final present = _present.contains(key);
      if (!present) {
        _lookup(name, category, touch: false).ignore();
      }
      return present;
    });
  }

  static void _mark(File file, bool present) {
    final key = p.join(p.basename(file.parent.path), p.basename(file.path));
    if (present) {
      _present.remove(key);
      _present.add(key);
      if (_present.length > 2048) _present.remove(_present.first);
    } else {
      _present.remove(key);
    }
    _presence[key]?.value = present;
  }
}

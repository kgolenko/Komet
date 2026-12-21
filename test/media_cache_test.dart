import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_media_cache.dart';
import 'package:komet/core/storage/app_instance.dart';
import 'package:komet/core/utils/media_cache.dart';
import 'package:komet/core/utils/media_cache_storage.dart'
    show MediaCacheStorage;
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;
}

void main() {
  late Directory support;
  late Directory root;
  final now = DateTime.utc(2025, 6, 1);

  setUp(() async {
    MediaCache.resetForTesting();
    SharedPreferences.setMockInitialValues({});
    await AppMediaCacheLimit.load();
    await MediaRetentionGroup.load();
    support = await Directory.systemTemp.createTemp('synthetic_media');
    root = Directory(p.join(support.path, 'media_cache${AppInstance.suffix}'));
    PathProviderPlatform.instance = _Paths(support.path);
  });

  tearDown(() => support.delete(recursive: true));

  Future<File> write(
    String name,
    int bytes, {
    int days = 0,
    MediaCategory? category,
  }) async {
    final file = await MediaCache.fileFor(name, category: category);
    await file.writeAsBytes(List.filled(bytes, 1));
    await file.setLastModified(now.subtract(Duration(days: days)));
    return file;
  }

  test(
    'attachment markers override extensions and unknowns stay separate',
    () async {
      for (final item in {
        'photo_sample.bin': MediaCategory.photos,
        'decrypted_sample.png': MediaCategory.photos,
        'sample.JPG': MediaCategory.photos,
        'video_sample.mp4': MediaCategory.videos,
        'videonote_sample.mp4': MediaCategory.videoNotes,
        '42.ogg': MediaCategory.voice,
        '42_clip.mp4': MediaCategory.files,
        'song.ogg': MediaCategory.files,
        'animation.krlf': MediaCategory.stickersAnimations,
        'sample.bin': MediaCategory.other,
      }.entries) {
        expect(MediaCategory.forName(item.key), item.value, reason: item.key);
      }
      final file = await write('../a.mp4', 2, category: MediaCategory.files);
      expect(file.parent.path, p.join(root.path, 'files'));
      expect(await MediaCache.existing('../a.mp4'), isNull);
      expect(
        (await MediaCache.existing(
          '../a.mp4',
          category: MediaCategory.files,
        ))?.path,
        file.path,
      );
    },
  );

  test(
    'a partial migration resumes without replacing files or following links',
    () async {
      final source = Directory(p.join(support.path, 'media_cache'));
      final photos = await Directory(
        p.join(source.path, 'photos'),
      ).create(recursive: true);
      final existing = await File(
        p.join(photos.path, 'saved.jpg'),
      ).writeAsBytes([1]);
      final duplicate = await File(
        p.join(source.path, 'saved.jpg'),
      ).writeAsBytes([2]);
      final flat = await File(
        p.join(source.path, 'videonote_sample.mp4'),
      ).writeAsBytes([3]);
      await flat.setLastModified(now);
      final part = await File(
        p.join(source.path, 'sample.part'),
      ).writeAsBytes([4]);
      final frameDir = await Directory(
        p.join(support.path, 'rlottie_frames'),
      ).create();
      await File(p.join(frameDir.path, 'sample.krlf')).writeAsBytes([5]);
      await File(p.join(source.path, 'unknown')).writeAsBytes([6]);
      if (!Platform.isWindows) {
        await Link(p.join(photos.path, 'link')).create(existing.path);
      }
      await MediaCacheStorage.prepare(support.path, '_second');
      expect(await flat.exists(), isTrue);
      for (var i = 0; i < 2; i++) {
        final storage = await MediaCacheStorage.prepare(support.path, '');
        expect((await storage.scan()).entries, hasLength(5));
        expect(await existing.readAsBytes(), [1]);
        expect(await duplicate.exists(), isFalse);
        expect(
          await File(p.join(photos.path, 'legacy_0_saved.jpg')).readAsBytes(),
          [2],
        );
        expect(await part.exists(), isTrue);
        expect(await flat.exists(), isFalse);
        final moved = File(
          p.join(source.path, 'video_notes', 'videonote_sample.mp4'),
        );
        expect((await moved.lastModified()).toUtc(), now);
        expect(
          await File(p.join(source.path, 'other', 'unknown')).readAsBytes(),
          [6],
        );
        expect(
          await File(
            p.join(source.path, 'stickers_animations', 'sample.krlf'),
          ).readAsBytes(),
          [5],
        );
      }
    },
  );

  test(
    'selection, sizes, active readers and user data are independent',
    () async {
      final photo = await write('sample.jpg', 5);
      final clip = await write('clip.mp4', 7);
      final part = await write(
        'clip.mp4.part',
        9,
        category: MediaCategory.videos,
      );
      final db = await File(
        p.join(support.path, 'synthetic.db'),
      ).writeAsBytes([1, 2]);
      final wall = await Directory(
        p.join(support.path, 'chat_wallpapers'),
      ).create();
      final image = await File(p.join(wall.path, 'image')).writeAsBytes([3]);
      final saved = await File(
        p.join(support.path, 'saved.jpg'),
      ).writeAsBytes([4]);
      expect(await MediaCacheStorage.appDataSize(db.path, [wall.path]), 3);
      final sizes = await MediaCache.sizes();
      expect(sizes[MediaCategory.photos], 5);
      expect(sizes[MediaCategory.videos], 7);
      expect(await MediaCache.currentSize(), 12);
      await MediaCache.existing('sample.jpg');
      final presence = MediaCache.presence('sample.jpg');
      expect(presence.value, isTrue);
      expect(await MediaCache.clear(categories: {MediaCategory.photos}), 5);
      expect(presence.value, isFalse);
      expect(await photo.exists(), isFalse);
      expect(await MediaCache.currentSize(), 7);
      final release = MediaCache.retain(clip);
      final second = MediaCache.retain(clip);
      release();
      expect(await MediaCache.clear(), 0);
      second();
      expect(await MediaCache.clear(), 7);
      for (final file in [part, db, image, saved]) {
        expect(await file.exists(), isTrue);
      }
    },
  );

  test('expiry respects each group, recent hits and playback', () async {
    await MediaRetentionGroup.photos.setting.save(MediaRetention.threeDays);
    await MediaRetentionGroup.voiceAndNotes.setting.save(MediaRetention.week);
    await MediaRetentionGroup.files.setting.save(MediaRetention.month);
    await write('expired.jpg', 1, days: 3);
    await write('videonote_clip.mp4', 2, days: 8);
    final active = await write('voice_a.ogg', 4, days: 8);
    final release = MediaCache.retain(active);
    await write('sample.pdf', 8, days: 29);
    await write('clip.mp4', 16, days: 45);
    await write('recent.jpg', 32, days: 9);
    await MediaCache.existing('recent.jpg');
    expect(await MediaCache.maintain(now: now), 3);
    expect(await MediaCache.currentSize(), 60);
    release();
    expect(
      await MediaCache.maintain(now: now.add(const Duration(days: 1))),
      12,
    );
    expect(await MediaCache.currentSize(), 48);
  });

  test('LRU is global, skips readers and applies to new writes', () async {
    final oldest = await write('old.jpg', 4, days: 9);
    final release = MediaCache.retain(oldest);
    final next = await write('next.mp4', 3, days: 6);
    await write('recent.pdf', 2, days: 1);
    AppMediaCacheLimit.current.value = 6;
    expect(await MediaCache.enforceLimit(), 3);
    expect(await next.exists(), isFalse);
    release();
    final target = await MediaCache.fileFor('new.jpg');
    final temp = await File('${target.path}.part').writeAsBytes([1, 2]);
    await MediaCache.publish(temp, target);
    expect(await oldest.exists(), isFalse);
    expect(await target.exists(), isTrue);
    expect(await MediaCache.currentSize(), 4);
  });

  test('retention and large limits persist with the instance suffix', () async {
    expect(
      MediaRetentionGroup.values.every(
        (g) => g.setting.current.value == MediaRetention.forever,
      ),
      isTrue,
    );
    const limit = 10 * 1024 * 1024 * 1024;
    await AppMediaCacheLimit.save(limit);
    await MediaRetentionGroup.videos.setting.save(MediaRetention.month);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('media_cache_limit_bytes${AppInstance.suffix}'), limit);
    expect(
      prefs.getString('media_cache_retention_videos${AppInstance.suffix}'),
      'month',
    );
    AppMediaCacheLimit.current.value = 0;
    MediaRetentionGroup.videos.setting.current.value = MediaRetention.forever;
    await MediaRetentionGroup.load();
    expect(await AppMediaCacheLimit.load(), limit);
    expect(
      MediaRetentionGroup.videos.setting.current.value,
      MediaRetention.month,
    );
    expect(
      MediaRetentionGroup.photos.setting.current.value,
      MediaRetention.forever,
    );
  });

  test('a cleared download is requested again and presence recovers', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var requests = 0;
    server.listen((request) {
      request.response.add([++requests]);
      request.response.close();
    });
    final url = 'http://127.0.0.1:${server.port}/media';
    const name = 'sample.jpg';
    final first = await MediaCache.getOrDownload(name, url);
    expect(await first?.readAsBytes(), [1]);
    final presence = MediaCache.presence(name);
    expect(presence.value, isTrue);
    await MediaCache.clear();
    expect(presence.value, isFalse);
    final next = await MediaCache.getOrDownload(name, url);
    expect(await next?.readAsBytes(), [2]);
    expect(presence.value, isTrue);
  });
}

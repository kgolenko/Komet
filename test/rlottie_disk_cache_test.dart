import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/media/rlottie/rlottie_disk_cache.dart';
import 'package:komet/core/utils/media_cache.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _FakePathProvider extends PathProviderPlatform
    with MockPlatformInterfaceMixin {
  _FakePathProvider(this.dir);
  final String dir;
  @override
  Future<String?> getApplicationSupportPath() async => dir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(MediaCache.resetForTesting);

  test('disk cache round-trips rendered frames', () async {
    final tmp = Directory.systemTemp.createTempSync('rlottie_cache_test');
    PathProviderPlatform.instance = _FakePathProvider(tmp.path);

    const px = 32;
    const frameCount = 5;
    final frames = List.generate(frameCount, (f) {
      final buf = Uint8List(px * px * 4);
      for (var i = 0; i < buf.length; i++) {
        buf[i] = (f * 37 + i) & 0xff;
      }
      return buf;
    });

    const url = 'https://example.com/anim.json';
    final writer = await RlottieDiskCache.instance.create(
      url: url,
      px: px,
      frameCount: frameCount,
      frameRate: 30,
      durationMs: 166,
    );

    for (final frame in frames) {
      await writer!.writeFrame(frame);
    }
    await writer!.close(complete: true);

    final loaded = await RlottieDiskCache.instance.open(url, px);
    expect(loaded, isNotNull);
    expect(loaded!.px, px);
    expect(loaded.frameCount, frameCount);
    expect(loaded.frameRate, 30);
    expect(loaded.durationMs, 166);
    for (var f = 0; f < frameCount; f++) {
      expect(
        await loaded.readFrame(f),
        orderedEquals(frames[f]),
        reason: 'frame $f bytes preserved',
      );
    }

    expect(
      await RlottieDiskCache.instance.open('https://other/x.json', px),
      isNull,
    );

    await loaded.close();
    await RlottieDiskCache.instance.clear();
    tmp.deleteSync(recursive: true);
  });

  test(
    'an aborted write does not remove a replacement for the same clip',
    () async {
      final tmp = Directory.systemTemp.createTempSync('rlottie_cache_test');
      PathProviderPlatform.instance = _FakePathProvider(tmp.path);
      addTearDown(() async {
        await RlottieDiskCache.instance.clear();
        tmp.deleteSync(recursive: true);
      });

      const url = 'https://example.test/restarted.json';
      Future<DiskClipWriter?> create() => RlottieDiskCache.instance.create(
        url: url,
        px: 2,
        frameCount: 1,
        frameRate: 1,
        durationMs: 1000,
      );

      final abandoned = (await create())!;
      final replacement = (await create())!;
      final frame = Uint8List.fromList(List.filled(16, 123));
      await replacement.writeFrame(frame);
      await abandoned.close(complete: false);
      await replacement.close(complete: true);

      final loaded = (await RlottieDiskCache.instance.open(url, 2))!;
      try {
        expect(await loaded.readFrame(0), orderedEquals(frame));
      } finally {
        await loaded.close();
      }
    },
  );
}

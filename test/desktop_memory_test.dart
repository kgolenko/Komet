import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/cache/desktop_memory.dart';
import 'package:komet/core/cache/notifier_cache.dart';
import 'package:komet/core/cache/request_cache.dart';
import 'package:komet/core/crypto/encrypted_photo_cache.dart';
import 'package:komet/core/crypto/message_decryption_cache.dart';
import 'package:komet/core/media/rlottie/rlottie_memory_budget.dart';
import 'package:komet/core/utils/wallpaper_pattern.dart';
import 'package:komet/frontend/widgets/komet_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'desktop image cache limits and LRU trim preserve live streams',
    () async {
      final cache = ImageCache();
      final mobile = cache.maximumSizeBytes;
      configureDesktopImages(cache, TargetPlatform.iOS);
      expect(cache.maximumSizeBytes, mobile);
      configureDesktopImages(cache, TargetPlatform.macOS);
      expect(cache.maximumSizeBytes, 48 << 20);
      expect(cache.maximumSize, 320);
      final image = await createTestImage(
        width: 1024,
        height: 1024,
        cache: false,
      );
      addTearDown(image.dispose);
      final listener = ImageStreamListener((info, _) => info.dispose());
      final streams = [
        for (var i = 0; i < 16; i++)
          cache.putIfAbsent(
            i,
            () => OneFrameImageStreamCompleter(
              Future.value(ImageInfo(image: image.clone())),
            ),
          )!..addListener(listener),
      ];
      await Future<void>.delayed(Duration.zero);
      expect(cache.currentSizeBytes, 48 << 20);
      trimChatImages(cache);
      expect(cache.currentSizeBytes, 16 << 20);
      expect(cache.maximumSizeBytes, 48 << 20);
      expect(cache.liveImageCount, 16);
      expect(cache.statusForKey(15).keepAlive, isTrue);
      for (final stream in streams) {
        stream.removeListener(listener);
      }
      cache.clear();
      expect(cache.liveImageCount, 0);
    },
  );

  testWidgets('macOS sends a capped Skia request only on budget changes', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final messenger = tester.binding.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(SystemChannels.skia, (call) async {
      calls.add(call);
      return true;
    });
    try {
      await MacGraphicsBudget.update(const Size(3200, 2000));
      await MacGraphicsBudget.update(const Size(3100, 2000));
      expect(calls.single.method, 'Skia.setResourceCacheMaxBytes');
      expect(calls.single.arguments, 96 << 20);
      expect(MacGraphicsBudget.accepted, isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(SystemChannels.skia, null);
    }
  });

  testWidgets('wallpaper uses a small repeating tile at screen density', (
    tester,
  ) async {
    for (final width in [600.0, 1200.0]) {
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 2),
          child: Builder(
            builder: (context) {
              expect(chatAvatarProvider(context, 'synthetic').maxWidth, 96);
              return SizedBox(
                width: width,
                child: const WallpaperPatternView(
                  motif: WallpaperPattern.orbit,
                  colors: [Colors.blue, Colors.white],
                  ink: Colors.black,
                  intensity: 0.5,
                  blur: 0.3,
                  scale: 1,
                ),
              );
            },
          ),
        ),
      );
      final paint = tester.widget<CustomPaint>(
        find.descendant(
          of: find.byType(WallpaperPatternView),
          matching: find.byType(CustomPaint),
        ),
      );
      expect(paint.isComplex, isFalse);
      expect(paint.willChange, isTrue);
      expect(find.byType(ImageFiltered), findsNothing);
    }
    await tester.pumpWidget(const SizedBox());
  });

  test('idle frame trim only disposes released clips', () {
    final budget = RlottieMemoryBudget(readyLimit: 64, workLimit: 16);
    final released = <int>[];
    for (var i = 0; i < 8; i++) {
      budget.reserveFrames(i, 8, () => released.add(i));
      if (i < 7) budget.setActive(i, false);
    }
    budget.trimIdle(16);
    expect(released, [0, 1, 2, 3, 4, 5]);
    expect(budget.readyBytes, 16);
    budget.trimIdle(0);
    expect(budget.readyBytes, 8);
    budget.setActive(7, false);
    budget.trimIdle(0);
    expect(budget.readyBytes, 0);
  });

  test(
    'idle notifier eviction preserves listeners and releases detached entries',
    () {
      final cache = NotifierCache<int, int>(1);
      void listener() {}
      final active = cache.obtain(1, () => 42)..addListener(listener);
      cache.obtain(2, () => 43);
      expect(cache[1], same(active));
      active.removeListener(listener);
      expect(cache[1], isNull);
      expect(cache.length, 1);
    },
  );

  test('seed and listen paths obey crypto cache limits and account reset', () {
    final text = MessageDecryptionCache.instance;
    final photo = EncryptedPhotoCache.instance;
    for (var i = 0; i < 1200; i++) {
      text.seed('synthetic-$i', 'synthetic');
      photo.listenableFor('synthetic-$i');
    }
    expect(text.size, 1000);
    expect(photo.size, 200);
    text.clear();
    photo.clear();
    expect(text.size, 0);
    expect(photo.size, 0);
  });

  test(
    'expired value revalidates once and a push wins over a delayed response',
    () async {
      final pending = Completer<int>();
      var calls = 0;
      final cache = RequestCache<int, int>(
        ttl: const Duration(minutes: 1),
        fetcher: (_) {
          calls++;
          return pending.future;
        },
      );
      cache.putValue(
        1,
        3,
        at: DateTime.now().subtract(const Duration(minutes: 2)),
      );
      expect(cache.peek(1), isNull);
      expect(await cache.get(1, staleWhileRevalidate: true), 3);
      final refresh = cache.get(1);
      expect(await cache.get(1, staleWhileRevalidate: true), 3);
      expect(calls, 1);
      cache.putValue(1, 7);
      pending.complete(5);
      expect(await refresh, 7);
      expect(await cache.get(1), 7);
      expect(calls, 1);
    },
  );

  test(
    'evicting a pending entry does not lose the result or duplicate a request',
    () async {
      final response = Completer<int>();
      var calls = 0;
      final cache = RequestCache<int, int>(
        capacity: 1,
        ttl: const Duration(seconds: 10),
        fetcher: (id) {
          calls++;
          return response.future;
        },
      );
      final first = cache.get(1);
      final second = cache.get(2);
      final again = cache.get(1);
      expect(calls, 2);
      response.complete(42);
      expect(await Future.wait([first, second, again]), [42, 42, 42]);
      expect(cache.length, 1);
    },
  );

  test('a successful stale refresh is reused until the next expiry', () async {
    final response = Completer<int>();
    var calls = 0;
    final cache = RequestCache<int, int>(
      ttl: const Duration(seconds: 10),
      fetcher: (id) {
        calls++;
        return response.future;
      },
    );
    cache.putValue(
      1,
      2,
      at: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    expect(await cache.get(1, staleWhileRevalidate: true), 2);
    final fresh = cache.get(1);
    response.complete(3);
    expect(await fresh, 3);
    expect(await cache.get(1), 3);
    expect(calls, 1);
  });

  test(
    'concurrent overlapping batches share work and do not cross sessions',
    () async {
      final requests = <List<int>>[];
      final response = Completer<Map<int, int>>();
      final cache = RequestCache<int, int>(
        ttl: const Duration(minutes: 1),
        fetcher: (_) => throw StateError('unexpected single request'),
      );
      Future<Map<int, int>> fetch(List<int> ids) {
        requests.add(ids);
        return response.future;
      }

      final first = cache.getMany([1, 2, 2], fetch);
      final second = cache.getMany([2, 3], fetch);
      final single = cache.get(2);
      expect(requests, [
        [1, 2],
        [3],
      ]);
      cache.clear();
      response.complete({1: 1, 2: 2, 3: 3});
      expect(await first, isEmpty);
      expect(await second, isEmpty);
      expect(await single, isNull);
      expect(cache.length, 0);
    },
  );
}

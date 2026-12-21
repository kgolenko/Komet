import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../media/rlottie/rlottie.dart';
import '../utils/tiled_svg.dart';
import 'message_session_cache.dart';

void configureDesktopImages(ImageCache cache, TargetPlatform platform) {
  if (kIsWeb ||
      !const {
        TargetPlatform.macOS,
        TargetPlatform.windows,
        TargetPlatform.linux,
      }.contains(platform)) {
    return;
  }
  cache
    ..maximumSize = 320
    ..maximumSizeBytes = 48 * 1024 * 1024;
}

void releaseIdleGraphics() {
  PaintingBinding.instance.imageCache.clear();
  RlottieEngine.instance.clearIdle();
  Lottie.cache.clear();
  TiledSvgPattern.clearCache();
  MessageSessionCache.clearAll(accountChanged: false);
}

void trimChatImages(ImageCache cache) {
  const target = 16 * 1024 * 1024;
  if (cache.currentSizeBytes <= target) return;
  final limit = cache.maximumSizeBytes;
  cache.maximumSizeBytes = target;
  cache.maximumSizeBytes = limit;
}

class MacGraphicsBudget {
  static const ceiling = 96 * 1024 * 1024;
  static int? _requested;
  static int? get requested => _requested;
  static bool? accepted;

  static Future<void> update(Size physicalSize) async {
    if (kIsWeb ||
        defaultTargetPlatform != TargetPlatform.macOS ||
        physicalSize.isEmpty ||
        !physicalSize.isFinite) {
      return;
    }
    final estimate = (physicalSize.width * physicalSize.height * 48).ceil();
    const step = 8 * 1024 * 1024;
    final bytes = (estimate ~/ step * step).clamp(step, ceiling);
    if ((_requested == null && estimate <= ceiling) || bytes == _requested) {
      return;
    }
    _requested = bytes;
    accepted = null;
    try {
      final ok = await SystemChannels.skia.invokeMethod<bool>(
        'Skia.setResourceCacheMaxBytes',
        bytes,
      );
      if (_requested == bytes) accepted = ok == true;
    } on MissingPluginException {
      accepted = false;
    } on PlatformException {
      accepted = false;
    }
  }
}

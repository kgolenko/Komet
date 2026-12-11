import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:super_clipboard/super_clipboard.dart';

Future<void> copyMediaImage({
  String? localPath,
  required Iterable<String?> urls,
  Future<Uint8List> Function(String url) loadUrl = _loadUrl,
  Future<void> Function(Uint8List png) writePng = _writePng,
}) async {
  final sources = <Future<Uint8List> Function()>[
    if (localPath != null && localPath.isNotEmpty) File(localPath).readAsBytes,
    for (final url in urls.nonNulls.where((url) => url.isNotEmpty).toSet())
      () async {
        final data = Uri.tryParse(url)?.data;
        return data == null ? loadUrl(url) : data.contentAsBytes();
      },
  ];
  for (var i = 0; i < sources.length; i++) {
    final Uint8List png;
    try {
      png = await _encodePng(await sources[i]());
    } catch (_) {
      if (i == sources.length - 1) rethrow;
      continue;
    }
    await writePng(png);
    return;
  }
  throw StateError('No image source');
}

Future<Uint8List> _loadUrl(String url) async {
  final file = await DefaultCacheManager().getSingleFile(url);
  return file.readAsBytes();
}

Future<Uint8List> _encodePng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    try {
      final png = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) throw StateError('Could not encode PNG');
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      frame.image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

Future<void> _writePng(Uint8List png) async {
  final clipboard = SystemClipboard.instance;
  if (clipboard == null) throw StateError('Clipboard unavailable');
  final item = DataWriterItem()..add(Formats.png(png));
  await clipboard.write([item]);
}

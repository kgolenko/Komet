import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:super_clipboard/super_clipboard.dart';

const _channel = MethodChannel('ru.komet.app/desktop_attachments');
const _maxBytes = 24 * 1024 * 1024;
const _maxPixels = 24000000;

Future<List<String>> readDesktopFilePaths(Iterable<DataReader> readers) async {
  final uris = await Future.wait(readers.map(_readFileUri));
  return [
    for (final uri in uris.nonNulls)
      if (uri.isScheme('file')) uri.toFilePath(),
  ];
}

Future<Uri?> _readFileUri(DataReader reader) {
  final result = Completer<Uri?>();
  final progress = reader.getValue(
    Formats.fileUri,
    result.complete,
    onError: result.completeError,
  );
  if (progress == null) result.complete(null);
  return result.future;
}

Future<ClipboardReader?> readDesktopClipboard() async =>
    SystemClipboard.instance?.read();

Future<Uint8List?> readDesktopImage(ClipboardReader? reader) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    final image = await _channel.invokeMethod<Uint8List>('readClipboardImage');
    if (image != null) return image;
  }
  if (reader == null || reader.canProvide(Formats.plainText)) return null;
  final formats = reader.getFormats(const [
    Formats.png,
    Formats.jpeg,
    Formats.bmp,
    Formats.webp,
    Formats.gif,
  ]).whereType<FileFormat>();
  if (formats.isEmpty) return null;
  final result = Completer<Uint8List>();
  final format = formats.first;
  final progress = reader.getFile(
    format,
    (file) async {
      try {
        if ((file.fileSize ?? 0) > _maxBytes) {
          throw PlatformException(code: 'image_too_large');
        }
        final bytes = await file.readAll();
        result.complete(await _asPng(bytes, format == Formats.png));
      } catch (error, stack) {
        result.completeError(error, stack);
      }
    },
    onError: result.completeError,
    synthesizeFilesFromURIs: false,
  );
  return progress == null ? null : result.future;
}

Future<Uint8List> _asPng(Uint8List bytes, bool png) async {
  if (bytes.length > _maxBytes) {
    throw PlatformException(code: 'image_too_large');
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    if (descriptor.width * descriptor.height > _maxPixels) {
      throw PlatformException(code: 'image_too_large');
    }
    if (png) return bytes;
    codec = await descriptor.instantiateCodec();
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw PlatformException(code: 'image_unreadable');
    if (data.lengthInBytes > _maxBytes) {
      throw PlatformException(code: 'image_too_large');
    }
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

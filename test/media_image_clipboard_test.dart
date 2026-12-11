import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:komet/core/media/media_image_clipboard.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final original = img.Image(width: 4, height: 3);
  final formats = {
    'PNG': img.encodePng(original),
    'JPEG': img.encodeJpg(original),
    'WebP': base64Decode(
      'UklGRh4AAABXRUJQVlA4TBEAAAAvA4AAAAdQn/41pv+BiOh/AAA=',
    ),
    'GIF': img.encodeGif(original),
  };

  for (final entry in formats.entries) {
    test('copies ${entry.key} as PNG at the original size', () async {
      Uint8List? written;
      await copyMediaImage(
        urls: ['data:image/fixture;base64,${base64Encode(entry.value)}'],
        writePng: (bytes) async => written = bytes,
      );

      final png = img.decodePng(written!);
      expect(png?.width, 4);
      expect(png?.height, 3);
    });
  }

  test('copies the first frame of an animated GIF', () async {
    final first = img.Image(width: 4, height: 3)
      ..clear(img.ColorRgb8(255, 0, 0));
    final second = img.Image(width: 4, height: 3)
      ..clear(img.ColorRgb8(0, 0, 255));
    first.addFrame(second);
    final gif = img.encodeGif(first);
    Uint8List? written;
    await copyMediaImage(
      urls: ['data:image/gif;base64,${base64Encode(gif)}'],
      writePng: (bytes) async => written = bytes,
    );
    final pixel = img.decodePng(written!)!.getPixel(0, 0);
    expect(pixel.r, greaterThan(pixel.b));
  });

  test('prefers the full local file over the remote source', () async {
    final temp = Directory.systemTemp.createTempSync('komet-clipboard-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final local = File('${temp.path}/original.jpg')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 32, height: 16)));
    Uint8List? written;
    await copyMediaImage(
      localPath: local.path,
      urls: const ['https://example.invalid/image'],
      loadUrl: (_) async => fail('The local original is available'),
      writePng: (bytes) async => written = bytes,
    );

    expect(img.decodePng(written!)?.width, 32);
  });

  test('loads the full remote image when the local file disappeared', () async {
    final temp = Directory.systemTemp.createTempSync('komet-clipboard-');
    addTearDown(() => temp.deleteSync(recursive: true));
    const url = 'https://example.invalid/image';
    Uint8List? written;
    await copyMediaImage(
      localPath: '${temp.path}/missing.png',
      urls: const [url],
      loadUrl: (requested) async {
        expect(requested, url);
        return formats['PNG']!;
      },
      writePng: (bytes) async => written = bytes,
    );

    expect(img.decodePng(written!)?.height, 3);
  });

  test(
    'falls back to an embedded poster when the remote poster is invalid',
    () async {
      Uint8List? written;
      await copyMediaImage(
        urls: [
          'https://example.invalid/stale-poster',
          'data:image/webp;base64,${base64Encode(formats['WebP']!)}',
        ],
        loadUrl: (_) async => Uint8List.fromList([0, 1, 2]),
        writePng: (bytes) async => written = bytes,
      );

      expect(img.decodePng(written!)?.width, 4);
    },
  );

  test('cannot write an image when the source is unavailable', () async {
    await expectLater(
      copyMediaImage(
        urls: const ['https://example.invalid/missing'],
        loadUrl: (_) async => throw const FileSystemException(),
        writePng: (_) async => fail('No valid image to write'),
      ),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('propagates clipboard write failures', () async {
    final error = StateError('Clipboard unavailable');
    await expectLater(
      copyMediaImage(
        urls: [
          'data:image/png;base64,${base64Encode(formats['PNG']!)}',
          'https://example.invalid/unused-fallback',
        ],
        loadUrl: (_) async => fail('Writing must not retry with another image'),
        writePng: (_) async => throw error,
      ),
      throwsA(same(error)),
    );
  });
}

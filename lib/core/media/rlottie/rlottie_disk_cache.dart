import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../utils/logger.dart';
import '../../utils/media_cache.dart';

class DiskClip {
  DiskClip({
    required RandomAccessFile file,
    required this.release,
    required this.px,
    required this.frameCount,
    required this.frameRate,
    required this.durationMs,
  }) : _file = file;

  final RandomAccessFile _file;
  final void Function() release;
  final int px;
  final int frameCount;
  final double frameRate;
  final int durationMs;

  Future<Uint8List> readFrame(int index) async {
    final frameBytes = px * px * 4;
    await _file.setPosition(RlottieDiskCache._headerBytes + index * frameBytes);
    final frame = await _file.read(frameBytes);
    if (frame.length != frameBytes) throw const FormatException();
    return frame;
  }

  Future<void> close() => _file.close().whenComplete(release);
}

class DiskClipWriter {
  DiskClipWriter(this._file, this._temp, this._destination);

  final RandomAccessFile _file;
  final File _temp;
  final File _destination;

  Future<void> writeFrame(Uint8List frame) => _file.writeFrom(frame);

  Future<void> close({required bool complete}) async {
    try {
      await _file.close();
      if (complete) {
        await MediaCache.publish(_temp, _destination);
      }
    } finally {
      if (await _temp.exists()) await _temp.delete();
    }
  }
}

class RlottieDiskCache {
  RlottieDiskCache._();
  static final RlottieDiskCache instance = RlottieDiskCache._();

  static const _magic = 0x4b524c46;
  static const _version = 3;
  static const _headerBytes = 28;
  int _temporaryId = 0;

  Future<File> _file(String url, int px) {
    final digest = sha1.convert(url.codeUnits).toString().substring(0, 20);
    return MediaCache.fileFor(
      '${digest}_$px.krlf',
      category: MediaCategory.stickersAnimations,
    );
  }

  Future<DiskClip?> open(String url, int px) async {
    RandomAccessFile? handle;
    void Function()? release;
    try {
      final file = await _file(url, px);
      if (!await file.exists()) return null;
      release = MediaCache.retain(file);
      handle = await file.open();
      final bytes = await handle.read(_headerBytes);
      if (bytes.length != _headerBytes) return null;
      final header = ByteData.sublistView(bytes);
      if (header.getUint32(0) != _magic ||
          header.getUint8(4) != _version ||
          header.getUint32(8) != px) {
        return null;
      }
      final frameCount = header.getUint32(12);
      final durationMs = header.getUint32(24);
      final frameRate = header.getFloat64(16);
      if (frameCount == 0 ||
          durationMs == 0 ||
          !frameRate.isFinite ||
          frameRate <= 0 ||
          await handle.length() != _headerBytes + frameCount * px * px * 4) {
        return null;
      }
      await file.setLastModified(DateTime.now());
      final clip = DiskClip(
        file: handle,
        release: release,
        px: px,
        frameCount: frameCount,
        frameRate: frameRate,
        durationMs: durationMs,
      );
      handle = null;
      release = null;
      return clip;
    } catch (e) {
      logger.w('RlottieDiskCache.open failed: $e');
      return null;
    } finally {
      release?.call();
      await handle?.close();
    }
  }

  Future<DiskClipWriter?> create({
    required String url,
    required int px,
    required int frameCount,
    required double frameRate,
    required int durationMs,
  }) async {
    RandomAccessFile? handle;
    File? temp;
    try {
      final file = await _file(url, px);
      temp = File('${file.path}.$pid.${_temporaryId++}.tmp');
      handle = await temp.open(mode: FileMode.write);
      final header = ByteData(_headerBytes)
        ..setUint32(0, _magic)
        ..setUint8(4, _version)
        ..setUint32(8, px)
        ..setUint32(12, frameCount)
        ..setFloat64(16, frameRate)
        ..setUint32(24, durationMs);
      await handle.writeFrom(header.buffer.asUint8List());
      return DiskClipWriter(handle, temp, file);
    } catch (e) {
      await handle?.close();
      if (temp != null && await temp.exists()) await temp.delete();
      logger.w('RlottieDiskCache.create failed: $e');
      return null;
    }
  }

  Future<void> clear() async {
    await MediaCache.clear(categories: {MediaCategory.stickersAnimations});
  }
}

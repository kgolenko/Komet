import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../../utils/logger.dart';

class DiskClip {
  DiskClip({
    required RandomAccessFile file,
    required this.px,
    required this.frameCount,
    required this.frameRate,
    required this.durationMs,
  }) : _file = file;

  final RandomAccessFile _file;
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

  Future<void> close() => _file.close();
}

class DiskClipWriter {
  DiskClipWriter(this._file, this._temp, this._destination, this._evict);

  final RandomAccessFile _file;
  final File _temp;
  final File _destination;
  final Future<void> Function() _evict;

  Future<void> writeFrame(Uint8List frame) => _file.writeFrom(frame);

  Future<void> close({required bool complete}) async {
    try {
      await _file.close();
      if (complete) {
        await _temp.rename(_destination.path);
        await _evict();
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
  static const _maxBytes = 256 * 1024 * 1024;

  Future<Directory>? _dirFuture;
  int _temporaryId = 0;

  Future<Directory> _directory() {
    return _dirFuture ??= () async {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/rlottie_frames');
      await dir.create(recursive: true);
      return dir;
    }();
  }

  Future<File> _file(String url, int px) async {
    final dir = await _directory();
    final digest = sha1.convert(url.codeUnits).toString().substring(0, 20);
    return File('${dir.path}/${digest}_$px.krlf');
  }

  Future<DiskClip?> open(String url, int px) async {
    RandomAccessFile? handle;
    try {
      final file = await _file(url, px);
      if (!await file.exists()) return null;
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
        px: px,
        frameCount: frameCount,
        frameRate: frameRate,
        durationMs: durationMs,
      );
      handle = null;
      return clip;
    } catch (e) {
      logger.w('RlottieDiskCache.open failed: $e');
      return null;
    } finally {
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
      return DiskClipWriter(handle, temp, file, _evict);
    } catch (e) {
      await handle?.close();
      if (temp != null && await temp.exists()) await temp.delete();
      logger.w('RlottieDiskCache.create failed: $e');
      return null;
    }
  }

  Future<void> _evict() async {
    try {
      final dir = await _directory();
      var total = 0;
      final stats = <(File, FileStat)>[];
      await for (final entity in dir.list()) {
        if (entity is! File || !entity.path.endsWith('.krlf')) continue;
        final stat = await entity.stat();
        total += stat.size;
        stats.add((entity, stat));
      }
      stats.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
      for (final (file, stat) in stats) {
        if (total <= _maxBytes) break;
        if (await file.exists()) await file.delete();
        total -= stat.size;
      }
    } catch (e) {
      logger.w('RlottieDiskCache.evict failed: $e');
    }
  }

  Future<void> clear() async {
    try {
      final dir = await _directory();
      if (await dir.exists()) await dir.delete(recursive: true);
    } finally {
      _dirFuture = null;
    }
  }
}

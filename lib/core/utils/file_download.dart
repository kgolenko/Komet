import 'dart:io';

import 'package:open_filex/open_filex.dart';

import 'download_history.dart';
import 'media_cache.dart';

enum FileDownloadResult {
  opened,
  revealed,
  downloadFailed,
  openFailed,
  revealFailed,
}

Future<bool> revealFile(String path) async {
  try {
    final file = File(path).absolute;
    if (!await file.exists()) return false;
    if (Platform.isWindows) {
      await Process.start('explorer.exe', [
        '/select,',
        file.path,
      ], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isMacOS) {
      return (await Process.run('open', ['-R', file.path])).exitCode == 0;
    }
    if (Platform.isLinux) {
      return (await Process.run('xdg-open', [file.parent.path])).exitCode == 0;
    }
  } catch (_) {}
  return false;
}

Future<FileDownloadResult> openDownloadedFile(
  String path, {
  Future<OpenResult> Function(String) open = OpenFilex.open,
  Future<bool> Function(String) reveal = revealFile,
  bool? desktop,
}) async {
  try {
    final opened = await open(path);
    if (opened.type == ResultType.done) return FileDownloadResult.opened;
  } catch (_) {}
  if (desktop ?? (Platform.isMacOS || Platform.isLinux || Platform.isWindows)) {
    if (await reveal(path)) return FileDownloadResult.revealed;
  }
  return FileDownloadResult.openFailed;
}

Future<FileDownloadResult> openCachedFile(
  String cacheName,
  Future<String?> Function() resolveUrl, {
  void Function(double progress)? onProgress,
  void Function()? onReady,
  DownloadMetadata? download,
  bool revealOnly = false,
}) async {
  File? file;
  try {
    if (revealOnly) {
      try {
        await DownloadHistory.load();
        final record = DownloadHistory.find(cacheName);
        if (record != null) file = await DownloadHistory.fileFor(record);
      } catch (_) {}
    }
    file ??= await MediaCache.existing(
      cacheName,
      category: MediaCategory.files,
    );
    if (file == null) {
      final url = await resolveUrl();
      if (url == null || url.isEmpty) return FileDownloadResult.downloadFailed;
      file = await MediaCache.getOrDownload(
        cacheName,
        url,
        category: MediaCategory.files,
        onProgress: onProgress,
      );
      if (file == null) return FileDownloadResult.downloadFailed;
    }
  } catch (_) {
    return FileDownloadResult.downloadFailed;
  } finally {
    onReady?.call();
  }

  if (download != null) {
    try {
      await DownloadHistory.record(download, file);
    } catch (_) {}
  }
  if (revealOnly) {
    return await revealFile(file.path)
        ? FileDownloadResult.revealed
        : FileDownloadResult.revealFailed;
  }
  return openDownloadedFile(file.path);
}

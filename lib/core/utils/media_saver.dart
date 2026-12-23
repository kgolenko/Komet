import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';

import 'download_history.dart';
import 'media_cache.dart';
import 'save_file_as.dart';

export 'save_file_as.dart' show MediaSaveResult, MediaSaveStatus;

enum SaveMediaKind { image, video, file }

Future<MediaSaveResult> saveImageFromUrl(String url) => saveMediaFile(
  cacheName: 'avatar_${url.hashCode & 0x7fffffff}.jpg',
  resolveUrl: () async => url,
  saveName: 'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
  kind: SaveMediaKind.image,
);

Future<MediaSaveResult> saveMediaFile({
  required String cacheName,
  required Future<String?> Function() resolveUrl,
  required String saveName,
  required SaveMediaKind kind,
  DownloadMetadata? download,
  bool saveAs = false,
  String? dialogTitle,
  Future<File?> Function(File)? prepare,
}) async {
  File? file;
  try {
    final category = switch (kind) {
      SaveMediaKind.image => MediaCategory.photos,
      SaveMediaKind.video =>
        cacheName.startsWith('videonote_')
            ? MediaCategory.videoNotes
            : MediaCategory.videos,
      SaveMediaKind.file => MediaCategory.forName(cacheName),
    };
    file = await MediaCache.existing(cacheName, category: category);
    if (file == null) {
      final url = await resolveUrl();
      if (url != null && url.isNotEmpty) {
        file = await MediaCache.getOrDownload(
          cacheName,
          url,
          category: category,
        );
      }
    }
  } catch (_) {
    return MediaSaveResult.downloadFailed;
  }
  if (file == null) {
    return MediaSaveResult.downloadFailed;
  }
  if (prepare != null) {
    file = await prepare(file);
    if (file == null) return MediaSaveResult.cancelled;
  }
  return saveLocalMedia(
    file,
    saveName: saveName,
    kind: kind,
    download: download,
    saveAs: saveAs,
    dialogTitle: dialogTitle,
  );
}

Future<MediaSaveResult> saveLocalMedia(
  File file, {
  required String saveName,
  required SaveMediaKind kind,
  DownloadMetadata? download,
  bool saveAs = false,
  String? dialogTitle,
}) async {
  final release = MediaCache.retain(file);
  try {
    final result = saveAs
        ? await saveFileAs(
            source: file,
            fileName: saveName,
            dialogTitle: dialogTitle,
          )
        : await _persist(
            file,
            saveName: saveName,
            kind: kind,
            dialogTitle: dialogTitle,
          );
    if (result.ok && download != null) {
      try {
        await DownloadHistory.record(
          download,
          file,
          savedPath: _desktop ? result.location : null,
        );
      } catch (_) {}
    }
    return result;
  } catch (_) {
    return MediaSaveResult.saveFailed;
  } finally {
    release();
  }
}

bool get _desktop => Platform.isMacOS || Platform.isWindows || Platform.isLinux;

Future<MediaSaveResult> _persist(
  File file, {
  required String saveName,
  required SaveMediaKind kind,
  String? dialogTitle,
}) async {
  if (_desktop) {
    return DownloadDestination.platform.saveDesktop(
      file,
      saveName,
      dialogTitle: dialogTitle,
    );
  }
  final toGallery = kind == SaveMediaKind.image || kind == SaveMediaKind.video;
  if ((Platform.isAndroid || Platform.isIOS) && toGallery) {
    final state = await PhotoManager.requestPermissionExtend();
    if (!state.isAuth && !state.hasAccess) {
      return MediaSaveResult.saveFailed;
    }
    if (kind == SaveMediaKind.video) {
      await PhotoManager.editor.saveVideo(file, title: saveName);
    } else {
      final bytes = await file.readAsBytes();
      await PhotoManager.editor.saveImage(bytes, filename: saveName);
    }
    return MediaSaveResult.gallery;
  }

  final dir = await systemDownloadDirectory();
  final target = await file.copy(p.join(dir.path, safeDownloadName(saveName)));
  return MediaSaveResult.saved(target.path);
}

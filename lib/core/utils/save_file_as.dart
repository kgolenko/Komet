import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/desktop_downloads.dart';

enum MediaSaveStatus { saved, gallery, cancelled, downloadFailed, saveFailed }

class MediaSaveResult {
  final MediaSaveStatus status;
  final String? location;
  final bool usedFallback;

  const MediaSaveResult._(
    this.status, {
    this.location,
    this.usedFallback = false,
  });

  const MediaSaveResult.saved(String path, {bool usedFallback = false})
    : this._(MediaSaveStatus.saved, location: path, usedFallback: usedFallback);

  static const gallery = MediaSaveResult._(MediaSaveStatus.gallery);
  static const cancelled = MediaSaveResult._(MediaSaveStatus.cancelled);
  static const downloadFailed = MediaSaveResult._(
    MediaSaveStatus.downloadFailed,
  );
  static const saveFailed = MediaSaveResult._(MediaSaveStatus.saveFailed);

  bool get ok =>
      status == MediaSaveStatus.saved || status == MediaSaveStatus.gallery;
}

Future<Directory> systemDownloadDirectory() async {
  try {
    final downloads = await getDownloadsDirectory();
    if (downloads != null) return downloads;
  } catch (_) {}
  return getApplicationDocumentsDirectory();
}

String safeDownloadName(String name) {
  final leaf = p.basename(name.replaceAll('\\', '/')).trim();
  if (leaf.isEmpty || leaf == '.' || leaf == '..') return 'file';
  return leaf.replaceAll(RegExp(r'[\x00-\x1f<>:"/\\|?*]'), '_');
}

class DownloadDestination {
  final Future<Directory> Function() systemDirectory;
  final Future<String?> Function(String name, String? title) saveDialog;
  final Future<String?> Function(String title) directoryDialog;

  const DownloadDestination({
    required this.systemDirectory,
    required this.saveDialog,
    required this.directoryDialog,
  });

  static final platform = DownloadDestination(
    systemDirectory: systemDownloadDirectory,
    saveDialog: (name, title) =>
        FilePicker.platform.saveFile(fileName: name, dialogTitle: title),
    directoryDialog: (title) =>
        FilePicker.platform.getDirectoryPath(dialogTitle: title),
  );

  Future<Directory> defaultDirectory() async =>
      Directory(p.join((await systemDirectory()).path, 'Komet'));

  Future<MediaSaveResult> save({
    required File source,
    required String fileName,
    required String directory,
    required bool ask,
    String? dialogTitle,
  }) async {
    final name = safeDownloadName(fileName);
    try {
      if (ask) {
        final path = await saveDialog(name, dialogTitle);
        if (path == null || path.isEmpty) {
          return MediaSaveResult.cancelled;
        }
        if (!await File(path).exists() ||
            !await FileSystemEntity.identical(source.path, path)) {
          await source.copy(path);
        }
        return MediaSaveResult.saved(path);
      }

      if (directory.isNotEmpty && p.isAbsolute(directory)) {
        try {
          final file = await _copyUnique(source, directory, name);
          return MediaSaveResult.saved(file.path);
        } on FileSystemException {
          if (!await source.exists()) rethrow;
        }
      }
      final folder = await defaultDirectory();
      await folder.create(recursive: true);
      final file = await _copyUnique(source, folder.path, name);
      return MediaSaveResult.saved(
        file.path,
        usedFallback: directory.isNotEmpty,
      );
    } catch (_) {
      return MediaSaveResult.saveFailed;
    }
  }

  Future<MediaSaveResult> saveDesktop(
    File source,
    String fileName, {
    bool saveAs = false,
    String? dialogTitle,
  }) => save(
    source: source,
    fileName: fileName,
    directory: DesktopDownloads.directory.current.value,
    ask: saveAs || DesktopDownloads.askEachTime.current.value,
    dialogTitle: dialogTitle,
  );
}

Future<File> _copyUnique(
  File source,
  String directory,
  String name, {
  int firstSuffix = 1,
}) async {
  final extension = p.extension(name);
  final stem = p.basenameWithoutExtension(name);
  for (var index = 0; ; index++) {
    final leaf = index == 0
        ? name
        : '$stem (${firstSuffix + index - 1})$extension';
    final target = File(p.join(directory, leaf));
    try {
      await target.create(exclusive: true);
    } on PathExistsException {
      continue;
    }
    try {
      return await source.copy(target.path);
    } catch (_) {
      if (await target.exists()) await target.delete();
      rethrow;
    }
  }
}

Future<MediaSaveResult> saveFileAs({
  required File source,
  required String fileName,
  String? dialogTitle,
}) async {
  if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
    return DownloadDestination.platform.saveDesktop(
      source,
      fileName,
      saveAs: true,
      dialogTitle: dialogTitle,
    );
  }
  try {
    final directory = await FilePicker.platform.getDirectoryPath(
      dialogTitle: dialogTitle,
    );
    if (directory == null) {
      return MediaSaveResult.cancelled;
    }
    final file = await _copyUnique(
      source,
      directory,
      safeDownloadName(fileName),
      firstSuffix: 2,
    );
    return MediaSaveResult.saved(file.path);
  } catch (_) {
    return MediaSaveResult.saveFailed;
  }
}

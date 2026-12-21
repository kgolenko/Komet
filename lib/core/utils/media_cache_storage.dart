import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../config/app_media_cache.dart';
import '../storage/app_database.dart';

enum MediaCategory {
  photos('photos', MediaRetentionGroup.photos),
  videos('videos', MediaRetentionGroup.videos),
  videoNotes('video_notes', MediaRetentionGroup.voiceAndNotes),
  voice('voice', MediaRetentionGroup.voiceAndNotes),
  files('files', MediaRetentionGroup.files),
  stickersAnimations('stickers_animations'),
  other('other');

  const MediaCategory(this.folder, [this.group]);
  final String folder;
  final MediaRetentionGroup? group;

  static MediaCategory forName(String name) {
    final lower = name.toLowerCase();
    if (lower.startsWith('videonote_') || lower.startsWith('video_note_')) {
      return videoNotes;
    }
    if (lower.startsWith('voice_') || RegExp(r'^-?\d+\.ogg$').hasMatch(lower)) {
      return voice;
    }
    if (lower.startsWith('photo_') ||
        lower.startsWith('avatar_') ||
        lower.startsWith('decrypted_') ||
        lower.startsWith('download_thumb_')) {
      return photos;
    }
    if (lower.startsWith('video_')) return videos;
    if (lower.startsWith('sticker_')) return stickersAnimations;
    if (RegExp(r'^(?:-?\d+|file|webapp)_').hasMatch(lower)) return files;
    return switch (p.extension(lower)) {
      '.jpg' ||
      '.jpeg' ||
      '.png' ||
      '.bmp' ||
      '.webp' ||
      '.heic' ||
      '.avif' => photos,
      '.mov' || '.mp4' || '.mkv' || '.m4v' || '.avi' || '.webm' => videos,
      '.gif' || '.krlf' || '.tgs' || '.lottie' => stickersAnimations,
      '.mp3' ||
      '.wav' ||
      '.flac' ||
      '.m4a' ||
      '.ogg' ||
      '.opus' ||
      '.aac' ||
      '.pdf' ||
      '.doc' ||
      '.docx' ||
      '.xls' ||
      '.xlsx' ||
      '.ppt' ||
      '.pptx' ||
      '.txt' ||
      '.zip' ||
      '.rar' ||
      '.7z' ||
      '.csv' => files,
      _ => other,
    };
  }
}

typedef CacheEntry = ({
  String path,
  MediaCategory category,
  int size,
  DateTime modified,
});

typedef CacheScan = ({
  List<CacheEntry> entries,
  List<CacheEntry> expired,
  Map<MediaCategory, int> sizes,
});

class MediaCacheStorage {
  MediaCacheStorage(this.root);

  final String root;

  static Future<MediaCacheStorage> prepare(String support, String suffix) =>
      Isolate.run(() {
        final storage = MediaCacheStorage(
          p.join(support, 'media_cache$suffix'),
        );
        for (final path in [
          storage.root,
          for (final category in MediaCategory.values) storage.folder(category),
        ]) {
          Directory(path).createSync(recursive: true);
          if (FileSystemEntity.typeSync(path, followLinks: false) !=
              FileSystemEntityType.directory) {
            throw FileSystemException('Invalid cache directory', path);
          }
        }
        storage._migrate(storage.root);
        if (suffix.isEmpty) {
          storage._migrate(p.join(support, 'rlottie_frames'), frames: true);
        }
        return storage;
      });

  String folder(MediaCategory category) => p.join(root, category.folder);

  static Iterable<File> _files(String path) sync* {
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    for (final entity in Directory(path).listSync(followLinks: false)) {
      if (entity is File &&
          !entity.path.endsWith('.part') &&
          !entity.path.endsWith('.tmp')) {
        yield entity;
      }
    }
  }

  void _migrate(String source, {bool frames = false}) {
    for (final file in _files(source)) {
      final name = p.basename(file.path);
      if (frames && !name.endsWith('.krlf')) continue;
      final category = frames
          ? MediaCategory.stickersAnimations
          : MediaCategory.forName(name);
      var target = p.join(folder(category), name);
      try {
        var index = 0;
        while (FileSystemEntity.typeSync(target, followLinks: false) !=
            FileSystemEntityType.notFound) {
          target = p.join(folder(category), 'legacy_${index++}_$name');
        }
        file.renameSync(target);
      } on FileSystemException {
        continue;
      }
    }
  }

  Future<CacheScan> scan({
    Map<MediaCategory, DateTime> cutoffs = const {},
    Set<MediaCategory>? selected,
  }) => Isolate.run(() {
    final entries = <CacheEntry>[];
    final expired = <CacheEntry>[];
    final sizes = {for (final category in MediaCategory.values) category: 0};
    for (final category in MediaCategory.values) {
      final cutoff = cutoffs[category];
      for (final file in _files(folder(category))) {
        final stat = file.statSync();
        if (stat.type != FileSystemEntityType.file) continue;
        sizes[category] = sizes[category]! + stat.size;
        final remove =
            selected?.contains(category) ??
            (cutoff != null && !stat.modified.isAfter(cutoff));
        if (!remove && selected != null) continue;
        (remove ? expired : entries).add((
          path: file.path,
          category: category,
          size: stat.size,
          modified: stat.modified,
        ));
      }
    }
    entries.sort((a, b) => a.modified.compareTo(b.modified));
    return (entries: entries, expired: expired, sizes: sizes);
  });

  static Future<int> currentAppDataSize() async {
    final support = await getApplicationSupportDirectory();
    final documents = await getApplicationDocumentsDirectory();
    return appDataSize(await AppDatabase.databasePath(), [
      p.join(support.path, 'custom_fonts'),
      p.join(support.path, 'debug_sessions'),
      p.join(documents.path, 'chat_wallpapers'),
    ]);
  }

  static Future<int> appDataSize(String database, List<String> directories) =>
      Isolate.run(() {
        var bytes = 0;
        for (final file in [
          for (final suffix in ['', '-wal', '-shm', '-journal'])
            File('$database$suffix'),
          for (final directory in directories) ..._files(directory),
        ]) {
          final stat = file.statSync();
          if (stat.type == FileSystemEntityType.file) bytes += stat.size;
        }
        return bytes;
      });
}

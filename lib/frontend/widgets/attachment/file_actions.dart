import 'dart:io';

import 'package:flutter/widgets.dart';

import '../../../backend/modules/messages.dart' show CachedMessage;
import '../../../core/crypto/chat_crypto_service.dart';
import '../../../core/crypto/encrypted_photo_cache.dart';
import '../../../core/utils/download_history.dart';
import '../../../core/utils/download_progress.dart';
import '../../../core/utils/file_download.dart';
import '../../../core/utils/media_saver.dart';
import '../../../l10n/app_localizations.dart';
import '../../../main.dart' show messagesModule;
import '../../../models/attachment.dart';
import '../custom_notification.dart';
import '../download_notifications.dart';

enum MessageFileAction { save, saveAs, reveal }

class MessageFileActions {
  final CachedMessage message;
  final FileAttachment file;
  final String sourceName;

  const MessageFileActions(this.message, this.file, this.sourceName);

  String get name => file.name ?? 'File';
  String get cacheName => '${file.fileId}_$name';
  bool get isImage => name.toLowerCase().endsWith('.png');

  DownloadMetadata get metadata => DownloadMetadata(
    cacheName: cacheName,
    name: name,
    kind: downloadKindForName(name),
    sourceName: sourceName,
    thumbnailUrl:
        file.preview?.baseUrl ?? file.preview?.previewData ?? file.previewData,
    expectedSize: file.size ?? 0,
    chatId: message.chatId,
    messageId: message.id,
    messageTime: message.time,
  );

  Future<String?> resolveUrl() {
    final id = file.fileId;
    if (id == null) return Future.value(null);
    return messagesModule.getFileUrl(
      messageId: message.id,
      chatId: message.chatId,
      fileId: id,
    );
  }

  Future<void> open(BuildContext context, {bool revealOnly = false}) async {
    if (file.fileId == null) {
      notifyFileOpen(context, FileDownloadResult.downloadFailed);
      return;
    }
    if (MediaDownloadProgress.notifier(cacheName).value != null) return;
    MediaDownloadProgress.set(cacheName, 0);
    final result = await openCachedFile(
      cacheName,
      resolveUrl,
      onProgress: (progress) => MediaDownloadProgress.set(cacheName, progress),
      onReady: () => MediaDownloadProgress.set(cacheName, null),
      download: metadata,
      revealOnly: revealOnly,
    );
    if (context.mounted) notifyFileOpen(context, result);
  }

  Future<File?> decryptedImage(BuildContext context, File plain) async {
    if (!isImage ||
        !ChatCryptoService.instance.isEnabled(
          message.accountId,
          message.chatId,
        )) {
      return plain;
    }
    final view = await EncryptedPhotoCache.instance.resolve(
      accountId: message.accountId,
      chatId: message.chatId,
      cacheName: cacheName,
      urlLoader: resolveUrl,
    );
    if (!context.mounted) return null;
    final l = AppLocalizations.of(context)!;
    switch (view.status) {
      case EncryptedPhotoStatus.decrypted:
        return view.file;
      case EncryptedPhotoStatus.plain:
        return plain;
      case EncryptedPhotoStatus.wrongKey:
        showCustomNotification(context, l.chatReplyWrongKey);
        return null;
      case EncryptedPhotoStatus.locked:
        showCustomNotification(context, l.downloadsOpenFailed);
        return null;
    }
  }

  Future<void> run(BuildContext context, MessageFileAction action) async {
    if (action == MessageFileAction.reveal) {
      return open(context, revealOnly: true);
    }
    final saveAs = action == MessageFileAction.saveAs;
    final result = await saveMediaFile(
      cacheName: cacheName,
      resolveUrl: resolveUrl,
      saveName: name,
      kind: SaveMediaKind.file,
      download: metadata,
      saveAs: saveAs,
      dialogTitle: AppLocalizations.of(context)!.photoViewerSaveAs,
      prepare: isImage ? (file) => decryptedImage(context, file) : null,
    );
    if (context.mounted) notifyMediaSave(context, result);
  }
}

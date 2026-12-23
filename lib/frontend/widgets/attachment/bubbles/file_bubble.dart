import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../../../core/utils/download_progress.dart';
import '../../../../core/utils/download_history.dart';
import '../../../../core/utils/media_cache.dart';
import '../../../../core/utils/format.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/crypto/chat_crypto_service.dart';
import '../../../../core/crypto/encrypted_photo_cache.dart';
import '../../../../models/attachment.dart';
import '../../../../l10n/app_localizations.dart';
import '../file_actions.dart';
import '../../desktop_shortcuts.dart';
import '../../custom_notification.dart';
import '../../decrypted_photo.dart';
import '../../photo_viewer.dart';
import '../../upload_progress_ring.dart';
import '../../../../core/media/image_decode_size.dart';
import 'bubble_context.dart';

class FileBubble extends StatelessWidget {
  static const double _previewWidth = 240;
  static const double _previewHeight = 160;

  final BubbleContext ctx;
  final FileAttachment file;
  final bool fill;

  const FileBubble({
    super.key,
    required this.ctx,
    required this.file,
    this.fill = false,
  });

  MessageFileActions get _actions =>
      MessageFileActions(ctx.message, file, ctx.chatName ?? '');

  @override
  Widget build(BuildContext context) {
    final isMe = ctx.isMe;
    final actions = _actions;
    final name = actions.name;
    final size = file.size ?? 0;
    final sizeStr = formatBytes(size);
    final fileId = file.fileId;
    final cacheName = actions.cacheName;

    final preview = file.preview;
    final previewUrl = preview?.baseUrl ?? preview?.previewData ?? '';
    final previewWidget = _preview(
      cacheName: cacheName,
      previewUrl: previewUrl,
      encrypted: fileId != null && _isEncryptedImage(),
    );

    final inner = Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ?previewWidget,
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isMe ? ctx.systemTint : ctx.cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: ctx.uploadProgress == null
                    ? Icon(
                        Symbols.description,
                        color: isMe
                            ? ctx.cs.onPrimaryContainer
                            : ctx.cs.primary,
                        size: 20,
                      )
                    : UploadProgressRing(
                        progress: ctx.uploadProgress!,
                        color: isMe
                            ? ctx.cs.onPrimaryContainer
                            : ctx.cs.primary,
                        size: 38,
                        strokeWidth: 2.4,
                        iconSize: 14,
                        padding: const EdgeInsets.all(4),
                      ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        color: ctx.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.2,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    ValueListenableBuilder<double?>(
                      valueListenable: MediaDownloadProgress.notifier(
                        cacheName,
                      ),
                      builder: (context, progress, _) => Text(
                        progress != null
                            ? '${(progress * 100).round()}% · $sizeStr'
                            : sizeStr,
                        style: TextStyle(
                          color: ctx.dim,
                          fontSize: 12,
                          height: 1.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ValueListenableBuilder<double?>(
                valueListenable: MediaDownloadProgress.notifier(cacheName),
                builder: (context, progress, _) {
                  final iconColor = isMe
                      ? ctx.cs.onPrimaryContainer
                      : ctx.cs.primary;
                  Widget circle(Widget child, VoidCallback? onTap) {
                    return GestureDetector(
                      onTap: onTap,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: isMe
                              ? ctx.systemTint
                              : ctx.cs.surfaceContainerHighest,
                          shape: BoxShape.circle,
                        ),
                        child: child,
                      ),
                    );
                  }

                  if (progress != null) {
                    return circle(
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          value: progress > 0 ? progress : null,
                          color: iconColor,
                        ),
                      ),
                      null,
                    );
                  }

                  return ValueListenableBuilder<bool>(
                    valueListenable: MediaCache.presence(cacheName),
                    builder: (context, cached, _) => circle(
                      Icon(
                        cached ? Symbols.check : Symbols.download,
                        color: iconColor,
                        size: 18,
                      ),
                      () {
                        Haptics.tap();
                        actions.open(ctx.context);
                      },
                    ),
                  );
                },
              ),
            ],
          ),
          if (ctx.contentText?.isNotEmpty ?? false)
            Padding(
              padding: const EdgeInsets.only(
                top: BubbleContext.captionPaddingTop,
              ),
              child: ctx.caption(),
            ),
          ctx.meta(),
        ],
      ),
    );
    final body = fill ? inner : IntrinsicWidth(child: inner);
    if (!actions.isImage && (!isDesktopPlatform || fileId == null)) return body;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: actions.isImage
          ? () => _openInViewer(ctx.context, cacheName)
          : () => actions.open(ctx.context),
      child: body,
    );
  }

  bool _isEncryptedImage() =>
      _actions.isImage &&
      ChatCryptoService.instance.isEnabled(
        ctx.message.accountId,
        ctx.message.chatId,
      );

  Widget? _preview({
    required String cacheName,
    required String previewUrl,
    required bool encrypted,
  }) {
    if (encrypted) {
      return DecryptedPhoto(
        accountId: ctx.message.accountId,
        chatId: ctx.message.chatId,
        cacheName: cacheName,
        size: file.size ?? 0,
        urlLoader: _actions.resolveUrl,
        builder: (view) => _encryptedPreview(view, previewUrl),
      );
    }
    if (previewUrl.isEmpty) return null;
    return _networkPreview(previewUrl);
  }

  Size get _decodeSize => imageDecodeSize(
    const Size(_previewWidth, _previewHeight),
    MediaQuery.devicePixelRatioOf(ctx.context),
    maxLongSide: 480,
  );

  Widget _encryptedPreview(EncryptedPhotoView? view, String previewUrl) {
    switch (view?.status) {
      case EncryptedPhotoStatus.decrypted:
        return _framed(
          Image(
            image: fitImageDecode(FileImage(view!.file!), _decodeSize),
            width: _previewWidth,
            height: _previewHeight,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _placeholder(
              icon: Symbols.broken_image,
              label: 'Файл повреждён',
            ),
          ),
        );
      case EncryptedPhotoStatus.plain:
        return previewUrl.isEmpty
            ? const SizedBox.shrink()
            : _networkPreview(previewUrl);
      case EncryptedPhotoStatus.wrongKey:
        return _placeholder(icon: Symbols.lock, label: 'Неверный ключ');
      case EncryptedPhotoStatus.locked:
        return _placeholder(
          icon: Symbols.lock,
          label: 'Нажмите, чтобы открыть',
        );
      case null:
        return _placeholder();
    }
  }

  Widget _networkPreview(String url) => _framed(
    Image(
      image: fitImageDecode(CachedNetworkImageProvider(url), _decodeSize),
      width: _previewWidth,
      height: _previewHeight,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    ),
  );

  Widget _placeholder({IconData? icon, String? label}) => _framed(
    Container(
      width: _previewWidth,
      height: _previewHeight,
      alignment: Alignment.center,
      color: ctx.isMe ? ctx.systemTint : ctx.cs.surfaceContainerHighest,
      child: icon == null
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: ctx.dim),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 26, color: ctx.dim),
                if (label != null) ...[
                  const SizedBox(height: 6),
                  Text(label, style: TextStyle(color: ctx.dim, fontSize: 12)),
                ],
              ],
            ),
    ),
  );

  Widget _framed(Widget child) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ClipRRect(borderRadius: BorderRadius.circular(10), child: child),
  );

  Future<void> _openInViewer(BuildContext context, String cacheName) async {
    final fileId = file.fileId;
    if (fileId == null) return;
    Haptics.tap();

    File? local = await MediaCache.existing(cacheName);
    if (local == null) {
      MediaDownloadProgress.set(cacheName, 0);
      try {
        final url = await _actions.resolveUrl();
        if (url != null && url.isNotEmpty) {
          local = await MediaCache.getOrDownload(
            cacheName,
            url,
            onProgress: (p) => MediaDownloadProgress.set(cacheName, p),
          );
        }
      } catch (_) {
        local = null;
      } finally {
        MediaDownloadProgress.set(cacheName, null);
      }
    }

    if (!context.mounted) return;
    if (local == null) {
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.downloadFileFailed,
      );
      return;
    }

    final download = _actions.metadata;
    try {
      await DownloadHistory.record(download, local);
    } catch (_) {}

    if (!context.mounted) return;
    final shown = await _actions.decryptedImage(context, local);
    if (!context.mounted || shown == null) return;

    final release = MediaCache.retain(shown);
    try {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PhotoViewerScreen(
            photos: [PhotoAttachment(localPath: shown.path)],
            chatId: ctx.message.chatId,
            message: ctx.message,
            fileDownload: download,
          ),
        ),
      );
    } finally {
      release();
    }
  }
}

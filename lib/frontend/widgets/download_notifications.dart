import 'package:flutter/widgets.dart';

import '../../core/utils/file_download.dart';
import '../../core/utils/media_saver.dart';
import '../../l10n/app_localizations.dart';
import 'custom_notification.dart';
import 'desktop_shortcuts.dart';

void notifyFileOpen(BuildContext context, FileDownloadResult result) {
  final l = AppLocalizations.of(context)!;
  final message = switch (result) {
    FileDownloadResult.opened || FileDownloadResult.revealed => null,
    FileDownloadResult.downloadFailed => l.downloadFileFailed,
    FileDownloadResult.openFailed => l.downloadsOpenFailed,
    FileDownloadResult.revealFailed => l.downloadRevealFailed,
  };
  if (message != null) showCustomNotification(context, message);
}

void notifyMediaSave(BuildContext context, MediaSaveResult result) {
  final l = AppLocalizations.of(context)!;
  final message = switch (result.status) {
    MediaSaveStatus.downloadFailed => l.downloadFileFailed,
    MediaSaveStatus.saveFailed => l.downloadSaveFailed,
    MediaSaveStatus.gallery => l.downloadGallerySaved,
    MediaSaveStatus.saved when !isDesktopPlatform => l.downloadSaved,
    MediaSaveStatus.saved when result.usedFallback => l.downloadSavedFallback(
      result.location!,
    ),
    MediaSaveStatus.saved => l.downloadSavedTo(result.location!),
    MediaSaveStatus.cancelled => null,
  };
  if (message != null) showCustomNotification(context, message);
}

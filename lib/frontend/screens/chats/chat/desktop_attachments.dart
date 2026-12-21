import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:super_clipboard/super_clipboard.dart';

import '../../../../core/media/gallery_source.dart';
import '../../../widgets/desktop_shortcuts.dart';
import 'desktop_clipboard.dart';

enum DesktopAttachmentKind { photo, file }

class DesktopAttachment {
  const DesktopAttachment._(this.name, this.kind, {this.file, this.image});

  factory DesktopAttachment.clipboardImage(String name, Uint8List bytes) =>
      DesktopAttachment._(name, DesktopAttachmentKind.photo, image: bytes);

  static const limit = 20;

  final String name;
  final DesktopAttachmentKind kind;
  final File? file;
  final Uint8List? image;

  static Future<List<DesktopAttachment>> fromPaths(
    Iterable<String> paths, {
    int maxItems = limit,
  }) async {
    final attachments = <DesktopAttachment>[];
    for (final path in paths.toSet()) {
      if (attachments.length >= maxItems) break;
      if (!p.isAbsolute(path)) continue;
      final file = File(path);
      final name = p.basename(path);
      if (name.isEmpty) continue;
      final kind =
          kGalleryImageExtensions.contains(p.extension(name).toLowerCase())
          ? DesktopAttachmentKind.photo
          : DesktopAttachmentKind.file;
      final attachment = DesktopAttachment._(name, kind, file: file);
      if (await attachment.canRead()) attachments.add(attachment);
    }
    return attachments;
  }

  Future<bool> canRead() async {
    final source = file;
    if (source == null) return image?.isNotEmpty == true;
    try {
      if (await FileSystemEntity.type(source.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return false;
      }
      final handle = await source.open();
      await handle.close();
      return true;
    } on FileSystemException {
      return false;
    }
  }
}

class DesktopImagePaste extends StatelessWidget {
  const DesktopImagePaste({
    super.key,
    required this.onImage,
    this.onFiles,
    this.readClipboard = readDesktopClipboard,
    required this.onError,
    required this.child,
  });

  final ValueChanged<Uint8List>? onImage;
  final ValueChanged<List<String>>? onFiles;
  final Future<ClipboardReader?> Function() readClipboard;
  final ValueChanged<PlatformException>? onError;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return child;
    final handleImage = onImage;
    return Shortcuts(
      shortcuts: handleImage == null
          ? const {}
          : const {
              SingleActivator(LogicalKeyboardKey.keyV, control: true):
                  PasteTextIntent(SelectionChangedCause.keyboard),
            },
      child: Actions(
        actions: {
          if (handleImage != null)
            PasteTextIntent: _DesktopImagePasteAction(context, this),
        },
        child: child,
      ),
    );
  }
}

class _DesktopImagePasteAction extends Action<PasteTextIntent> {
  _DesktopImagePasteAction(this.context, this.paste);

  final BuildContext context;
  final DesktopImagePaste paste;

  @override
  bool get isActionEnabled => callingAction?.isActionEnabled ?? false;

  @override
  Future<void> invoke(PasteTextIntent intent) async {
    final fallback = callingAction;
    if (fallback == null) return;
    final dispatcher = Actions.of(context);
    if (intent.cause != SelectionChangedCause.keyboard) {
      dispatcher.invokeAction(fallback, intent);
      return;
    }

    final focus = FocusManager.instance.primaryFocus;
    bool stillFocused() =>
        context.mounted && identical(focus, FocusManager.instance.primaryFocus);
    try {
      final reader = await paste.readClipboard();
      if (!stillFocused()) return;
      if (paste.onFiles != null &&
          reader != null &&
          reader.canProvide(Formats.fileUri)) {
        final paths = await readDesktopFilePaths(reader.items);
        if (!stillFocused()) return;
        if (paths.isNotEmpty) {
          paste.onFiles?.call(paths);
          return;
        }
      }
      final image = await readDesktopImage(reader);
      if (!stillFocused()) return;
      if (image != null && image.isNotEmpty) {
        paste.onImage!(image);
        return;
      }
    } on MissingPluginException {
      if (!stillFocused()) return;
    } catch (error) {
      if (!stillFocused()) return;
      paste.onError?.call(
        error is PlatformException
            ? error
            : PlatformException(code: 'attachment_unreadable'),
      );
    }
    dispatcher.invokeAction(fallback, intent);
  }
}

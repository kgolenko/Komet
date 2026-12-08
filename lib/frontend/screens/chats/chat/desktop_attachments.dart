import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/media/gallery_source.dart';

const _channel = MethodChannel('ru.komet.app/desktop_attachments');

bool get supportsDesktopAttachments =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

void setDesktopFileDropHandler(
  Future<bool> Function(Offset position, List<String> paths) handler,
) {
  _channel.setMethodCallHandler((call) async {
    if (call.method != 'dropFiles') throw MissingPluginException();
    final args = call.arguments;
    if (args is! Map) return false;
    final x = args['x'];
    final y = args['y'];
    final paths = args['paths'];
    if (x is! num || y is! num || paths is! List) return false;
    return handler(
      Offset(x.toDouble(), y.toDouble()),
      paths.whereType<String>().toList(),
    );
  });
}

enum DesktopAttachmentKind { photo, video, file }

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
      if (!path.startsWith('/')) continue;
      final file = File(path);
      final name = path.split('/').last;
      if (name.isEmpty) continue;
      final dot = name.lastIndexOf('.');
      final extension = dot <= 0 ? '' : name.substring(dot).toLowerCase();
      final kind = switch (extension) {
        _ when kGalleryImageExtensions.contains(extension) =>
          DesktopAttachmentKind.photo,
        _ when kGalleryVideoExtensions.contains(extension) =>
          DesktopAttachmentKind.video,
        _ => DesktopAttachmentKind.file,
      };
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
    required this.onError,
    required this.child,
  });

  final ValueChanged<Uint8List>? onImage;
  final ValueChanged<PlatformException>? onError;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!supportsDesktopAttachments) return child;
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
            PasteTextIntent: _DesktopImagePasteAction(
              context,
              handleImage,
              onError,
            ),
        },
        child: child,
      ),
    );
  }
}

class _DesktopImagePasteAction extends Action<PasteTextIntent> {
  _DesktopImagePasteAction(this.context, this.onImage, this.onError);

  final BuildContext context;
  final ValueChanged<Uint8List> onImage;
  final ValueChanged<PlatformException>? onError;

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
    Uint8List? image;
    try {
      image = await _channel.invokeMethod<Uint8List>('readClipboardImage');
    } on MissingPluginException {
      image = null;
    } on PlatformException catch (error) {
      if (stillFocused()) onError?.call(error);
    }
    if (!stillFocused()) return;
    if (image != null && image.isNotEmpty) {
      onImage(image);
    } else {
      dispatcher.invokeAction(fallback, intent);
    }
  }
}

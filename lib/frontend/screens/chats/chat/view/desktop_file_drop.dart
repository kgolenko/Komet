import 'dart:async';

import 'package:flutter/material.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';

import '../../../../../l10n/app_localizations.dart';
import '../../../../widgets/custom_notification.dart';
import '../desktop_clipboard.dart';

class DesktopFileDrop extends StatefulWidget {
  const DesktopFileDrop({
    super.key,
    required this.canDrop,
    required this.onFiles,
    required this.child,
  });

  @visibleForTesting
  static Widget Function(DropRegion)? debugRegionBuilder;

  final bool Function() canDrop;
  final ValueChanged<List<String>> onFiles;
  final Widget child;

  @override
  State<DesktopFileDrop> createState() => _DesktopFileDropState();
}

class _DesktopFileDropState extends State<DesktopFileDrop> {
  bool _hovering = false;

  void _highlight(bool value) {
    if (mounted && _hovering != value) setState(() => _hovering = value);
  }

  Future<void> _readFiles(DropSession session) async {
    try {
      final paths = await readDesktopFilePaths(
        session.items.map((item) => item.dataReader).nonNulls,
      );
      if (!mounted || !widget.canDrop()) return;
      if (paths.isNotEmpty) {
        widget.onFiles(paths);
        return;
      }
    } catch (_) {
      if (!mounted || !widget.canDrop()) return;
    }
    showCustomNotification(
      context,
      AppLocalizations.of(context)!.chatDesktopAttachmentReadFailed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final region = DropRegion(
      formats: const [Formats.fileUri],
      hitTestBehavior: HitTestBehavior.opaque,
      onDropOver: (event) {
        final session = event.session;
        if (widget.canDrop() &&
            session.allowedOperations.contains(DropOperation.copy) &&
            session.items.any((item) => item.canProvide(Formats.fileUri))) {
          return DropOperation.copy;
        }
        return DropOperation.none;
      },
      onDropEnter: (_) => _highlight(true),
      onDropLeave: (_) => _highlight(false),
      onDropEnded: (_) => _highlight(false),
      onPerformDrop: (event) async {
        _highlight(false);
        if (widget.canDrop()) unawaited(_readFiles(event.session));
      },
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          if (_hovering)
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  margin: const EdgeInsets.all(12),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.94),
                    border: Border.all(color: colors.primary, width: 2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    AppLocalizations.of(context)!.chatDesktopAttachmentDrop,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return DesktopFileDrop.debugRegionBuilder?.call(region) ?? region;
  }
}

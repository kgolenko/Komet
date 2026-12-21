import 'package:flutter/material.dart';

import '../../../../../core/media/image_decode_size.dart';
import '../../../../../l10n/app_localizations.dart';
import '../desktop_attachments.dart';

class DesktopAttachmentPreview extends StatelessWidget {
  const DesktopAttachmentPreview({
    super.key,
    required this.attachments,
    required this.onRemove,
  });

  final List<DesktopAttachment> attachments;
  final ValueChanged<DesktopAttachment> onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    return SizedBox(
      height: 70,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        scrollDirection: Axis.horizontal,
        itemCount: attachments.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final attachment = attachments[index];
          return Container(
            key: ObjectKey(attachment),
            width: 168,
            padding: const EdgeInsets.only(left: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox.square(
                    dimension: 40,
                    child: _thumbnail(context, attachment, colors),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: attachment.name,
                    excludeFromSemantics: true,
                    child: Text(
                      attachment.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: l10n.chatDesktopAttachmentRemove(attachment.name),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onRemove(attachment),
                  icon: const Icon(Icons.close, size: 18),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _thumbnail(
    BuildContext context,
    DesktopAttachment attachment,
    ColorScheme colors,
  ) {
    final icon = Icon(switch (attachment.kind) {
      DesktopAttachmentKind.photo => Icons.image_outlined,
      DesktopAttachmentKind.file => Icons.insert_drive_file_outlined,
    }, color: colors.onSurfaceVariant);
    if (attachment.kind != DesktopAttachmentKind.photo) return icon;

    final bytes = attachment.image;
    final size = imageDecodeSize(
      const Size.square(40),
      MediaQuery.devicePixelRatioOf(context),
      maxLongSide: 160,
    );
    return Image(
      image: fitImageDecode(
        bytes != null ? MemoryImage(bytes) : FileImage(attachment.file!),
        size,
      ),
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => icon,
    );
  }
}

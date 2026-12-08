import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../l10n/app_localizations.dart';
import 'text_entity_actions.dart';

class MessageLinkCopyButton extends StatelessWidget {
  const MessageLinkCopyButton({super.key, required this.url, this.color});

  final String url;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      onPressed: () => copyTextEntity(context, url, l10n.sharedLinkCopied),
      tooltip: l10n.sharedCopyLink,
      icon: const Icon(Symbols.content_copy),
      iconSize: 13,
      color: color?.withValues(alpha: 0.72),
      constraints: const BoxConstraints.tightFor(width: 22, height: 20),
      style: const ButtonStyle(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.standard,
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

class DesktopShortcutsScreen extends StatelessWidget {
  const DesktopShortcutsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final mod = defaultTargetPlatform == TargetPlatform.macOS ? '⌘' : 'Ctrl+';
    final commands = [
      ('↑ / ↓', l10n.desktopShortcutMove),
      ('Enter', l10n.desktopShortcutOpen),
      ('${mod}1…9', l10n.desktopShortcutFolder),
      ('Ctrl+Tab', l10n.desktopShortcutNext),
      ('Ctrl+Shift+Tab', l10n.desktopShortcutPrevious),
      ('${mod}W', l10n.desktopShortcutClose),
      ('$mod,', l10n.desktopShortcutSettings),
      ('Esc', l10n.desktopShortcutEscape),
      ('${mod}K', l10n.desktopShortcutSearch),
      ('${mod}F', l10n.desktopShortcutChatSearch),
      ('${mod}Shift+J', l10n.desktopShortcutUnread),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(l10n.desktopShortcuts)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 12),
        children: [
          for (final (keys, action) in commands)
            ListTile(
              title: Text(action),
              trailing: Text(
                keys,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
        ],
      ),
    );
  }
}

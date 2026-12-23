import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/config/desktop_downloads.dart';
import '../../core/utils/save_file_as.dart';
import '../../l10n/app_localizations.dart';
import 'custom_notification.dart';
import 'settings_card.dart';

class DownloadSettings extends StatefulWidget {
  final DownloadDestination destination;

  const DownloadSettings({super.key, required this.destination});

  @override
  State<DownloadSettings> createState() => _DownloadSettingsState();
}

class _DownloadSettingsState extends State<DownloadSettings> {
  late final _defaultDirectory = widget.destination.defaultDirectory();

  Future<void> _choose() async {
    final l = AppLocalizations.of(context)!;
    try {
      final path = await widget.destination.directoryDialog(l.downloadFolder);
      if (path != null && path.isNotEmpty) {
        await DesktopDownloads.directory.save(path);
      }
    } catch (_) {
      if (mounted) showCustomNotification(context, l.downloadFolderUnavailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final directory = DesktopDownloads.directory;
    final ask = DesktopDownloads.askEachTime;
    return SettingsCard(
      children: [
        ValueListenableBuilder(
          valueListenable: directory.current,
          builder: (context, path, _) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Symbols.folder_open,
                  size: 22,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.downloadFolder,
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      FutureBuilder<Directory>(
                        future: _defaultDirectory,
                        builder: (context, snapshot) => SelectableText(
                          path.isNotEmpty
                              ? path
                              : snapshot.data?.path ??
                                    (snapshot.hasError
                                        ? l.downloadFolderUnavailable
                                        : '…'),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: _choose,
                            child: Text(l.downloadFolderChange),
                          ),
                          TextButton(
                            onPressed: path.isEmpty
                                ? null
                                : () => directory.save(directory.defaultValue),
                            child: Text(l.downloadFolderReset),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: ask.current,
          builder: (context, value, _) => SettingsToggleTile(
            icon: Symbols.drive_file_move,
            label: l.downloadAskEachTime,
            value: value,
            onChanged: ask.save,
          ),
        ),
      ],
    );
  }
}

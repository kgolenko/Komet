import 'package:flutter/material.dart';
import '../../../core/config/app_media_cache.dart';
import '../../../core/utils/format.dart';
import '../../../core/utils/save_file_as.dart';
import '../../../core/utils/media_cache.dart';
import '../../../core/utils/media_cache_storage.dart' show MediaCacheStorage;
import '../../../l10n/app_localizations.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/connection_status.dart';
import '../../widgets/custom_notification.dart';
import '../../widgets/settings_card.dart';
import '../../widgets/desktop_shortcuts.dart';
import '../../widgets/download_settings.dart';
import '../../widgets/small_spinner.dart';

class StorageUsageScreen extends StatefulWidget {
  const StorageUsageScreen({super.key});

  @override
  State<StorageUsageScreen> createState() => _StorageUsageScreenState();
}

class _StorageUsageScreenState extends State<StorageUsageScreen> {
  final _selected = MediaCategory.values.toSet();
  Map<MediaCategory, int> _sizes = {};
  int _appData = 0;
  bool _busy = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _update();
  }

  Future<void> _update([Future<void> Function()? action]) async {
    if (!_busy) setState(() => _busy = true);
    try {
      await action?.call();
      final sizes = await MediaCache.sizes();
      final data = await MediaCacheStorage.currentAppDataSize();
      if (!mounted) return;
      _sizes = sizes;
      _appData = data;
      _failed = false;
    } catch (_) {
      if (!mounted) return;
      _failed = true;
      showCustomNotification(
        context,
        AppLocalizations.of(context)!.storageError,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int _sum(Iterable<MediaCategory> categories) =>
      categories.fold(0, (sum, category) => sum + (_sizes[category] ?? 0));

  String _size(int value) =>
      formatBytes(value, l10n: AppLocalizations.of(context));

  Future<void> _clear({bool all = false}) async {
    final categories = all ? MediaCategory.values.toSet() : _selected.toSet();
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showConfirmDialog(
      context,
      title: all ? l10n.storageClearAll : l10n.storageClear,
      message: l10n.storageConfirm(_size(_sum(categories))),
      confirmLabel: l10n.storageClear,
      cancelLabel: l10n.chatInfoActionCancel,
      destructive: true,
    );
    if (!mounted || !confirmed) return;
    await _update(() async {
      final freed = await MediaCache.clear(categories: categories);
      if (mounted) {
        showCustomNotification(context, l10n.storageFreed(_size(freed)));
      }
    });
  }

  String _categoryLabel(AppLocalizations l, MediaCategory category) =>
      switch (category) {
        MediaCategory.photos => l.storagePhotos,
        MediaCategory.videos => l.storageVideos,
        MediaCategory.voice => l.storageVoice,
        MediaCategory.videoNotes => l.storageVideoNotes,
        MediaCategory.files => l.storageFiles,
        MediaCategory.stickersAnimations => l.storageAnimations,
        MediaCategory.other => l.storageOther,
      };

  String _groupLabel(AppLocalizations l, MediaRetentionGroup group) =>
      switch (group) {
        MediaRetentionGroup.photos => l.storagePhotos,
        MediaRetentionGroup.videos => l.storageVideos,
        MediaRetentionGroup.files => l.storageFiles,
        MediaRetentionGroup.voiceAndNotes => l.storageVoiceAndNotes,
      };

  String _periodLabel(AppLocalizations l, MediaRetention period) =>
      switch (period) {
        MediaRetention.threeDays => l.storageThreeDays,
        MediaRetention.week => l.storageWeek,
        MediaRetention.month => l.storageMonth,
        MediaRetention.forever => l.storageForever,
      };

  Widget _choice<T extends Object>({
    required String title,
    required List<T> options,
    required T value,
    required String Function(T) label,
    required Future<void> Function(T) save,
  }) => ListTile(
    enabled: !_busy,
    title: Text(title),
    subtitle: Text(label(value)),
    trailing: const Icon(Icons.chevron_right),
    onTap: () async {
      final next = await showDialog<T>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(title),
          children: [
            for (final option in options)
              ListTile(
                selected: option == value,
                title: Text(label(option)),
                trailing: option == value ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, option),
              ),
          ],
        ),
      );
      if (mounted && next != null && next != value) {
        await _update(() => save(next));
      }
    },
  );

  Widget _usage(AppLocalizations l, ColorScheme cs) {
    final total = _sum(MediaCategory.values);
    final selected = _sum(_selected);
    final colors = [
      cs.primary,
      cs.tertiary,
      cs.secondary,
      cs.primaryContainer,
      cs.tertiaryContainer,
      cs.secondaryContainer,
      cs.outline,
    ];
    return SettingsPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l.storageCache, style: Theme.of(context).textTheme.titleMedium),
          Text(_size(total), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          if (_busy)
            const LinearProgressIndicator()
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                height: 14,
                child: total == 0
                    ? ColoredBox(color: cs.surfaceContainerHighest)
                    : Row(
                        children: [
                          for (final category in MediaCategory.values)
                            if (_sizes[category]! > 0)
                              Expanded(
                                flex: _sizes[category]!,
                                child: ColoredBox(
                                  color: colors[category.index],
                                  child: const SizedBox.expand(),
                                ),
                              ),
                        ],
                      ),
              ),
            ),
          const SizedBox(height: 8),
          for (final category in MediaCategory.values)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              secondary: CircleAvatar(
                radius: 6,
                backgroundColor: colors[category.index],
              ),
              title: Text(_categoryLabel(l, category)),
              subtitle: Text(_size(_sizes[category]!)),
              value: _sizes[category]! > 0 && _selected.contains(category),
              onChanged: _sizes[category] == 0
                  ? null
                  : (checked) => setState(() {
                      if (checked == true) {
                        _selected.add(category);
                      } else {
                        _selected.remove(category);
                      }
                    }),
            ),
          FilledButton(
            onPressed: selected == 0 ? null : () => _clear(),
            child: Text('${l.storageClear} · ${_size(selected)}'),
          ),
          TextButton(
            onPressed: total == 0 ? null : () => _clear(all: true),
            child: Text(l.storageClearAll),
          ),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.storageAppData),
            trailing: Text(_size(_appData)),
          ),
          Text(l.storageAppHint, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: cs.surface,
      appBar: ConnectionTitleBar(
        titleText: l.storageUsage,
        backgroundColor: cs.surface,
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
          children: [
            if (isDesktopPlatform) ...[
              DownloadSettings(destination: DownloadDestination.platform),
              const SizedBox(height: 20),
            ],
            if (_busy && _sizes.isEmpty)
              const Center(child: SmallSpinner(size: 32))
            else if (_failed)
              TextButton(
                onPressed: () => _update(),
                child: Text(l.storageRetry),
              )
            else
              IgnorePointer(ignoring: _busy, child: _usage(l, cs)),
            const SizedBox(height: 20),
            Text(l.storageKeep, style: text.titleMedium),
            const SizedBox(height: 8),
            SettingsCard(
              children: [
                for (final group in MediaRetentionGroup.values)
                  _choice<MediaRetention>(
                    title: _groupLabel(l, group),
                    options: MediaRetention.values,
                    value: group.setting.current.value,
                    label: (period) => _periodLabel(l, period),
                    save: group.setting.save,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l.storageKeepHint, style: text.bodySmall),
            const SizedBox(height: 20),
            SettingsCard(
              children: [
                _choice<int>(
                  title: l.storageLimit,
                  options: AppMediaCacheLimit.presets,
                  value: AppMediaCacheLimit.current.value,
                  label: (limit) =>
                      limit == 0 ? l.storageUnlimited : _size(limit),
                  save: (limit) async {
                    await AppMediaCacheLimit.save(limit);
                    await MediaCache.enforceLimit();
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(l.storageLimitHint, style: text.bodySmall),
          ],
        ),
      ),
    );
  }
}

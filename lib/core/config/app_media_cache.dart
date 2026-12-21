import 'package:flutter/foundation.dart';

import '../storage/app_instance.dart';
import 'persisted_setting.dart';

class AppMediaCacheLimit {
  static String get prefKey => 'media_cache_limit_bytes${AppInstance.suffix}';
  static const int defaultValue = 500 * 1024 * 1024; // 500 МБ

  /// Значение «без лимита» — вытеснение из кэша отключено.
  static const int unlimited = 0;

  /// Доступные пресеты лимита, байты (0 — без лимита).
  static const List<int> presets = [
    100 * 1024 * 1024,
    250 * 1024 * 1024,
    500 * 1024 * 1024,
    1024 * 1024 * 1024,
    2 * 1024 * 1024 * 1024,
    5 * 1024 * 1024 * 1024,
    10 * 1024 * 1024 * 1024,
    unlimited,
  ];

  static final _setting = PersistedSetting<int>(
    prefKey: prefKey,
    defaultValue: defaultValue,
    read: (prefs, key) => prefs.getInt(key),
    write: (prefs, key, value) async {
      await prefs.setInt(key, value);
    },
  );

  static ValueNotifier<int> get current => _setting.current;

  static Future<int> load() => _setting.load();

  static Future<void> save(int value) => _setting.save(value);
}

enum MediaRetention {
  threeDays(3),
  week(7),
  month(30),
  forever(null);

  const MediaRetention(this.days);
  final int? days;
}

enum MediaRetentionGroup {
  photos,
  videos,
  files,
  voiceAndNotes;

  PersistedSetting<MediaRetention> get setting => _settings.putIfAbsent(
    this,
    () => PersistedSetting<MediaRetention>(
      prefKey: 'media_cache_retention_$name${AppInstance.suffix}',
      defaultValue: MediaRetention.forever,
      read: (prefs, key) => enumFromName(
        MediaRetention.values,
        prefs.getString(key),
        MediaRetention.forever,
      ),
      write: (prefs, key, value) async {
        await prefs.setString(key, value.name);
      },
    ),
  );

  static final _settings =
      <MediaRetentionGroup, PersistedSetting<MediaRetention>>{};

  static Future<void> load() async {
    await Future.wait(values.map((group) => group.setting.load()));
  }
}

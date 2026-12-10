import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'persisted_setting.dart';

class AppCacheExtent {
  static const prefKey = 'app_cache_extent';
  static const double defaultValue = 700;
  static const double min = 250;
  static const double max = 2000;
  static const double lowWarnThreshold = 550;
  static const double highWarnThreshold = 1420;

  static const double _legacyDefault = 5000;

  static final _setting = PersistedSetting<double>(
    prefKey: prefKey,
    defaultValue: defaultValue,
    read: (prefs, key) {
      final saved = prefs.getDouble(key);
      return saved == _legacyDefault ? defaultValue : saved;
    },
    write: (prefs, key, value) async {
      await prefs.setDouble(key, value);
    },
    sanitize: clamp,
  );

  static ValueNotifier<double> get current => _setting.current;

  static Future<double> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getDouble(prefKey);
    final value = await _setting.load();
    if (saved != null && saved != value) await prefs.setDouble(prefKey, value);
    return value;
  }

  static Future<void> save(double value) => _setting.save(value);

  static double clamp(double v) {
    if (v.isNaN) return defaultValue;
    return v.clamp(min, max);
  }
}

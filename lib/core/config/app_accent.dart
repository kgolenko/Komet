import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'persisted_setting.dart';

class AppAccent {
  static const prefKey = 'app_accent_seed';

  static const List<({String label, Color? seed})> presets = [
    (label: 'Системный', seed: null),
    (label: 'Сиреневый', seed: Color(0xFFC1C4FF)),
    (label: 'Синий', seed: Color(0xFF4F8EFF)),
    (label: 'Бирюзовый', seed: Color(0xFF00BFA5)),
    (label: 'Зелёный', seed: Color(0xFF43A047)),
    (label: 'Янтарный', seed: Color(0xFFFFB300)),
    (label: 'Розовый', seed: Color(0xFFE91E63)),
    (label: 'Красный', seed: Color(0xFFE53935)),
    (label: 'Фиолетовый', seed: Color(0xFF7E57C2)),
  ];

  static Future<Color?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final val = prefs.getInt(prefKey);
    if (val == null) return null;
    return Color(val);
  }

  static Future<void> save(Color? color) async {
    final prefs = await SharedPreferences.getInstance();
    if (color == null) {
      await prefs.remove(prefKey);
    } else {
      await prefs.setInt(prefKey, color.toARGB32());
    }
  }
}

enum TelegramAccent {
  harbor(0xff126bb3),
  lagoon(0xff008575),
  fern(0xff42853b),
  saffron(0xffc07512),
  ember(0xffd34830),
  peony(0xffc43b79),
  iris(0xff8850d8),
  twilight(0xff515bcb);

  const TelegramAccent(this.argb);

  final int argb;
  Color get seed => Color(argb);

  static final setting = PersistedSetting<Color>(
    prefKey: 'telegram_accent',
    defaultValue: harbor.seed,
    read: (prefs, key) {
      final value = prefs.getInt(key);
      return value == null ? null : Color(value);
    },
    sanitize: (color) => color.withValues(alpha: 1),
    write: (prefs, key, color) async {
      await prefs.setInt(key, color.toARGB32());
    },
  );
}

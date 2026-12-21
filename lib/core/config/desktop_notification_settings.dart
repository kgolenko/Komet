import 'persisted_setting.dart';

abstract final class DesktopNotificationSettings {
  static final includeMuted = _toggle('desktop_badge_include_muted', true);
  static final runInBackground = _toggle('desktop_run_in_background', false);

  static PersistedSetting<bool> _toggle(String key, bool initial) =>
      PersistedSetting<bool>(
        prefKey: key,
        defaultValue: initial,
        read: (prefs, key) => prefs.getBool(key),
        write: (prefs, key, value) async {
          if (!await prefs.setBool(key, value)) {
            throw StateError(key);
          }
        },
      );

  static Future<void> load() async {
    await Future.wait([includeMuted.load(), runInBackground.load()]);
  }
}

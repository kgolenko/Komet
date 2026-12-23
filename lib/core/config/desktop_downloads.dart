import 'persisted_setting.dart';

abstract final class DesktopDownloads {
  static final directory = PersistedSetting<String>(
    prefKey: 'desktop_download_directory',
    defaultValue: '',
    read: (prefs, key) => prefs.getString(key),
    write: (prefs, key, value) => prefs.setString(key, value),
  );

  static final askEachTime = PersistedSetting<bool>(
    prefKey: 'desktop_ask_download_path',
    defaultValue: false,
    read: (prefs, key) => prefs.getBool(key),
    write: (prefs, key, value) => prefs.setBool(key, value),
  );
}

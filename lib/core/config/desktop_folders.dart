import 'app_visual_style.dart';
import 'persisted_setting.dart';

class DesktopFolders {
  static PersistedSetting<bool> _preference(String key, bool enabled) =>
      PersistedSetting<bool>(
        prefKey: key,
        defaultValue: enabled,
        read: (prefs, key) => prefs.getBool(key),
        write: (prefs, key, value) async {
          await prefs.setBool(key, value);
        },
      );

  static final telegram = _preference('desktop_folder_rail_telegram', true);
  static final standard = _preference('desktop_folder_rail', false);

  static PersistedSetting<bool> get setting =>
      AppVisualStyle.isTelegram ? telegram : standard;
}

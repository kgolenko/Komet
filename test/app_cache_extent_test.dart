import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_cache_extent.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'migrates the saved legacy default and persists the new default',
    () async {
      SharedPreferences.setMockInitialValues({AppCacheExtent.prefKey: 5000.0});
      expect(await AppCacheExtent.load(), 700);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getDouble(AppCacheExtent.prefKey), 700);
    },
  );

  test(
    'clamps saved custom values and keeps values within the range',
    () async {
      for (final (saved, expected) in [
        (120.0, 250),
        (1250.0, 1250),
        (7100.0, 2000),
      ]) {
        SharedPreferences.setMockInitialValues({AppCacheExtent.prefKey: saved});
        expect(await AppCacheExtent.load(), expected);
        expect(AppCacheExtent.current.value, expected);
      }
    },
  );

  test(
    'clamps new settings without treating them as legacy defaults',
    () async {
      SharedPreferences.setMockInitialValues({});
      await AppCacheExtent.save(5000);
      expect(await AppCacheExtent.load(), 2000);
    },
  );
}

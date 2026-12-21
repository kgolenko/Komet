import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/backend/api.dart';
import 'package:komet/core/config/app_accent.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/app_theme_mode.dart';
import 'package:komet/core/config/app_theme_schedule.dart';
import 'package:komet/core/config/app_visual_style.dart';
import 'package:komet/core/config/telegram_typography.dart';
import 'package:komet/frontend/screens/profile/appearance_screen.dart';
import 'package:komet/frontend/widgets/desktop_appearance.dart';
import 'package:komet/frontend/widgets/desktop_zoom.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' show api;
import 'package:m3e_collection/m3e_collection.dart' show AppBarM3E;
import 'package:shared_preferences/shared_preferences.dart';

void _expectContrast(Color foreground, Color background) {
  final a = foreground.computeLuminance();
  final b = background.computeLuminance();
  final ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05);
  expect(
    ratio,
    greaterThanOrEqualTo(4.5),
    reason: '$foreground on $background',
  );
}

List<ColorScheme> _schemes(Color seed) {
  final dark = TelegramPalette.scheme(seed, Brightness.dark);
  return [
    TelegramPalette.scheme(seed, Brightness.light),
    dark,
    AppAppearance.amoled(dark),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TelegramAccent.setting.current.value = TelegramAccent.harbor.seed;
    AppVisualStyle.current.value = VisualStyle.telegram;
  });

  test('telegram roles have bounded lines, system type and optical sizes', () {
    for (final (style, size, line, weight) in [
      (TelegramTypography.chatTitle, 17, 21, FontWeight.w600),
      (TelegramTypography.chatName, 15, 18, FontWeight.w600),
      (TelegramTypography.preview, 14, 17, FontWeight.w400),
      (TelegramTypography.time, 12, 15, FontWeight.w400),
      (TelegramTypography.message, 16, 21, FontWeight.w400),
      (TelegramTypography.caption, 15, 20, FontWeight.w400),
      (TelegramTypography.sender, 13, 16, FontWeight.w500),
      (TelegramTypography.counter, 11, 13, FontWeight.w600),
      (TelegramTypography.bubbleTime, 11, 14, FontWeight.w400),
      (TelegramTypography.settingsTitle, 18, 23, FontWeight.w600),
      (TelegramTypography.section, 16, 20, FontWeight.w600),
    ]) {
      expect(style.fontSize, size);
      expect(style.height, line / size);
      expect(style.fontWeight, weight);
      expect(style.fontFamily, isNull);
      expect(style.fontVariations, [
        FontVariation.opticalSize(size.toDouble()),
      ]);
      expect(style.letterSpacing, 0);
    }
    for (final style in [
      TelegramTypography.time,
      TelegramTypography.counter,
      TelegramTypography.bubbleTime,
    ]) {
      expect(style.fontFeatures, const [FontFeature.tabularFigures()]);
    }
    final base = ThemeData(colorScheme: TelegramPalette.light);
    final applied = TelegramTypography.apply(base);
    final theme = applied.textTheme;
    expect(
      theme.titleLarge!.fontSize,
      TelegramTypography.settingsTitle.fontSize,
    );
    expect(theme.bodyLarge!.fontFamily, base.textTheme.bodyLarge!.fontFamily);
    expect(theme.bodyLarge!.fontSize, 16);
    expect(theme.bodyLarge!.fontFeatures, isNull);
    expect(theme.titleMedium!.fontWeight, FontWeight.w600);
    expect(theme.labelSmall!.fontFeatures, const [
      FontFeature.tabularFigures(),
    ]);
  });

  test(
    'accent persists independently and updates every telegram scheme',
    () async {
      await AppAccent.save(Colors.teal);
      final initial = _schemes(TelegramAccent.harbor.seed);
      for (final seed in [TelegramAccent.iris.seed, const Color(0xfffa7b35)]) {
        await TelegramAccent.setting.save(seed);
        TelegramAccent.setting.current.value = TelegramAccent.harbor.seed;
        expect(await TelegramAccent.setting.load(), seed);
        expect(await AppAccent.load(), Color(Colors.teal.toARGB32()));
        final updated = _schemes(TelegramAccent.setting.current.value);
        for (var i = 0; i < initial.length; i++) {
          final before = initial[i];
          final after = updated[i];
          expect(after.primary, isNot(before.primary));
          expect(after.surface, before.surface);
          expect(
            TelegramPalette.selectedChat(after),
            isNot(TelegramPalette.selectedChat(before)),
          );
          expect(
            TelegramPalette.bubble(after, true),
            isNot(TelegramPalette.bubble(before, true)),
          );
          expect(
            TelegramPalette.badge(after, muted: false),
            isNot(TelegramPalette.badge(before, muted: false)),
          );
        }
      }
    },
  );

  test('text, badges and clocks meet AA for presets and custom colors', () {
    for (final seed in [
      for (final accent in TelegramAccent.values) accent.seed,
      Colors.black,
      Colors.white,
      for (var hue = 0; hue < 360; hue += 15)
        HSVColor.fromAHSV(1, hue.toDouble(), 1, 1).toColor(),
    ]) {
      for (final cs in _schemes(seed)) {
        final row = TelegramPalette.activeRow(cs);
        for (final surface in [
          cs.surface,
          cs.surfaceContainerHighest,
          cs.surfaceContainerHigh,
        ]) {
          _expectContrast(cs.onSurface, surface);
          _expectContrast(cs.onSurfaceVariant, surface);
          _expectContrast(cs.primary, surface);
        }
        _expectContrast(row.onSurface, TelegramPalette.selectedChat(cs));
        _expectContrast(row.onSurfaceVariant, TelegramPalette.selectedChat(cs));
        _expectContrast(row.onPrimary, row.primary);
        for (final muted in [true, false]) {
          _expectContrast(
            cs.onPrimary,
            TelegramPalette.badge(cs, muted: muted),
          );
        }
        for (final outgoing in [true, false]) {
          final bg = TelegramPalette.bubble(cs, outgoing);
          _expectContrast(TelegramPalette.bubbleText(cs, outgoing), bg);
          _expectContrast(TelegramPalette.bubbleTime(cs, outgoing), bg);
          _expectContrast(cs.primary, bg);
        }
      }
    }
  });

  testWidgets(
    'system theme follows platform live and schedule has its own boundaries',
    (tester) async {
      const schedule = ThemeSchedule(
        darkStart: TimeOfDay(hour: 22, minute: 0),
        darkEnd: TimeOfDay(hour: 7, minute: 0),
      );
      ThemeMode mode(AppThemeMode selection, int hour) =>
          AppThemeModeConfig.resolve(
            selection,
            schedule,
            DateTime(2025, 1, 1, hour),
          );
      expect(mode(AppThemeMode.schedule, 22), ThemeMode.dark);
      expect(mode(AppThemeMode.schedule, 6), ThemeMode.dark);
      expect(mode(AppThemeMode.schedule, 7), ThemeMode.light);
      expect(mode(AppThemeMode.light, 23), ThemeMode.light);
      expect(mode(AppThemeMode.dark, 12), ThemeMode.dark);
      final dispatcher = tester.binding.platformDispatcher;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: TelegramTypography.apply(
            ThemeData(colorScheme: TelegramPalette.light),
          ),
          darkTheme: ThemeData(
            colorScheme: AppAppearance.amoled(TelegramPalette.dark),
          ),
          themeMode: mode(AppThemeMode.system, 23),
          themeAnimationDuration: Duration.zero,
          home: const Scaffold(),
        ),
      );
      Color surface() =>
          Theme.of(tester.element(find.byType(Scaffold))).colorScheme.surface;
      expect(surface(), Colors.white);
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(surface(), Colors.black);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(surface(), Colors.white);
    },
  );

  testWidgets('presets and custom wheel apply from appearance', (tester) async {
    await tester.runAsync(() async {
      expect(api.state, SessionState.disconnected);
    });
    addTearDown(api.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: TelegramTypography.apply(
          ThemeData(colorScheme: TelegramPalette.light),
        ),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: const AppearanceScreen(),
      ),
    );
    final heading = tester.widget<Text>(
      find.descendant(of: find.byType(AppBarM3E), matching: find.byType(Text)),
    );
    expect(heading.style!.fontSize, TelegramTypography.settingsTitle.fontSize);
    expect(
      heading.style!.fontWeight,
      TelegramTypography.settingsTitle.fontWeight,
    );
    await tester.tap(find.byTooltip('Iris'));
    await tester.pumpAndSettle();
    expect(TelegramAccent.setting.current.value, TelegramAccent.iris.seed);
    await tester.tap(find.byTooltip('Custom color'));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.getCenter(find.byType(AlertDialog)));
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(
      TelegramAccent.setting.current.value,
      isNot(TelegramAccent.iris.seed),
    );
  });

  for (final platform in [
    TargetPlatform.macOS,
    TargetPlatform.windows,
    TargetPlatform.linux,
    TargetPlatform.android,
    TargetPlatform.iOS,
  ]) {
    testWidgets('desktop scrollbars and window inset on ${platform.name}', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final desktop =
          platform != TargetPlatform.android && platform != TargetPlatform.iOS;
      final theme = DesktopScrollBehavior.theme(TelegramPalette.light);
      if (desktop) {
        expect(theme!.thickness!.resolve({}), 6);
        expect(theme.thickness!.resolve({WidgetState.hovered}), 8);
        expect(theme.thumbVisibility!.resolve({}), isFalse);
        expect(
          theme.thumbColor!.resolve({WidgetState.hovered})!.a,
          greaterThan(theme.thumbColor!.resolve({})!.a),
        );
      } else {
        expect(theme, isNull);
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(scrollbarTheme: theme),
          scrollBehavior: const DesktopScrollBehavior(),
          builder: (context, child) => DesktopWindowFrame(
            child: DesktopZoom(initialPercent: 135, child: child!),
          ),
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ListView(children: const [SizedBox(height: 1200)]),
                ),
                SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: const [SizedBox(width: 1200)],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      expect(
        tester.getTopLeft(find.byType(Scaffold)).dy,
        platform == TargetPlatform.macOS ? 28 : 0,
      );
      expect(find.byType(Scrollbar), findsNWidgets(desktop ? 2 : 0));
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    });
  }
}

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_appearance.dart';
import 'package:komet/core/config/desktop_downloads.dart';
import 'package:komet/core/utils/file_download.dart';
import 'package:komet/core/utils/save_file_as.dart';
import 'package:komet/frontend/widgets/custom_notification.dart';
import 'package:komet/frontend/widgets/download_notifications.dart';
import 'package:komet/frontend/widgets/download_settings.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('narrow desktop download settings persist, cancel and reset', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final downloads = p.join('synthetic', 'Downloads');
    final custom = p.join(
      'synthetic',
      'custom',
      'very_long_synthetic_folder_for_narrow_panel',
    );
    String? selected = custom;
    final destination = DownloadDestination(
      systemDirectory: () async => Directory(downloads),
      directoryDialog: (_) async => selected,
      saveDialog: (_, _) async => null,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: TelegramPalette.dark),
        locale: const Locale('ru'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: DownloadSettings(destination: destination)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Папка для загрузок'), findsOneWidget);
    expect(find.text(p.join(downloads, 'Komet')), findsOneWidget);
    await tester.tap(find.text('Изменить'));
    await tester.pumpAndSettle();
    expect(find.text(custom), findsOneWidget);
    selected = null;
    await tester.tap(find.text('Изменить'));
    await tester.pumpAndSettle();
    expect(find.text(custom), findsOneWidget);
    await tester.tap(find.text('Спрашивать, куда сохранить каждый файл'));
    await tester.pumpAndSettle();
    expect(await DesktopDownloads.askEachTime.load(), isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(await DesktopDownloads.directory.load(), custom);
    await tester.tap(find.text('Сбросить'));
    await tester.pumpAndSettle();
    expect(await DesktopDownloads.directory.load(), isEmpty);
    expect(find.text(p.join(downloads, 'Komet')), findsOneWidget);
    expect(await DesktopDownloads.askEachTime.load(), isTrue);
  });

  testWidgets(
    'fallback notification includes the actual path',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          locale: Locale('ru'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(),
        ),
      );
      final context = tester.element(find.byType(Scaffold));
      const path = 'synthetic/Downloads/Komet/sample.report';
      notifyMediaSave(
        context,
        const MediaSaveResult.saved(path, usedFallback: true),
      );
      await tester.pump();
      expect(
        find.text('Выбранная папка недоступна. Файл сохранён в $path'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
    },
    variant: const TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets('cancellation is silent and opening errors are localized', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    notifyMediaSave(context, MediaSaveResult.cancelled);
    await tester.pump();
    expect(find.byType(CustomNotification), findsNothing);
    notifyFileOpen(context, FileDownloadResult.openFailed);
    await tester.pump();
    expect(find.text("Couldn't open the file"), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}

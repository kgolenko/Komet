import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/utils/media_cache.dart';
import 'package:komet/frontend/screens/profile/storage_usage_screen.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' as app;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _Paths extends PathProviderPlatform with MockPlatformInterfaceMixin {
  _Paths(this.path);
  final String path;

  @override
  Future<String?> getApplicationSupportPath() async => path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  tearDownAll(app.api.dispose);
  testWidgets('narrow storage pane confirms selective clearing', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final directory = Directory.systemTemp.createTempSync('synthetic_storage');
    addTearDown(() => directory.deleteSync(recursive: true));
    PathProviderPlatform.instance = _Paths(directory.path);
    late File photo;
    late File video;
    await tester.runAsync(() async {
      photo = await MediaCache.fileFor('sample.jpg');
      video = await MediaCache.fileFor('sample.mp4');
      await photo.writeAsBytes([1, 2]);
      await video.writeAsBytes([3]);
    });

    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 500 && finder.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(finder, findsOneWidget);
    }

    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: StorageUsageScreen(),
      ),
    );
    await waitFor(find.text('Clear cache · 3 B'));
    await tester.tap(find.text('Videos'));
    await tester.pump();
    final clear = find.text('Clear cache · 2 B');
    await tester.ensureVisible(clear);
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(photo.existsSync(), isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Clear cache'));
    await tester.pump();
    await waitFor(find.text('Freed 2 B'));
    await waitFor(find.text('Clear cache · 0 B'));
    expect(photo.existsSync(), isFalse);
    expect(video.existsSync(), isTrue);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}

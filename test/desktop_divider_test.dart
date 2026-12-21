import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/debug_test.dart';
import 'package:komet/core/storage/app_instance.dart';
import 'package:komet/frontend/widgets/adaptive_shell.dart';
import 'package:komet/frontend/widgets/desktop_zoom.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:komet/main.dart' show api;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'desktop divider clamps, persists and resets the list width',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final key = 'desktop_list_width${AppInstance.suffix}';
      DebugTest.enabled = true;
      addTearDown(() => DebugTest.enabled = false);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Future<void> resize(double width) async {
        tester.view.physicalSize = Size(width, 720);
        await tester.pump();
      }

      Future<void> open({int zoom = 100}) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: DesktopZoom(
              initialPercent: zoom,
              child: const AdaptiveShell(),
            ),
          ),
        );
        await tester.pump();
      }

      final divider = find.byWidgetPredicate(
        (widget) =>
            widget is MouseRegion &&
            widget.cursor == SystemMouseCursors.resizeColumn,
      );
      double width() => tester.getTopLeft(divider).dx;
      Future<void> drag(double distance) async {
        await tester.drag(
          divider,
          Offset(distance, 0),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
      }

      await resize(1200);
      await open();
      expect(width(), 380);
      await drag(-250);
      expect(width(), 280);
      await drag(450);
      expect(width(), 480);
      expect(prefs.getDouble(key), 480);
      await open();
      expect(width(), 480);
      await resize(900);
      expect(width(), 405);
      await resize(899);
      expect(divider, findsNothing);
      await resize(1200);
      expect(width(), 480);
      await tester.tap(divider, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tap(divider, kind: PointerDeviceKind.mouse);
      await tester.pump();
      expect(width(), 380);
      expect(prefs.getDouble(key), 380);
      await open(zoom: 125);
      expect(width(), closeTo(475, 0.01));
      await resize(900);
      expect(width(), closeTo(362.5, 0.01));
      await resize(850);
      expect(divider, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(kDoubleTapTimeout);
      await api.dispose();
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );
}

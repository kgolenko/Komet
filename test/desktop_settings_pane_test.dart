import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/widgets/adaptive_panes.dart';
import 'package:komet/frontend/widgets/desktop_settings_pane.dart';
import 'package:komet/frontend/widgets/desktop_shortcuts.dart';

void main() {
  testWidgets(
    'settings open alongside the list and survive a narrower window',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 700);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const _SettingsFixture());
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();

      final list = find.text('Notifications');
      final editor = find.byType(TextField);
      expect(tester.getRect(list).right, lessThan(tester.getRect(editor).left));
      await tester.enterText(editor, 'Draft setting');

      tester.view.physicalSize = const Size(640, 700);
      await tester.pumpAndSettle();
      expect(list, findsNothing);
      expect(tester.getSize(editor).width, 640);
      expect(find.text('Draft setting'), findsOneWidget);

      tester.view.physicalSize = const Size(1100, 700);
      await tester.pumpAndSettle();
      expect(list, findsOneWidget);
      expect(find.text('Draft setting'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'Escape follows the settings page stack before going back',
    (tester) async {
      var settingsCloses = 0;
      await tester.pumpWidget(
        _SettingsFixture(onClose: () => settingsCloses++),
      );
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exceptions'));
      await tester.pumpAndSettle();
      expect(find.text('Notification exceptions'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Notification exceptions'), findsNothing);
      expect(find.text('Exceptions'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Exceptions'), findsNothing);
      expect(find.text('Notifications'), findsOneWidget);
      expect(settingsCloses, 0);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      expect(settingsCloses, 1);
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );

  testWidgets(
    'choosing the next section replaces the previous settings stack',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1100, 700);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const _SettingsFixture());
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exceptions'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Security'));
      await tester.pumpAndSettle();
      expect(find.text('Security settings'), findsOneWidget);
      expect(find.text('Notification exceptions'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Security settings'), findsNothing);
      expect(find.text('Exceptions'), findsNothing);
      expect(find.text('Security'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.macOS}),
  );
  testWidgets(
    'mobile settings still push onto the main navigator',
    (tester) async {
      await tester.pumpWidget(const _SettingsFixture());
      await tester.tap(find.text('Notifications'));
      await tester.pumpAndSettle();

      final context = tester.element(find.byType(TextField));
      expect(
        Navigator.of(context),
        same(Navigator.of(context, rootNavigator: true)),
      );
      expect(find.text('Notifications'), findsNothing);
      Navigator.of(context).pop();
      await tester.pumpAndSettle();
      expect(find.text('Notifications'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );
}

class _SettingsFixture extends StatelessWidget {
  const _SettingsFixture({this.onClose});

  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final content = Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) => DesktopSettingsPane(
          active: true,
          builder: (context, pane, open) => AdaptivePanes(
            split:
                isDesktopPlatform &&
                DesktopSettingsPane.canSplit(constraints.maxWidth, 1),
            detailOpen: open,
            primaryWidth: 320,
            dividerWidth: 1,
            primary: Builder(
              builder: (context) => Column(
                children: [
                  TextButton(
                    onPressed: () => openSettingsSection<void>(
                      context,
                      (_) => const _Notifications(),
                    ),
                    child: const Text('Notifications'),
                  ),
                  TextButton(
                    onPressed: () => openSettingsSection<void>(
                      context,
                      (_) => const Scaffold(body: Text('Security settings')),
                    ),
                    child: const Text('Security'),
                  ),
                ],
              ),
            ),
            divider: const VerticalDivider(width: 1),
            detail: pane,
          ),
        ),
      ),
    );
    final close = onClose;
    return MaterialApp(
      home: close == null
          ? content
          : DesktopEscapeScope(onDismiss: close, child: content),
    );
  }
}

class _Notifications extends StatelessWidget {
  const _Notifications();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          const TextField(),
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    const Scaffold(body: Text('Notification exceptions')),
              ),
            ),
            child: const Text('Exceptions'),
          ),
        ],
      ),
    );
  }
}

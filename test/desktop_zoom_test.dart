import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/widgets/chat_menu_overlay.dart';
import 'package:komet/frontend/widgets/desktop_zoom.dart';
import 'package:komet/frontend/widgets/overlay_coordinates.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _targetKey = ValueKey('zoom target');

Future<void> _pumpApp(
  WidgetTester tester, {
  int initialPercent = 100,
  VoidCallback? onTap,
}) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (context, child) =>
          DesktopZoom(initialPercent: initialPercent, child: child!),
      home: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: const SizedBox(key: _targetKey, width: 100, height: 40),
            ),
            const TextField(autofocus: true),
          ],
        ),
      ),
    ),
  );
  await tester.pump();
}

double _screenWidth(WidgetTester tester) =>
    MediaQuery.sizeOf(tester.element(find.byKey(_targetKey))).width;

Future<bool> _sendMenuCommand(WidgetTester tester, String method) async {
  final reply = await tester.binding.defaultBinaryMessenger
      .handlePlatformMessage(
        'ru.komet.app/desktop_menu',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
        null,
      );
  await tester.pump();
  if (reply == null) return false;
  const StandardMethodCodec().decodeEnvelope(reply);
  return true;
}

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  LogicalKeyboardKey modifier = LogicalKeyboardKey.metaLeft,
  bool shift = false,
  String? character,
}) async {
  await tester.sendKeyDownEvent(modifier);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key, character: character);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(modifier);
  await tester.pump();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final macOS = TargetPlatformVariant({TargetPlatform.macOS});

  testWidgets('zoom relayouts the viewport and scales pointer targets', (
    tester,
  ) async {
    var taps = 0;
    await _pumpApp(tester, onTap: () => taps++);

    await _press(tester, LogicalKeyboardKey.equal, character: '=');
    expect(_screenWidth(tester), 1200);

    await _press(tester, LogicalKeyboardKey.equal, shift: true, character: '+');
    expect(_screenWidth(tester), closeTo(1200 / 1.05, 0.01));
    expect(
      DesktopZoom.windowWidthOf(tester.element(find.byKey(_targetKey))),
      1200,
    );
    final target = tester.renderObject<RenderBox>(find.byKey(_targetKey));
    expect(globalBoxRect(target).width, closeTo(105, 0.01));
    await tester.tapAt(const Offset(103, 20));
    expect(taps, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(DesktopZoom.preferenceKey), 105);

    await _press(tester, LogicalKeyboardKey.minus, character: '-');
    expect(_screenWidth(tester), 1200);
  }, variant: macOS);

  testWidgets('stored zoom resets to actual size with Command zero', (
    tester,
  ) async {
    await _pumpApp(tester, initialPercent: 125);
    expect(_screenWidth(tester), 960);

    await _press(tester, LogicalKeyboardKey.digit0);
    expect(_screenWidth(tester), 1200);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt(DesktopZoom.preferenceKey), 100);
  }, variant: macOS);

  testWidgets('macOS menu commands use the saved desktop zoom', (tester) async {
    await _pumpApp(tester, initialPercent: 125);
    final prefs = await SharedPreferences.getInstance();

    expect(await _sendMenuCommand(tester, 'zoomIn'), isTrue);
    expect(_screenWidth(tester), closeTo(1200 / 1.3, 0.01));
    expect(prefs.getInt(DesktopZoom.preferenceKey), 130);

    expect(await _sendMenuCommand(tester, 'zoomOut'), isTrue);
    expect(_screenWidth(tester), 960);
    expect(prefs.getInt(DesktopZoom.preferenceKey), 125);

    expect(await _sendMenuCommand(tester, 'resetZoom'), isTrue);
    expect(_screenWidth(tester), 1200);
    expect(prefs.getInt(DesktopZoom.preferenceKey), 100);

    await tester.pumpWidget(const SizedBox.shrink());
    expect(await _sendMenuCommand(tester, 'zoomIn'), isFalse);
    expect(prefs.getInt(DesktopZoom.preferenceKey), 100);
  }, variant: macOS);

  testWidgets('macOS Preferences opens settings after replacing the root', (
    tester,
  ) async {
    var settingsOpened = 0;
    await tester.pumpWidget(const DesktopZoom(child: SizedBox.shrink()));
    await tester.pumpWidget(
      DesktopZoom(
        key: const ValueKey('replacement'),
        onOpenSettings: () => settingsOpened++,
        child: const SizedBox.shrink(),
      ),
    );

    expect(await _sendMenuCommand(tester, 'openSettings'), isTrue);
    expect(settingsOpened, 1);
  }, variant: macOS);

  testWidgets(
    'Windows uses Control and supports the numeric keypad',
    (tester) async {
      await _pumpApp(tester);

      expect(await _sendMenuCommand(tester, 'zoomIn'), isFalse);
      await _press(tester, LogicalKeyboardKey.numpadAdd, character: '+');
      expect(_screenWidth(tester), 1200);
      await _press(
        tester,
        LogicalKeyboardKey.numpadAdd,
        modifier: LogicalKeyboardKey.controlLeft,
        character: '+',
      );
      expect(_screenWidth(tester), closeTo(1200 / 1.05, 0.01));
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets('global anchors map into the scaled overlay', (tester) async {
    await _pumpApp(tester, initialPercent: 125);
    final target = find.byKey(_targetKey);
    final box = tester.renderObject<RenderBox>(target);
    final overlay = Overlay.of(tester.element(target), rootOverlay: true);
    final globalRect = globalBoxRect(box);

    expect(globalRect.size, const Size(125, 50));
    expect(overlayLocalRect(overlay, globalRect).size, const Size(100, 40));
    expect(overlayLocalPoint(overlay, globalRect.center), const Offset(50, 20));

    showChatMenu(
      context: tester.element(target),
      anchorRect: globalRect,
      items: const [ChatMenuItem(icon: Icons.copy, label: 'Copy')],
    );
    await tester.pumpAndSettle();
    final popup = find.byWidgetPredicate(
      (widget) => widget is Material && widget.elevation == 12,
    );
    expect(tester.getTopLeft(popup).dy, closeTo(globalRect.bottom + 7.5, 0.01));
  }, variant: macOS);
}

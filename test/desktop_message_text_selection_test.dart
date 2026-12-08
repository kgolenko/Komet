import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/app_message_actions_style.dart';
import 'package:komet/frontend/widgets/desktop_message_text_gesture.dart';
import 'package:komet/frontend/widgets/message_actions_overlay.dart';
import 'package:komet/frontend/widgets/selectable_message_text.dart';
import 'package:komet/l10n/app_localizations.dart';

void main() {
  testWidgets('mouse drag selects a fragment before the first frame', (
    tester,
  ) async {
    final fixture = _SelectionFixture();
    await tester.pumpWidget(fixture.build());

    final text = tester.getTopLeft(find.text(_SelectionFixture.text));
    final mouse = await tester.startGesture(
      text + const Offset(0, 10),
      kind: PointerDeviceKind.mouse,
    );
    await mouse.moveTo(text + const Offset(40, 10));
    await mouse.up();
    await tester.pumpAndSettle();

    expect(fixture.controller.selectedText, 'one ');
    expect(fixture.taps, 0);
  });

  testWidgets('double and triple mouse clicks select a word and paragraph', (
    tester,
  ) async {
    final fixture = _SelectionFixture();
    await tester.pumpWidget(fixture.build());

    final point =
        tester.getTopLeft(find.text(_SelectionFixture.text)) +
        const Offset(51, 10);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, 'two');

    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, 'one two three');

    await tester.tapAt(const Offset(1, 1), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, isNull);
  });

  testWidgets('scaled messages copy the highlighted fragment from the menu', (
    tester,
  ) async {
    String? clipboard;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map<Object?, Object?>)['text'] as String;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final fixture = _SelectionFixture(scale: 1.5);
    await tester.pumpWidget(fixture.build());
    final point =
        tester.getTopLeft(find.text(_SelectionFixture.text)) +
        const Offset(76.5, 15);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, 'two');

    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Copy'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(clipboard, 'two');
    expect(fixture.controller.selectedText, 'two');

    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select all'), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, _SelectionFixture.text);
    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('the controller leaves restricted text out of the clipboard', (
    tester,
  ) async {
    final fixture = _SelectionFixture(allowCopy: false);
    await tester.pumpWidget(fixture.build());

    final point =
        tester.getTopLeft(find.text(_SelectionFixture.text)) +
        const Offset(51, 10);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.tapAt(point, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(fixture.controller.selectedText, 'two');
    expect(fixture.controller.copy(), isFalse);

    await tester.tapAt(
      point,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Copy'), findsNothing);
    expect(find.text('Select all'), findsOneWidget);
  });
}

class _SelectionFixture {
  static const text = 'one two three\nfour five';

  _SelectionFixture({this.scale = 1, this.allowCopy = true});

  final double scale;
  final bool allowCopy;
  final controller = MessageTextSelectionController();
  final selection = ValueNotifier<MessageTextSelectionRequest?>(null);
  final drag = ValueNotifier<MessageTextSelectionDrag>((
    position: null,
    active: false,
  ));
  int taps = 0;

  void _openMenu(BuildContext context, Offset point) {
    final actions = MessageActionsController();
    showMessageActions(
      context: context,
      tapPoint: point,
      originRect: Rect.fromLTWH(point.dx, point.dy, 120, 30),
      isMe: false,
      messageText: text,
      copyText: controller.selectedText ?? text,
      allowCopy: allowCopy,
      allowDelete: false,
      controller: actions,
      style: MessageActionsStyle.list,
      interaction: MessageActionsInteraction.click,
      onDispose: actions.dispose,
      onSelectAllText: controller.selectAll,
      tapRegionGroup: controller,
    );
  }

  Widget build() => MaterialApp(
    theme: ThemeData(splashFactory: NoSplash.splashFactory),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: Center(
        child: DesktopMessageTextGesture(
          enabled: () => true,
          onStart: (event, area, granularity) {
            drag.value = (position: null, active: true);
            selection.value = MessageTextSelectionRequest(
              id: 'synthetic-message',
              position: event.position,
              granularity: granularity,
              area: area,
            );
          },
          onUpdate: (value) => drag.value = value,
          onTextTap: () {
            taps++;
            selection.value = null;
          },
          child: Transform.scale(
            scale: scale,
            child: SelectableTextHitArea(
              child: ValueListenableBuilder<MessageTextSelectionRequest?>(
                valueListenable: selection,
                child: const Text(text, style: TextStyle(fontSize: 10)),
                builder: (context, request, child) => GestureDetector(
                  onSecondaryTapDown: (details) =>
                      _openMenu(context, details.globalPosition),
                  child: request == null
                      ? child!
                      : SelectableMessageText(
                          key: ObjectKey(request),
                          initialGlobalPosition: request.position,
                          granularity: request.granularity,
                          showHandles: false,
                          allowCopy: allowCopy,
                          controller: controller,
                          dragPosition: drag,
                          onExit: () => selection.value = null,
                          child: child!,
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

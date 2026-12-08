import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/widgets/desktop_app_tabs.dart';
import 'package:komet/frontend/widgets/desktop_chat_details.dart';
import 'package:komet/frontend/widgets/desktop_detail_pane.dart';

void main() {
  final macOS = TargetPlatformVariant({TargetPlatform.macOS});

  testWidgets('chat details open beside the chat and keep state on resize', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
      final paneKey = GlobalKey<DesktopDetailPaneState>();

    await tester.pumpWidget(
      MaterialApp(
        home: DesktopChatDetails(
            paneKey: paneKey,
          active: true,
          chat: Scaffold(
            body: Builder(
              builder: (context) => Column(
                children: [
                  const TextField(key: ValueKey('chat draft')),
                  TextButton(
                    onPressed: () =>
                        DesktopDetailPane.maybeOf(
                          context,
                          DesktopDetailKind.chatInfo,
                        )!.open(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                const Scaffold(body: Text('Chat files')),
                          ),
                        ),
                    child: const Text('Chat info'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final draft = find.byKey(const ValueKey('chat draft'));
    await tester.enterText(draft, 'Synthetic draft');
    await tester.tap(find.text('Chat info'));
    await tester.pumpAndSettle();
    expect(find.text('Chat files'), findsOneWidget);
    expect(
      tester.getRect(draft).right,
      lessThan(tester.getRect(find.text('Chat files')).left),
    );

    tester.view.physicalSize = const Size(600, 700);
    await tester.pumpAndSettle();
    expect(draft, findsNothing);
    expect(find.text('Chat files'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Chat files'), findsNothing);
    expect(find.text('Synthetic draft'), findsOneWidget);

      await tester.tap(find.text('Chat info'));
      await tester.pumpAndSettle();
      expect(paneKey.currentState?.isOpen, isTrue);
      paneKey.currentState?.close();
      await tester.pumpAndSettle();
      expect(find.text('Synthetic draft'), findsOneWidget);
  }, variant: macOS);

  testWidgets('desktop builds each tab on demand and mutes inactive tickers', (
    tester,
  ) async {
    final selected = ValueNotifier(0);
    addTearDown(selected.dispose);
    final mounts = <int>[];

    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<int>(
          valueListenable: selected,
          builder: (context, index, _) => DesktopAppTabs(
            index: index,
            tabs: [
              for (var tab = 0; tab < 4; tab++)
                (_) => _TabFixture(tab: tab, onMount: () => mounts.add(tab)),
            ],
          ),
        ),
      ),
    );
    expect(mounts, [0]);
    selected.value = 3;
    await tester.pumpAndSettle();
    expect(mounts, [0, 3]);

    final first = find.byWidgetPredicate(
      (widget) => widget is _TabFixture && widget.tab == 0,
      skipOffstage: false,
    );
    expect(TickerMode.valuesOf(tester.element(first)).enabled, isFalse);
    selected.value = 0;
    await tester.pumpAndSettle();
    expect(mounts, [0, 3]);
    expect(TickerMode.valuesOf(tester.element(first)).enabled, isTrue);
  }, variant: macOS);
}

class _TabFixture extends StatefulWidget {
  const _TabFixture({required this.tab, required this.onMount});

  final int tab;
  final VoidCallback onMount;

  @override
  State<_TabFixture> createState() => _TabFixtureState();
}

class _TabFixtureState extends State<_TabFixture> {
  @override
  void initState() {
    super.initState();
    widget.onMount();
  }

  @override
  Widget build(BuildContext context) => Text('Tab ${widget.tab}');
}

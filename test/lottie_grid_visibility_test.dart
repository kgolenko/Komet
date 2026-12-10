import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/widgets/lottie_image.dart';
import 'package:lottie/lottie.dart';

void main() {
  testWidgets(
    'only six visible cells play and scrolling releases their slots',
    (tester) async {
      final scrolling = ValueNotifier(false);
      final controller = ScrollController();
      addTearDown(scrolling.dispose);
      addTearDown(controller.dispose);

      Widget grid({bool enabled = true}) => MaterialApp(
        home: TickerMode(
          enabled: enabled,
          child: Center(
            child: SizedBox(
              width: 400,
              height: 200,
              child: LottieScrollScope(
                isScrolling: scrolling,
                child: GridView.builder(
                  controller: controller,
                  scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                  ),
                  itemCount: 40,
                  itemBuilder: (_, index) => LottiePlayer(
                    key: ValueKey(index),
                    lottieUrl: 'https://example.test/$index.json',
                    size: 48,
                    shimmer: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      Finder playback(int index) => find.descendant(
        of: find.byKey(ValueKey(index)),
        matching: find.byType(LottieBuilder),
      );

      await tester.pumpWidget(grid());
      await tester.pump();
      expect(
        tester
            .widgetList<LottieBuilder>(find.byType(LottieBuilder))
            .where((widget) => widget.animate == true),
        hasLength(6),
      );
      expect(playback(0), findsOneWidget);
      expect(tester.widget<LottieBuilder>(playback(7)).animate, isFalse);
      expect(playback(20), findsNothing);

      controller.jumpTo(500);
      await tester.pump();
      await tester.pump();
      expect(
        tester
            .widgetList<LottieBuilder>(find.byType(LottieBuilder))
            .where((widget) => widget.animate == true),
        hasLength(6),
      );
      expect(playback(0), findsNothing);
      expect(playback(20), findsOneWidget);

      await tester.pumpWidget(grid(enabled: false));
      await tester.pump();
      expect(find.byType(LottieBuilder), findsNothing);
    },
  );

  testWidgets(
    'a cached list cell releases playback when it leaves the viewport',
    (tester) async {
      final controller = ScrollController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 100,
              height: 100,
              child: ListView.builder(
                controller: controller,
                itemExtent: 100,
                scrollCacheExtent: const ScrollCacheExtent.pixels(200),
                itemCount: 3,
                itemBuilder: (_, index) => LottiePlayer(
                  key: ValueKey(index),
                  lottieUrl: 'https://example.test/list-$index.json',
                  size: 48,
                  shimmer: false,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      Finder playback(int index) => find.descendant(
        of: find.byKey(ValueKey(index), skipOffstage: false),
        matching: find.byType(LottieBuilder, skipOffstage: false),
        skipOffstage: false,
      );
      expect(playback(0), findsOneWidget);

      controller.jumpTo(100);
      await tester.pump();
      await tester.pump();
      expect(
        find.byKey(const ValueKey(0), skipOffstage: false),
        findsOneWidget,
      );
      expect(playback(0), findsNothing);
      expect(playback(1), findsOneWidget);
    },
  );
}

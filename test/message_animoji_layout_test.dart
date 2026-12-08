import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/media/rlottie/rlottie_engine.dart';
import 'package:komet/core/utils/text_format.dart';
import 'package:komet/frontend/widgets/formatted_message_text.dart';
import 'package:komet/frontend/widgets/lottie_image.dart';

void main() {
  final libraryPath = Platform.environment['RLOTTIE_LIB'];

  testWidgets(
    'inline native animoji supports intrinsic text layout',
    (tester) async {
      RlottieEngine.debugLibraryPath = libraryPath;
      expect(RlottieEngine.instance.available, isTrue);

      final held = ValueNotifier(true);
      addTearDown(held.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: LottieHoldScope(
              isHeld: held,
              child: const IntrinsicHeight(
                child: FormattedMessageText(
                  text: 'Test 🙂',
                  ranges: [
                    FormatRange(
                      format: TextFormat.animoji,
                      start: 5,
                      length: 2,
                      attributes: {
                        'animojiLottieUrl':
                            'https://example.invalid/animoji.json',
                      },
                    ),
                  ],
                  style: TextStyle(fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.byType(LottiePlayer), findsOneWidget);
    },
    skip: libraryPath == null,
  );
}

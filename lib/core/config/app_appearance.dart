import 'package:flutter/material.dart';

import 'app_bubble_behavior.dart';
import 'app_bubble_shape.dart';
import 'app_chat_chrome.dart';
import 'app_composer_background.dart';
import 'app_composer_style.dart';
import 'app_fonts.dart';
import 'app_visual_style.dart';

abstract final class AppAppearance {
  static ChatChromeStyle get chatChrome => AppVisualStyle.isTelegram
      ? ChatChromeStyle.color
      : AppChatChrome.current.value;

  static ComposerStyle get composerStyle => AppVisualStyle.isTelegram
      ? ComposerStyle.materialYou
      : AppComposerStyle.current.value;

  static ComposerBackground get composerBackground => AppVisualStyle.isTelegram
      ? ComposerBackground.standard
      : AppComposerBackground.current.value;

  static BubbleStyle get bubbleStyle => AppVisualStyle.isTelegram
      ? BubbleStyle.mobile
      : AppBubbleShape.current.value;

  static BubbleBehavior get bubbleBehavior => AppVisualStyle.isTelegram
      ? BubbleBehavior.mutable
      : AppBubbleBehavior.current.value;

  static ColorScheme amoled(ColorScheme base) => base.copyWith(
    surface: Colors.black,
    surfaceContainerLowest: Colors.black,
    surfaceContainerLow: const Color(0xFF080808),
    surfaceContainer: const Color(0xFF101010),
    surfaceContainerHigh: const Color(0xFF161616),
    surfaceContainerHighest: const Color(0xFF1C1C1C),
  );

  static String fontId(String configured) =>
      AppVisualStyle.isTelegram ? AppFonts.fallback.id : configured;
}

abstract final class TelegramPalette {
  static final light = ColorScheme.fromSeed(seedColor: const Color(0xFF3390EC))
      .copyWith(
        primary: const Color(0xFF3390EC),
        onPrimary: Colors.white,
        surface: Colors.white,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFF2F6F9),
        surfaceContainer: const Color(0xFFF0F2F5),
        surfaceContainerHigh: const Color(0xFFEBF0F4),
        surfaceContainerHighest: const Color(0xFFE6EBF0),
        onSurface: const Color(0xFF101820),
        onSurfaceVariant: const Color(0xFF697B89),
        outline: const Color(0xFF718390),
        outlineVariant: const Color(0xFFDCE3E8),
      );

  static final dark =
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF6AB2F2),
        brightness: Brightness.dark,
      ).copyWith(
        primary: const Color(0xFF6AB2F2),
        onPrimary: Colors.white,
        surface: const Color(0xFF17212B),
        surfaceContainerLowest: const Color(0xFF0E1621),
        surfaceContainerLow: const Color(0xFF182533),
        surfaceContainer: const Color(0xFF202E3C),
        surfaceContainerHigh: const Color(0xFF243442),
        surfaceContainerHighest: const Color(0xFF2B3C4B),
        onSurface: const Color(0xFFF5F8FA),
        onSurfaceVariant: const Color(0xFF9CAEBF),
        outline: const Color(0xFF8C9EAE),
        outlineVariant: const Color(0xFF283746),
      );

  static Color bubble(ColorScheme cs, bool outgoing) =>
      cs.brightness == Brightness.dark
      ? outgoing
            ? const Color(0xFF2B5278)
            : const Color(0xFF182533)
      : outgoing
      ? const Color(0xFFEFFDDE)
      : Colors.white;

  static LinearGradient wallpaper(ColorScheme cs) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: cs.brightness == Brightness.dark
        ? [cs.surfaceContainerLowest, cs.surface, cs.surfaceContainerLowest]
        : const [Color(0xFFD7E9DB), Color(0xFFE4EDD3), Color(0xFFC4DFDA)],
  );
}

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
  static const _lightAccent = Color(0xFF3390EC);
  static const _darkAccent = Color(0xFF6AB3F2);
  static const _darkBlue = Color(0xFF2B5278);
  static const _incoming = Color(0xFF182533);

  static final light = ColorScheme.fromSeed(seedColor: _lightAccent).copyWith(
    primary: _lightAccent,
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
        seedColor: _darkAccent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: _darkAccent,
        onPrimary: Colors.white,
        surface: const Color(0xFF17212B),
        surfaceContainerLowest: const Color(0xFF0F1521),
        surfaceContainerLow: _incoming,
        surfaceContainer: const Color(0xFF24303D),
        surfaceContainerHigh: const Color(0xFF202B37),
        surfaceContainerHighest: const Color(0xFF2B3C4B),
        onSurface: const Color(0xFFF5F5F5),
        onSurfaceVariant: const Color(0xFF7E91A4),
        outline: const Color(0xFF8696A8),
        outlineVariant: const Color(0xFF0C151F),
      );

  static Color selectedChat(ColorScheme cs) =>
      cs.brightness == Brightness.dark ? _darkBlue : const Color(0xFF419FD9);

  static ColorScheme activeRow(ColorScheme cs) => cs.copyWith(
    onSurface: cs.onPrimary,
    onSurfaceVariant: cs.onPrimary,
    outline: cs.onPrimary,
    outlineVariant: cs.onPrimary,
    primary: cs.onPrimary,
    onPrimary: selectedChat(cs),
    error: cs.onPrimary,
  );

  static Color compose(ColorScheme cs) =>
      cs.brightness == Brightness.dark ? const Color(0xFF3A7BD5) : cs.primary;

  static Color badge(ColorScheme cs, {required bool muted}) {
    if (!muted) return compose(cs);
    return cs.brightness == Brightness.dark
        ? const Color(0xFF3E546A)
        : const Color(0xFF9EADB8);
  }

  static Color bubble(ColorScheme cs, bool outgoing) =>
      cs.brightness == Brightness.dark
      ? outgoing
            ? _darkBlue
            : _incoming
      : outgoing
      ? const Color(0xFFEFFDDE)
      : cs.surface;

  static Color bubbleText(ColorScheme cs, bool outgoing) =>
      outgoing && cs.brightness == Brightness.dark
      ? const Color(0xFFE5ECF2)
      : cs.onSurface;

  static Color bubbleTime(ColorScheme cs, bool outgoing) =>
      cs.brightness == Brightness.dark
      ? outgoing
            ? const Color(0xFF7EA8D3)
            : const Color(0xFF6D7F8F)
      : outgoing
      ? const Color(0xFF659555)
      : cs.outline;

  static Color receipt(ColorScheme cs) => cs.brightness == Brightness.dark
      ? const Color(0xFF6ABDFC)
      : const Color(0xFF4FAE4E);

  static LinearGradient wallpaper(ColorScheme cs) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: cs.brightness == Brightness.dark
        ? [cs.surfaceContainerLowest, cs.surfaceContainerLowest]
        : const [Color(0xFFD7E9DB), Color(0xFFE4EDD3), Color(0xFFC4DFDA)],
  );
}

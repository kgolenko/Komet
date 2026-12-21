import 'package:flutter/material.dart';

import 'app_accent.dart';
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
  static final light = scheme(TelegramAccent.harbor.seed, Brightness.light);
  static final dark = scheme(TelegramAccent.harbor.seed, Brightness.dark);

  static ColorScheme scheme(Color seed, Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final accent = HSLColor.fromColor(seed).withAlpha(1);
    var primary = accent.withLightness(dark ? 0.73 : 0.39).toColor();
    final target = dark ? Colors.white : Colors.black;
    while (dark
        ? primary.computeLuminance() < 0.47
        : primary.computeLuminance() > 0.115) {
      primary = Color.lerp(primary, target, 0.05)!;
    }
    final surface = dark ? const Color(0xFF17212B) : Colors.white;
    final incoming = dark ? const Color(0xFF182533) : Colors.white;
    final text = dark ? const Color(0xFFF5F5F5) : const Color(0xFF101820);
    final secondaryText = dark
        ? const Color(0xFFB1BFCF)
        : const Color(0xFF526371);
    return base.copyWith(
      primary: primary,
      onPrimary: dark ? const Color(0xFF101820) : Colors.white,
      primaryContainer: !dark && seed == TelegramAccent.harbor.seed
          ? const Color(0xFFEFFDDE)
          : Color.lerp(incoming, primary, dark ? 0.20 : 0.11),
      onPrimaryContainer: text,
      surface: surface,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: dark ? const Color(0xFF0F1521) : surface,
      surfaceContainerLow: dark ? incoming : const Color(0xFFF7F8FA),
      surfaceContainer: dark
          ? const Color(0xFF24303D)
          : const Color(0xFFF1F3F5),
      surfaceContainerHigh: dark
          ? const Color(0xFF202B37)
          : const Color(0xFFEDEFF2),
      surfaceContainerHighest: dark
          ? const Color(0xFF2B3C4B)
          : const Color(0xFFE7EBEF),
      onSurface: text,
      onSurfaceVariant: secondaryText,
      outline: secondaryText,
      outlineVariant: dark ? const Color(0xFF354453) : const Color(0xFFDCE3E8),
    );
  }

  static Color selectedChat(ColorScheme cs) => cs.brightness == Brightness.dark
      ? Color.lerp(Colors.black, cs.primary, 0.45)!
      : cs.primary;

  static ColorScheme activeRow(ColorScheme cs) => cs.copyWith(
    onSurface: Colors.white,
    onSurfaceVariant: Colors.white,
    outline: Colors.white,
    outlineVariant: Colors.white,
    primary: Colors.white,
    onPrimary: selectedChat(cs),
    error: Colors.white,
  );

  static Color compose(ColorScheme cs) => cs.primary;

  static Color badge(ColorScheme cs, {required bool muted}) =>
      muted ? cs.onSurfaceVariant : cs.primary;

  static Color bubble(ColorScheme cs, bool outgoing) => outgoing
      ? cs.primaryContainer
      : cs.brightness == Brightness.dark
      ? cs.surfaceContainerLow
      : cs.surface;

  static Color bubbleText(ColorScheme cs, bool outgoing) =>
      outgoing ? cs.onPrimaryContainer : cs.onSurface;

  static Color bubbleTime(ColorScheme cs, bool outgoing) =>
      outgoing ? cs.primary : cs.onSurfaceVariant;

  static Color receipt(ColorScheme cs) => cs.primary;

  static LinearGradient wallpaper(ColorScheme cs) => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: cs.brightness == Brightness.dark
        ? [cs.surfaceContainerLowest, cs.surfaceContainerLowest]
        : const [Color(0xFFD7E9DB), Color(0xFFE4EDD3), Color(0xFFC4DFDA)],
  );
}

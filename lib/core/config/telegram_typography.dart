import 'package:flutter/material.dart';

abstract final class TelegramTypography {
  static TextStyle _style(
    double size,
    double line,
    FontWeight weight, {
    bool numeric = false,
  }) => TextStyle(
    fontSize: size,
    height: line / size,
    fontWeight: weight,
    letterSpacing: 0,
    fontVariations: [FontVariation.opticalSize(size)],
    fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null,
  );

  static final chatTitle = _style(17, 21, FontWeight.w600);
  static final chatName = _style(15, 18, FontWeight.w600);
  static final preview = _style(14, 17, FontWeight.w400);
  static final time = _style(12, 15, FontWeight.w400, numeric: true);
  static final message = _style(16, 21, FontWeight.w400);
  static final caption = _style(15, 20, FontWeight.w400);
  static final bubbleTime = _style(11, 14, FontWeight.w400, numeric: true);
  static final counter = _style(11, 13, FontWeight.w600, numeric: true);
  static final sender = _style(13, 16, FontWeight.w500);
  static final settingsTitle = _style(18, 23, FontWeight.w600);
  static final section = _style(16, 20, FontWeight.w600);

  static ThemeData apply(ThemeData base) =>
      base.copyWith(textTheme: _theme(base.textTheme));

  static TextTheme _theme(TextTheme base) => base.copyWith(
    titleLarge: base.titleLarge?.merge(settingsTitle),
    titleMedium: base.titleMedium?.merge(section),
    titleSmall: base.titleSmall?.merge(chatName),
    bodyLarge: base.bodyLarge?.merge(message),
    bodyMedium: base.bodyMedium?.merge(preview),
    bodySmall: base.bodySmall?.merge(time),
    labelMedium: base.labelMedium?.merge(sender),
    labelSmall: base.labelSmall?.merge(counter),
  );
}

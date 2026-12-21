import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../utils/tiled_svg.dart';
import '../utils/wallpaper_pattern.dart';

@immutable
class ChatWallpaperTheme {
  final String id;
  final WallpaperPattern? motif;
  final List<Color>? lightColors;
  final List<Color> colors;
  final AlignmentGeometry begin;
  final AlignmentGeometry end;
  final String? pattern;
  final Color patternColor;
  final double patternOpacity;
  final double tileSize;
  final bool dark;

  const ChatWallpaperTheme({
    required this.id,
    this.motif,
    this.lightColors,
    required this.colors,
    this.begin = Alignment.topLeft,
    this.end = Alignment.bottomRight,
    this.pattern,
    this.patternColor = Colors.white,
    this.patternOpacity = 0.1,
    this.tileSize = 130,
    this.dark = true,
  });

  String label(AppLocalizations l10n) => switch (id) {
    'orbit' => l10n.wallpaperOrbit,
    'tide' => l10n.wallpaperTide,
    'facet' => l10n.wallpaperFacet,
    'ocean' => l10n.wallpaperOcean,
    'sunset' => l10n.wallpaperSunset,
    'lavender' => l10n.wallpaperLavender,
    'mint' => l10n.wallpaperMint,
    'graphite' => l10n.wallpaperGraphite,
    'sky' => l10n.wallpaperSky,
    'peach' => l10n.wallpaperPeach,
    'forest' => l10n.wallpaperForest,
    'grape' => l10n.wallpaperGrape,
    'night' => l10n.wallpaperNight,
    'rose' => l10n.wallpaperRose,
    'amber' => l10n.wallpaperAmber,
    _ => l10n.wallpaperDefault,
  };

  Gradient get gradient =>
      LinearGradient(colors: colors, begin: begin, end: end);

  Color get bubbleTint => colors.first;

  Widget buildBackground({double intensity = 0.45, double blur = 0}) =>
      _ChatWallpaperThemeView(theme: this, intensity: intensity, blur: blur);

  Widget buildPreview() =>
      _ChatWallpaperThemeView(theme: this, tileScale: 0.42);
}

class _ChatWallpaperThemeView extends StatelessWidget {
  final ChatWallpaperTheme theme;
  final double tileScale;

  final double intensity;
  final double blur;

  const _ChatWallpaperThemeView({
    required this.theme,
    this.tileScale = 1,
    this.intensity = 0.45,
    this.blur = 0,
  });

  @override
  Widget build(BuildContext context) {
    final motif = theme.motif;
    if (motif != null) {
      final dark = Theme.of(context).brightness == Brightness.dark;
      return WallpaperPatternView(
        motif: motif,
        colors: dark ? theme.colors : theme.lightColors!,
        ink: dark ? Colors.white : const Color(0xff193854),
        intensity: intensity,
        blur: blur,
        scale: tileScale,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(decoration: BoxDecoration(gradient: theme.gradient)),
        if (theme.pattern != null)
          TiledSvgPattern(
            asset: theme.pattern!,
            color: theme.patternColor,
            opacity: theme.patternOpacity,
            tileSize: theme.tileSize * tileScale,
          ),
      ],
    );
  }
}

const String _kPatternDir = 'assets/wallpapers/patterns';

const defaultChatWallpaper = ChatWallpaperTheme(
  id: 'orbit',
  motif: WallpaperPattern.orbit,
  colors: [Color(0xff101927), Color(0xff172a38), Color(0xff11202c)],
  lightColors: [Color(0xffd4e8df), Color(0xffe6edd6), Color(0xffc6e1dd)],
);

const List<ChatWallpaperTheme> kChatWallpaperThemes = <ChatWallpaperTheme>[
  defaultChatWallpaper,
  ChatWallpaperTheme(
    id: 'tide',
    motif: WallpaperPattern.tide,
    colors: [Color(0xff102329), Color(0xff173533), Color(0xff142232)],
    lightColors: [Color(0xffd8eef2), Color(0xffc7e6df), Color(0xffd6e4f0)],
  ),
  ChatWallpaperTheme(
    id: 'facet',
    motif: WallpaperPattern.facet,
    colors: [Color(0xff201e34), Color(0xff32283b), Color(0xff1b2134)],
    lightColors: [Color(0xffe5e1f1), Color(0xfff2dfdc), Color(0xffdedff2)],
  ),
  ChatWallpaperTheme(
    id: 'ocean',
    colors: [Color(0xFF2A7B9B), Color(0xFF57C1EB), Color(0xFF246FA8)],
    pattern: '$_kPatternDir/bubbles.svg',
    patternOpacity: 0.1,
  ),
  ChatWallpaperTheme(
    id: 'sunset',
    colors: [Color(0xFFFF7E5F), Color(0xFFFEB47B)],
    pattern: '$_kPatternDir/hearts.svg',
    patternOpacity: 0.12,
  ),
  ChatWallpaperTheme(
    id: 'lavender',
    colors: [Color(0xFF9D50BB), Color(0xFF6E48AA)],
    pattern: '$_kPatternDir/stars.svg',
    patternOpacity: 0.11,
  ),
  ChatWallpaperTheme(
    id: 'mint',
    colors: [Color(0xFF43E97B), Color(0xFF38F9D7)],
    pattern: '$_kPatternDir/plus.svg',
    patternColor: Colors.black,
    patternOpacity: 0.06,
    tileSize: 66,
    dark: false,
  ),
  ChatWallpaperTheme(
    id: 'graphite',
    colors: [Color(0xFF232526), Color(0xFF414345)],
    pattern: '$_kPatternDir/plus.svg',
    patternOpacity: 0.06,
    tileSize: 66,
  ),
  ChatWallpaperTheme(
    id: 'sky',
    colors: [Color(0xFF2193B0), Color(0xFF6DD5ED)],
    pattern: '$_kPatternDir/planes.svg',
    patternOpacity: 0.11,
  ),
  ChatWallpaperTheme(
    id: 'peach',
    colors: [Color(0xFFFFD3A5), Color(0xFFFD6585)],
    pattern: '$_kPatternDir/rings.svg',
    patternColor: Colors.black,
    patternOpacity: 0.05,
    dark: false,
  ),
  ChatWallpaperTheme(
    id: 'forest',
    colors: [Color(0xFF134E5E), Color(0xFF71B280)],
    pattern: '$_kPatternDir/rings.svg',
    patternOpacity: 0.09,
  ),
  ChatWallpaperTheme(
    id: 'grape',
    colors: [Color(0xFF4776E6), Color(0xFF8E54E9)],
    pattern: '$_kPatternDir/stars.svg',
    patternOpacity: 0.11,
  ),
  ChatWallpaperTheme(
    id: 'night',
    colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
    pattern: '$_kPatternDir/stars.svg',
    patternOpacity: 0.08,
  ),
  ChatWallpaperTheme(
    id: 'rose',
    colors: [Color(0xFFF4C4F3), Color(0xFFFC67FA)],
    pattern: '$_kPatternDir/hearts.svg',
    patternOpacity: 0.14,
  ),
  ChatWallpaperTheme(
    id: 'amber',
    colors: [Color(0xFFF7971E), Color(0xFFFFD200)],
    pattern: '$_kPatternDir/bubbles.svg',
    patternColor: Colors.black,
    patternOpacity: 0.05,
    dark: false,
  ),
];

ChatWallpaperTheme? chatWallpaperThemeById(String? id) {
  if (id == null) return null;
  for (final theme in kChatWallpaperThemes) {
    if (theme.id == id) return theme;
  }
  return null;
}

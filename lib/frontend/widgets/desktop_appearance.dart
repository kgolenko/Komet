import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'desktop_shortcuts.dart';

class DesktopScrollBehavior extends MaterialScrollBehavior {
  const DesktopScrollBehavior();

  static ScrollbarThemeData? theme(ColorScheme cs) {
    if (!isDesktopPlatform) return null;
    return ScrollbarThemeData(
      thickness: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 8
            : 6,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => cs.onSurface.withValues(
          alpha: states.contains(WidgetState.dragged)
              ? 0.58
              : states.contains(WidgetState.hovered)
              ? 0.42
              : 0.26,
        ),
      ),
      thumbVisibility: const WidgetStatePropertyAll(false),
      trackVisibility: const WidgetStatePropertyAll(false),
      radius: const Radius.circular(4),
      crossAxisMargin: 2,
    );
  }

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    if (!isDesktopPlatform) {
      return super.buildScrollbar(context, child, details);
    }
    return Scrollbar(controller: details.controller, child: child);
  }
}

class DesktopWindowFrame extends StatelessWidget {
  const DesktopWindowFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return child;
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        minimum: const EdgeInsets.only(top: 28),
        left: false,
        right: false,
        bottom: false,
        child: child,
      ),
    );
  }
}

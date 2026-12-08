import 'package:flutter/material.dart';

import 'adaptive_panes.dart';
import 'desktop_detail_pane.dart';

Future<T?> openSettingsSection<T>(
  BuildContext context,
  WidgetBuilder builder, {
  RouteSettings? settings,
}) {
  final route = MaterialPageRoute<T>(builder: builder, settings: settings);
  final pane = DesktopDetailPane.maybeOf(context, DesktopDetailKind.settings);
  return pane == null ? Navigator.of(context).push(route) : pane.open(route);
}

class DesktopSettingsPane extends StatelessWidget {
  static const minSectionWidth = 400.0;

  static bool canSplit(double width, double dividerWidth) =>
      width >= AdaptivePanes.minPrimaryWidth + dividerWidth + minSectionWidth;

  const DesktopSettingsPane({
    super.key,
    required this.active,
    required this.builder,
  });

  final bool active;
  final Widget Function(BuildContext context, Widget pane, bool open) builder;

  @override
  Widget build(BuildContext context) => DesktopDetailPane(
    kind: DesktopDetailKind.settings,
    active: active,
    builder: builder,
  );
}

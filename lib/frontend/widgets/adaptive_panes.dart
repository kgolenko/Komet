import 'package:flutter/widgets.dart';

class AdaptivePanes extends StatelessWidget {
  static const desktopBreakpoint = 900.0;
  static const minPrimaryWidth = 280.0;

  const AdaptivePanes({
    super.key,
    required this.split,
    required this.detailOpen,
    required this.primaryWidth,
    required this.dividerWidth,
    required this.primary,
    required this.divider,
    required this.detail,
  });

  final bool split;
  final bool detailOpen;
  final double primaryWidth;
  final double dividerWidth;
  final Widget primary;
  final Widget divider;
  final Widget detail;

  @override
  Widget build(BuildContext context) {
    final primaryVisible = split || !detailOpen;
    final detailVisible = split || detailOpen;
    return Stack(
      children: [
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          width: split ? primaryWidth : null,
          right: split ? null : 0,
          child: Offstage(
            offstage: !primaryVisible,
            child: ExcludeFocus(
              excluding: !primaryVisible,
              child: TickerMode(enabled: primaryVisible, child: primary),
            ),
          ),
        ),
        Positioned.fill(
          left: split ? primaryWidth + dividerWidth : 0,
          child: Offstage(
            offstage: !detailVisible,
            child: ExcludeFocus(excluding: !detailVisible, child: detail),
          ),
        ),
        if (split)
          Positioned(
            top: 0,
            bottom: 0,
            left: primaryWidth,
            width: dividerWidth,
            child: divider,
          ),
      ],
    );
  }
}

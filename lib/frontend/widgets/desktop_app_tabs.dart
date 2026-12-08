import 'package:flutter/widgets.dart';

class DesktopAppTabs extends StatefulWidget {
  const DesktopAppTabs({super.key, required this.index, required this.tabs});

  final int index;
  final List<WidgetBuilder> tabs;

  @override
  State<DesktopAppTabs> createState() => _DesktopAppTabsState();
}

class _DesktopAppTabsState extends State<DesktopAppTabs> {
  late final Set<int> _visited = {widget.index};

  @override
  void didUpdateWidget(covariant DesktopAppTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    _visited.add(widget.index);
  }

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: widget.index,
      sizing: StackFit.expand,
      children: [
        for (var index = 0; index < widget.tabs.length; index++)
          if (_visited.contains(index))
            TickerMode(
              enabled: widget.index == index,
              child: RepaintBoundary(
                child: Builder(builder: widget.tabs[index]),
              ),
            )
          else
            const SizedBox.shrink(),
      ],
    );
  }
}

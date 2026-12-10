import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

bool isVisibleInViewport(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return false;
  var area = MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
  RenderObject child = box;
  for (var parent = child.parent; parent != null; parent = child.parent) {
    if (parent is RenderOffstage && parent.offstage ||
        parent is RenderSliverOffstage && parent.offstage) {
      return false;
    }
    final clip = parent.describeApproximatePaintClip(child);
    if (clip != null) {
      area = area.intersect(
        MatrixUtils.transformRect(parent.getTransformTo(null), clip),
      );
      if (area.isEmpty) return false;
    }
    child = parent;
  }
  final view = View.of(context);
  return area.overlaps(
    Offset.zero & (view.physicalSize / view.devicePixelRatio),
  );
}

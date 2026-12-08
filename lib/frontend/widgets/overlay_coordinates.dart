import 'package:flutter/widgets.dart';

Rect globalBoxRect(RenderBox box) =>
    MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);

Offset overlayLocalPoint(OverlayState overlay, Offset point) {
  final box = overlay.context.findRenderObject() as RenderBox;
  return box.globalToLocal(point);
}

Rect overlayLocalRect(OverlayState overlay, Rect rect) {
  final box = overlay.context.findRenderObject() as RenderBox;
  return Rect.fromPoints(
    box.globalToLocal(rect.topLeft),
    box.globalToLocal(rect.bottomRight),
  );
}

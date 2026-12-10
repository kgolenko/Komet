import 'package:flutter/widgets.dart';

Size imageDecodeSize(
  Size logicalSize,
  double dpr, {
  int minLongSide = 1,
  required int maxLongSide,
}) {
  final longSide = logicalSize.longestSide;
  if (longSide <= 0 || !longSide.isFinite) {
    return Size.square(maxLongSide.toDouble());
  }
  final target = (longSide * dpr).clamp(minLongSide, maxLongSide);
  final factor = target / longSide;
  return Size(
    (logicalSize.width * factor).ceil().clamp(1, maxLongSide).toDouble(),
    (logicalSize.height * factor).ceil().clamp(1, maxLongSide).toDouble(),
  );
}

Size viewportImageDecodeSize(BuildContext context) => imageDecodeSize(
  MediaQuery.sizeOf(context),
  MediaQuery.devicePixelRatioOf(context),
  maxLongSide: 2048,
);

ImageProvider fitImageDecode(ImageProvider source, Size size) => ResizeImage(
  source,
  width: size.width.toInt(),
  height: size.height.toInt(),
  policy: ResizeImagePolicy.fit,
);

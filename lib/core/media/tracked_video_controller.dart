import 'package:video_player/video_player.dart';

class TrackedVideoController extends VideoPlayerController {
  static int _live = 0;
  static int get live => _live;

  TrackedVideoController.file(super.file) : super.file() {
    _live++;
  }

  TrackedVideoController.networkUrl(super.url) : super.networkUrl() {
    _live++;
  }

  Future<void>? _disposing;

  @override
  Future<void> dispose() => _disposing ??= super.dispose().whenComplete(() {
    _live--;
  });
}

import 'dart:async';

import 'package:komet/frontend/screens/chats/chat/view/desktop_file_drop.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  DesktopFileDrop.debugRegionBuilder = (region) => region.child!;
  await testMain();
}

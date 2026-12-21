import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show Diagnosticable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:komet/frontend/screens/chats/chat/desktop_attachments.dart';
import 'package:komet/frontend/screens/chats/chat/desktop_clipboard.dart';
import 'package:komet/frontend/screens/chats/chat/view/desktop_file_drop.dart';
import 'package:komet/l10n/app_localizations.dart';
import 'package:super_clipboard/super_clipboard.dart';
import 'package:super_drag_and_drop/super_drag_and_drop.dart';

class _Progress extends Fake implements ReadProgress {}

class _Image extends Fake implements DataReaderFile {
  _Image(this.bytes, {int? size}) : fileSize = size ?? bytes.length;
  final Uint8List bytes;

  @override
  final int fileSize;

  @override
  Future<Uint8List> readAll() async => bytes;
}

class _Item extends Fake implements ClipboardDataReader {
  _Item({this.uri, this.image});

  final Uri? uri;
  final _Image? image;

  @override
  bool canProvide(DataFormat format) =>
      (uri != null && format == Formats.fileUri) ||
      (image != null && format == Formats.png);

  @override
  List<DataFormat> getFormats(List<DataFormat> allFormats) =>
      allFormats.where(canProvide).toList();

  @override
  ReadProgress? getValue<T extends Object>(
    ValueFormat<T> format,
    AsyncValueChanged<T?> onValue, {
    ValueChanged<Object>? onError,
  }) {
    if (!canProvide(format)) return null;
    onValue(uri as T?);
    return _Progress();
  }

  @override
  ReadProgress? getFile(
    FileFormat? format,
    AsyncValueChanged<DataReaderFile> onFile, {
    ValueChanged<Object>? onError,
    bool allowVirtualFiles = true,
    bool synthesizeFilesFromURIs = true,
  }) {
    if (format != Formats.png || image == null) return null;
    onFile(image!);
    return _Progress();
  }
}

class _DropItem extends Fake with Diagnosticable implements DropItem {
  _DropItem(this.dataReader);

  @override
  final DataReader dataReader;

  @override
  bool canProvide(DataFormat format) => dataReader.canProvide(format);
}

class _Session extends Fake with Diagnosticable implements DropSession {
  _Session(this.items);

  @override
  final List<DropItem> items;

  @override
  final allowedOperations = {DropOperation.copy};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'drop reads local URIs in order and stages non-images as files',
    () async {
      final folder = await Directory.systemTemp.createTemp('komet-drop-');
      addTearDown(() => folder.delete(recursive: true));
      final photo = await File('${folder.path}/sample 1.JPG').writeAsBytes([1]);
      final video = await File('${folder.path}/sample.mp4').writeAsBytes([2]);
      final paths = await readDesktopFilePaths([
        _Item(uri: photo.uri),
        _Item(uri: Uri.parse('https://example.invalid/sample.png')),
        _Item(),
        _Item(uri: folder.uri),
        _Item(uri: video.uri),
        _Item(uri: photo.uri),
      ]);
      final items = await DesktopAttachment.fromPaths(paths);
      expect(items.map((item) => item.name), ['sample 1.JPG', 'sample.mp4']);
      expect(items.map((item) => item.kind), [
        DesktopAttachmentKind.photo,
        DesktopAttachmentKind.file,
      ]);
      expect(
        await DesktopAttachment.fromPaths(paths, maxItems: 1),
        hasLength(1),
      );
    },
  );

  testWidgets('drop highlights only the active target and stages on release', (
    tester,
  ) async {
    final original = DesktopFileDrop.debugRegionBuilder;
    addTearDown(() => DesktopFileDrop.debugRegionBuilder = original);
    late DropRegion region;
    DesktopFileDrop.debugRegionBuilder = (value) {
      region = value;
      return value.child!;
    };
    var enabled = false;
    final received = <List<String>>[];
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: DesktopFileDrop(
            canDrop: () => enabled,
            onFiles: received.add,
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    final files = [File('sample.png').absolute, File('sample.txt').absolute];
    final session = _Session([
      for (final file in files) _DropItem(_Item(uri: file.uri)),
    ]);
    final position = DropPosition(local: Offset.zero, global: Offset.zero);
    final over = DropOverEvent(session: session, position: position);
    final event = DropEvent(session: session);
    expect(await region.onDropOver(over), DropOperation.none);
    enabled = true;
    expect(await region.onDropOver(over), DropOperation.copy);
    region.onDropEnter!(event);
    await tester.pump();
    final label = find.text('Drop files to send');
    expect(label, findsOneWidget);
    expect(received, isEmpty);
    region.onDropLeave!(event);
    await tester.pump();
    expect(label, findsNothing);
    region.onDropEnter!(event);
    await tester.pump();
    await region.onPerformDrop(
      PerformDropEvent(
        session: session,
        position: position,
        acceptedOperation: DropOperation.copy,
      ),
    );
    await tester.pump();
    expect(label, findsNothing);
    expect(received.single, files.map((file) => file.path));
  });

  testWidgets(
    'pastes multiple files ahead of image and text',
    (tester) async {
      final paths = [
        File('sample a.png').absolute.path,
        File('sample-b.txt').absolute.path,
      ];
      final pasted = <List<String>>[];
      final controller = TextEditingController(text: 'caption');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesktopImagePaste(
              readClipboard: () async => ClipboardReader([
                _Item(uri: Uri.file(paths.first), image: _Image(Uint8List(1))),
                _Item(uri: Uri.file(paths.last)),
              ]),
              onFiles: pasted.add,
              onImage: (_) => fail('unexpected image'),
              onError: (_) => fail('unexpected error'),
              child: TextField(controller: controller, autofocus: true),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(pasted, [paths]);
      expect(controller.text, 'caption');
    },
    variant: TargetPlatformVariant({
      TargetPlatform.macOS,
      TargetPlatform.linux,
      TargetPlatform.windows,
    }),
  );

  testWidgets(
    'reads screenshots and rejects oversize clipboard images',
    (tester) async {
      final bytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJ'
        'AAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      Future<Uint8List?> read(_Image image) =>
          readDesktopImage(ClipboardReader([_Item(image: image)]));
      final png = await tester.runAsync(() => read(_Image(bytes)));
      expect(png, bytes);
      await expectLater(
        read(_Image(bytes, size: 24 * 1024 * 1024 + 1)),
        throwsA(
          isA<PlatformException>().having(
            (e) => e.code,
            'code',
            'image_too_large',
          ),
        ),
      );
    },
    variant: TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
}

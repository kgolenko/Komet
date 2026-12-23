import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:komet/core/config/desktop_downloads.dart';
import 'package:komet/core/utils/download_history.dart';
import 'package:komet/core/utils/file_download.dart';
import 'package:komet/core/utils/save_file_as.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Directory downloads;
  late File source;
  late DownloadDestination destination;
  String? selection;
  String? suggested;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('synthetic_destination');
    downloads = Directory(p.join(root.path, 'Downloads'));
    source = await File(
      p.join(root.path, '123_sample.report'),
    ).writeAsString('sample');
    suggested = selection = null;
    destination = DownloadDestination(
      systemDirectory: () async => downloads,
      saveDialog: (name, title) async {
        suggested = name;
        return selection;
      },
      directoryDialog: (_) async => null,
    );
    SharedPreferences.setMockInitialValues({});
    DownloadHistory.resetForTesting();
    await DesktopDownloads.directory.load();
    await DesktopDownloads.askEachTime.load();
  });

  tearDown(() async {
    DownloadHistory.resetForTesting();
    await root.delete(recursive: true);
  });

  test('creates the default folder with the original name', () async {
    final result = await destination.saveDesktop(source, 'sample.report');
    expect(result.location, p.join(downloads.path, 'Komet', 'sample.report'));
    expect(await File(result.location!).readAsString(), 'sample');
    expect(result.usedFallback, isFalse);
    expect(suggested, isNull);
  });

  test('uses the custom folder and confines the name to it', () async {
    final folder = await root.createTemp('custom');
    await DesktopDownloads.directory.save(folder.path);
    final result = await destination.saveDesktop(
      source,
      r'../other\sample.report',
    );
    expect(result.location, p.join(folder.path, 'sample.report'));
    expect(await downloads.exists(), isFalse);
  });

  test(
    'reserves distinct names for concurrent saves without replacing a file',
    () async {
      await DesktopDownloads.directory.save(root.path);
      final original = await File(
        p.join(root.path, 'sample.report'),
      ).writeAsString('previous');
      final results = await Future.wait([
        destination.saveDesktop(source, 'sample.report'),
        destination.saveDesktop(source, 'sample.report'),
      ]);
      expect(
        results.map((r) => p.basename(r.location!)),
        unorderedEquals(['sample (1).report', 'sample (2).report']),
      );
      expect(await original.readAsString(), 'previous');
    },
  );

  test('falls back when the custom folder was removed', () async {
    final folder = await root.createTemp('removed');
    await DesktopDownloads.directory.save(folder.path);
    await folder.delete();
    final result = await destination.saveDesktop(source, 'sample.report');
    expect(result.location, p.join(downloads.path, 'Komet', 'sample.report'));
    expect(result.usedFallback, isTrue);
    expect(await folder.exists(), isFalse);
  });

  test('cancelling ask-each-time writes nothing', () async {
    await DesktopDownloads.askEachTime.save(true);
    final result = await destination.saveDesktop(source, 'sample.report');
    expect(result.status, MediaSaveStatus.cancelled);
    expect(suggested, 'sample.report');
    expect(await downloads.exists(), isFalse);
    expect(await root.list().length, 1);
  });

  test('save as always asks and uses the exact selected file', () async {
    selection = p.join(root.path, 'renamed.report');
    final result = await destination.saveDesktop(
      source,
      'sample.report',
      saveAs: true,
    );
    expect(suggested, 'sample.report');
    expect(result.location, selection);
    expect(await File(selection!).readAsString(), 'sample');
  });

  test(
    'history keeps saved path after a cache open, restart and cache eviction',
    () async {
      SharedPreferences.setMockInitialValues({'recent_downloads_v1': '[]'});
      const metadata = DownloadMetadata(
        cacheName: '123_sample.report',
        name: 'sample.report',
        kind: DownloadKind.file,
      );
      final result = await destination.saveDesktop(source, 'sample.report');
      await DownloadHistory.record(
        metadata,
        source,
        savedPath: result.location,
      );
      await DownloadHistory.record(metadata, source);
      await source.delete();
      DownloadHistory.resetForTesting();
      await DownloadHistory.load();
      await DownloadHistory.refresh();
      final item = DownloadHistory.records.value.single;
      expect((await DownloadHistory.fileFor(item))?.path, result.location);
      expect(DownloadHistory.originalFileName(item.cacheName), 'sample.report');
      await DownloadHistory.clear();
      expect(await File(result.location!).exists(), isTrue);
    },
  );

  test('opening a file does not reveal it if the application starts', () async {
    final result = await openDownloadedFile(
      source.path,
      desktop: true,
      open: (_) async => OpenResult(),
      reveal: (_) => fail('unexpected reveal'),
    );
    expect(result, FileDownloadResult.opened);
  });

  for (final type in [ResultType.noAppToOpen, ResultType.error]) {
    test(
      'desktop reveals the file for $type without parsing raw messages',
      () async {
        final result = await openDownloadedFile(
          source.path,
          desktop: true,
          open: (_) async =>
              OpenResult(type: type, message: 'synthetic failure'),
          reveal: (path) async => path == source.path,
        );
        expect(result, FileDownloadResult.revealed);
      },
    );
  }

  test('mobile opener errors are distinct from failed downloads', () async {
    final result = await openDownloadedFile(
      source.path,
      desktop: false,
      open: (_) async => throw const FileSystemException(),
      reveal: (_) => fail('unexpected reveal'),
    );
    expect(result, FileDownloadResult.openFailed);
  });

  test('failed reveal after an opener exception is an opening error', () async {
    final result = await openDownloadedFile(
      source.path,
      desktop: true,
      open: (_) async => throw const FileSystemException(),
      reveal: (_) async => false,
    );
    expect(result, FileDownloadResult.openFailed);
  });
}

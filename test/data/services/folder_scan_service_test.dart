import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

const int _directoryAttributes = 0x10;
const int _invalidAttributes = 0xFFFFFFFF;

/// Sends one completed result and exits.
void _scannedWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': 5,
    'incomplete': false,
    'reason': null,
  });
}

void _incompleteWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': 3,
    'incomplete': true,
    'reason': null,
  });
}

void _negativeCountWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': -1,
    'incomplete': false,
    'reason': null,
  });
}

/// Exits immediately without reporting anything.
void _silentExitWorker(Map<String, Object?> message) {}

/// Blocks forever, simulating a worker stuck on a slow or disconnected drive.
void _hangingWorker(Map<String, Object?> message) {
  ReceivePort().listen((_) {});
}

class _StubRunner implements FolderScanService {
  _StubRunner(this.result, {this.error});

  final FolderScanResult result;
  final Object? error;

  @override
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) {
    final failure = error;
    if (failure != null) {
      return Future<FolderScanResult>.error(failure);
    }
    return Future<FolderScanResult>.value(result);
  }
}

WindowsFolderStatusProbe _existsProbe() {
  return WindowsFolderStatusProbe(
    readAttributes: (_) => (attributes: _directoryAttributes, error: 0),
  );
}

WindowsFolderStatusProbe _unknownProbe() {
  return WindowsFolderStatusProbe(
    readAttributes: (_) =>
        (attributes: _invalidAttributes, error: ERROR_ACCESS_DENIED),
  );
}

FolderDirectoryLister _listingFrom(
  Map<String, List<FileSystemEntity>> listings, {
  Set<String> failing = const <String>{},
  List<String>? calls,
}) {
  return (directoryPath) {
    calls?.add(directoryPath);
    if (failing.contains(directoryPath)) {
      return Stream<FileSystemEntity>.error(
        const FileSystemException('Access denied'),
      );
    }
    return Stream<FileSystemEntity>.fromIterable(
      listings[directoryPath] ?? const <FileSystemEntity>[],
    );
  };
}

void main() {
  group('ScanCancellationToken', () {
    test('notifies listeners once and late listeners immediately', () {
      final token = ScanCancellationToken();
      var calls = 0;
      void listener() => calls++;

      token.addListener(listener);
      expect(token.isCancelled, isFalse);
      token.cancel();
      token.cancel();
      expect(token.isCancelled, isTrue);
      expect(calls, 1);

      var lateCalls = 0;
      token.addListener(() => lateCalls++);
      expect(lateCalls, 1);
    });

    test('continues notifying when one listener throws', () {
      final token = ScanCancellationToken();
      var secondCalled = false;
      token.addListener(() => throw StateError('listener failed'));
      token.addListener(() => secondCalled = true);

      token.cancel();

      expect(secondCalled, isTrue);
    });

    test('removed listeners are not called', () {
      final token = ScanCancellationToken();
      var calls = 0;
      void listener() => calls++;

      token.addListener(listener);
      token.removeListener(listener);
      token.cancel();

      expect(calls, 0);
    });
  });

  group('FolderScanWorker with injected probe and lister', () {
    const scanRoot = r'C:\anime\Show';
    final lockedDir = p.join(scanRoot, 'locked');
    final readableDir = p.join(scanRoot, 'readable');

    test(
      'reports missing without listing when the probe is definitive',
      () async {
        final listerCalls = <String>[];
        final worker = FolderScanWorker(
          probe: WindowsFolderStatusProbe(
            readAttributes: (path) {
              if (path == p.rootPrefix(scanRoot)) {
                return (attributes: _directoryAttributes, error: 0);
              }
              return (
                attributes: _invalidAttributes,
                error: ERROR_FILE_NOT_FOUND,
              );
            },
          ),
          listDirectory: _listingFrom(const {}, calls: listerCalls),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.missing);
        expect(result.videoCount, isNull);
        expect(listerCalls, isEmpty);
      },
    );

    test(
      'reports unknown and never lists when the probe is indeterminate',
      () async {
        final listerCalls = <String>[];
        final worker = FolderScanWorker(
          probe: _unknownProbe(),
          listDirectory: _listingFrom(const {}, calls: listerCalls),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.unknown);
        expect(result.reason, 'unavailable');
        expect(listerCalls, isEmpty);
      },
    );

    test('reports unknown for a disconnected drive letter', () async {
      const target = r'Z:\anime\Show';
      final worker = FolderScanWorker(
        probe: WindowsFolderStatusProbe(
          readAttributes: (path) {
            if (path == p.rootPrefix(target)) {
              return (
                attributes: _invalidAttributes,
                error: ERROR_ACCESS_DENIED,
              );
            }
            return (
              attributes: _invalidAttributes,
              error: ERROR_PATH_NOT_FOUND,
            );
          },
        ),
        listDirectory: _listingFrom(const {}),
      );

      final result = await worker.scanFolder(target);

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'unavailable');
    });

    test('rejects relative and empty paths without probing', () async {
      var probeCalls = 0;
      final worker = FolderScanWorker(
        probe: WindowsFolderStatusProbe(
          readAttributes: (_) {
            probeCalls++;
            return (attributes: _directoryAttributes, error: 0);
          },
        ),
        listDirectory: _listingFrom(const {}),
      );

      final relative = await worker.scanFolder(r'relative\folder');
      final empty = await worker.scanFolder('   ');

      expect(relative.status, FolderScanStatus.unknown);
      expect(relative.reason, 'invalid-path');
      expect(empty.status, FolderScanStatus.unknown);
      expect(empty.reason, 'invalid-path');
      expect(probeCalls, 0);
    });

    test(
      'unreadable subfolders with positive count return incomplete count',
      () async {
        final worker = FolderScanWorker(
          probe: _existsProbe(),
          listDirectory: _listingFrom(
            {
              scanRoot: [
                File(p.join(scanRoot, 'episode01.mkv')),
                Directory(readableDir),
                Directory(lockedDir),
              ],
              readableDir: [
                File(p.join(readableDir, 'episode02.MP4')),
                File(p.join(readableDir, 'notes.txt')),
              ],
            },
            failing: {lockedDir},
          ),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.scanned);
        expect(result.videoCount, 2);
        expect(result.incomplete, isTrue);
      },
    );

    test(
      'unreadable subfolders with zero videos return unknown, never zero',
      () async {
        final worker = FolderScanWorker(
          probe: _existsProbe(),
          listDirectory: _listingFrom(
            {
              scanRoot: [
                Directory(lockedDir),
                File(p.join(scanRoot, 'poster.jpg')),
              ],
            },
            failing: {lockedDir},
          ),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.unknown);
        expect(result.videoCount, isNull);
        expect(result.incomplete, isFalse);
        expect(result.reason, 'incomplete');
      },
    );

    test(
      'root listing failure re-probes and keeps unknown when still present',
      () async {
        final worker = FolderScanWorker(
          probe: _existsProbe(),
          listDirectory: _listingFrom(const {}, failing: {scanRoot}),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.unknown);
        expect(result.reason, 'root-unreadable');
      },
    );

    test(
      'root listing failure followed by a missing re-probe reports missing',
      () async {
        var targetProbes = 0;
        final probe = WindowsFolderStatusProbe(
          readAttributes: (path) {
            if (path == p.rootPrefix(scanRoot)) {
              return (attributes: _directoryAttributes, error: 0);
            }
            targetProbes++;
            if (targetProbes == 1) {
              return (attributes: _directoryAttributes, error: 0);
            }
            return (
              attributes: _invalidAttributes,
              error: ERROR_FILE_NOT_FOUND,
            );
          },
        );
        final worker = FolderScanWorker(
          probe: probe,
          listDirectory: _listingFrom(const {}, failing: {scanRoot}),
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.missing);
        expect(targetProbes, 2);
      },
    );

    test('directory links are skipped and never descended into', () async {
      final listerCalls = <String>[];
      final linkedTarget = p.join(scanRoot, 'junction');
      final worker = FolderScanWorker(
        probe: _existsProbe(),
        listDirectory: _listingFrom({
          scanRoot: [Link(linkedTarget)],
        }, calls: listerCalls),
      );

      final result = await worker.scanFolder(scanRoot);

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 0);
      expect(result.incomplete, isFalse);
      expect(listerCalls, [scanRoot]);
    });
  });

  group('FolderScanWorker with real directories', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('anime_library_scan_test_');
    });

    tearDown(() {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    });

    void createFile(String relativePath) {
      final file = File(p.join(root.path, relativePath));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync('video-data');
    }

    Directory createDirectory(String relativePath) {
      return Directory(p.join(root.path, relativePath))
        ..createSync(recursive: true);
    }

    void populateSampleTree() {
      createFile('episode01.mkv');
      createFile('episode02.MP4');
      createFile('notes.txt');
      createFile('poster.jpg');
      createFile(p.join('Season 1', 'episode03.avi'));
      createFile(p.join('Season 1', 'Extras', 'episode04.webm'));
      createFile(p.join('Season 2', 'Disc 1', 'BD', 'episode05.m2ts'));
      createFile(p.join('Season 2', 'notes.srt'));
      createFile(p.join('Folder.mkv', 'episode06.mov'));
      createFile('download.part');
      createDirectory(p.join('Empty', 'Deeper'));
    }

    Map<String, String> snapshotTree() {
      final entries = <String, String>{};
      for (final entity in root.listSync(recursive: true, followLinks: false)) {
        final relative = p.relative(entity.path, from: root.path);
        if (entity is File) {
          final stat = entity.statSync();
          entries[relative] =
              'file:${stat.size}:${stat.modified.toIso8601String()}';
        } else if (entity is Directory) {
          entries[relative] = 'dir';
        }
      }
      return entries;
    }

    test('counts supported videos recursively at every depth', () async {
      populateSampleTree();

      final result = await FolderScanWorker().scanFolder(root.path);

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 6);
      expect(result.incomplete, isFalse);
    });

    test(
      'returns scanned zero for empty folders and nested empty subfolders',
      () async {
        createDirectory(p.join('Empty', 'Deeper'));

        final result = await FolderScanWorker().scanFolder(root.path);

        expect(result.status, FolderScanStatus.scanned);
        expect(result.videoCount, 0);
        expect(result.incomplete, isFalse);
      },
    );

    test(
      'reports missing for a folder that does not exist on a reachable drive',
      () async {
        final missingPath = p.join(root.path, 'missing-folder');

        final result = await FolderScanWorker().scanFolder(missingPath);

        expect(result.status, FolderScanStatus.missing);
      },
    );

    test(
      'scan leaves the original folder tree byte- and metadata-identical',
      () async {
        populateSampleTree();
        final before = snapshotTree();

        final result = await FolderScanWorker().scanFolder(root.path);

        expect(result.status, FolderScanStatus.scanned);
        expect(snapshotTree(), before);
      },
    );
  });

  group('WindowsFolderScanService', () {
    test('returns the runner result unchanged', () async {
      final service = WindowsFolderScanService(
        runner: _StubRunner(const FolderScanResult.scanned(4)),
      );

      final result = await service.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 4);
    });

    test('converts runner failures into unknown scan-error results', () async {
      final service = WindowsFolderScanService(
        runner: _StubRunner(
          const FolderScanResult.unknown(),
          error: StateError('runner failed'),
        ),
      );

      final result = await service.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'scan-error');
    });
  });

  group('IsolateFolderScanRunner', () {
    test('returns the worker result', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _scannedWorker);

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 5);
      expect(result.incomplete, isFalse);
    });

    test('propagates the incomplete flag from the worker', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _incompleteWorker);

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 3);
      expect(result.incomplete, isTrue);
    });

    test('rejects invalid worker results as unknown', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _negativeCountWorker);

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'invalid-result');
    });

    test('returns unknown invalid-path without spawning a worker', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _hangingWorker);

      final result = await runner.scanFolder(r'relative\folder');

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'invalid-path');
    });

    test('returns cancelled immediately for a pre-cancelled token', () async {
      final token = ScanCancellationToken()..cancel();
      final runner = IsolateFolderScanRunner(workerEntry: _hangingWorker);

      final result = await runner.scanFolder(
        r'C:\anime\Show',
        cancelToken: token,
      );

      expect(result.status, FolderScanStatus.cancelled);
    });

    test('kills the worker and awaits exit when cancelled mid-scan', () async {
      final token = ScanCancellationToken();
      final runner = IsolateFolderScanRunner(
        deadline: const Duration(seconds: 5),
        workerEntry: _hangingWorker,
      );
      final stopwatch = Stopwatch()..start();

      final future = runner.scanFolder(r'C:\anime\Show', cancelToken: token);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      token.cancel();
      final result = await future;
      stopwatch.stop();

      expect(result.status, FolderScanStatus.cancelled);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test(
      'kills a hanging worker at the deadline and reports timeout',
      () async {
        final runner = IsolateFolderScanRunner(
          deadline: const Duration(milliseconds: 150),
          workerEntry: _hangingWorker,
        );
        final stopwatch = Stopwatch()..start();

        final result = await runner.scanFolder(r'C:\anime\Show');
        stopwatch.stop();

        expect(result.status, FolderScanStatus.unknown);
        expect(result.reason, 'timeout');
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
      },
    );

    test(
      'returns promptly when a worker exits without sending a result',
      () async {
        final runner = IsolateFolderScanRunner(
          deadline: const Duration(seconds: 5),
          workerEntry: _silentExitWorker,
        );
        final stopwatch = Stopwatch()..start();

        final result = await runner.scanFolder(r'C:\anime\Show');
        stopwatch.stop();

        expect(result.status, FolderScanStatus.unknown);
        expect(result.reason, 'isolate-exited');
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
      },
    );

    test(
      'end-to-end scan of a real temp tree through the default service',
      () async {
        final root = Directory.systemTemp.createTempSync(
          'anime_library_scan_e2e_',
        );
        addTearDown(() => root.deleteSync(recursive: true));
        final files = [
          p.join(root.path, 'episode01.mkv'),
          p.join(root.path, 'Season 1', 'episode02.mp4'),
          p.join(root.path, 'Season 1', 'notes.txt'),
        ];
        for (final path in files) {
          final file = File(path);
          file.parent.createSync(recursive: true);
          file.writeAsStringSync('data');
        }

        final service = WindowsFolderScanService();
        final result = await service.scanFolder(root.path);

        expect(result.status, FolderScanStatus.scanned);
        expect(result.videoCount, 2);
        expect(result.incomplete, isFalse);
      },
    );
  });
}

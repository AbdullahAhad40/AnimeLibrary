import 'dart:io';
import 'dart:isolate';

import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

const int _directoryAttributes = 0x10;
const int _fileAttributes = 0x20;
const int _invalidAttributes = 0xFFFFFFFF;

/// Sends one result per requested path, then the final done marker.
void _resultAndDoneWorker(Map<String, Object?> message) {
  final paths = (message['paths']! as List<Object?>).cast<String>();
  final sendPort = message['sendPort']! as SendPort;
  for (final path in paths) {
    sendPort.send(<String, Object?>{
      'type': 'result',
      'path': path,
      'status': FolderAvailability.exists.name,
    });
  }
  sendPort.send(const <String, Object?>{'type': 'done'});
}

/// Sends a partial result and exits without a done marker.
void _partialThenSilentExitWorker(Map<String, Object?> message) {
  final paths = (message['paths']! as List<Object?>).cast<String>();
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'path': paths.first,
    'status': FolderAvailability.missing.name,
  });
}

/// Exits immediately without reporting anything.
void _silentExitWorker(Map<String, Object?> message) {}

/// Blocks forever, simulating a probe stuck on a disconnected drive.
void _hangingWorker(Map<String, Object?> message) {
  ReceivePort().listen((_) {});
}

class _RecordingRunner implements FolderStatusBatchRunner {
  _RecordingRunner(this.result, {this.error});

  final Map<String, FolderAvailability> result;
  final Object? error;
  List<String>? paths;

  @override
  Future<Map<String, FolderAvailability>> run(List<String> normalizedPaths) {
    paths = normalizedPaths;
    if (error != null) {
      return Future<Map<String, FolderAvailability>>.error(error!);
    }
    return Future<Map<String, FolderAvailability>>.value(result);
  }
}

void main() {
  group('normalizeFolderStatusPath', () {
    test('trims and normalizes non-empty paths', () {
      expect(
        normalizeFolderStatusPath('  ${p.join('C:\\', 'anime', 'show')}  '),
        p.normalize(p.join('C:\\', 'anime', 'show')),
      );
      expect(normalizeFolderStatusPath('   '), '');
    });
  });

  group('WindowsFolderStatusProbe', () {
    test('reports an accessible directory as exists', () {
      final probe = WindowsFolderStatusProbe(
        readAttributes: (_) => (attributes: _directoryAttributes, error: 0),
      );

      expect(probe.check(r'C:\anime\show'), FolderAvailability.exists);
    });

    test('reports a non-directory entry as missing', () {
      final probe = WindowsFolderStatusProbe(
        readAttributes: (_) => (attributes: _fileAttributes, error: 0),
      );

      expect(probe.check(r'C:\anime\show'), FolderAvailability.missing);
    });

    test('maps permission and I/O failures to unknown', () {
      final calls = <String>[];
      final probe = WindowsFolderStatusProbe(
        readAttributes: (path) {
          calls.add(path);
          return (attributes: _invalidAttributes, error: ERROR_ACCESS_DENIED);
        },
      );

      expect(probe.check(r'C:\anime\show'), FolderAvailability.unknown);
      expect(probe.check(r'C:\anime\other'), FolderAvailability.unknown);
      expect(calls, [r'C:\anime\show', r'C:\anime\other']);
    });

    test('missing requires a reachable volume root and caches the root', () {
      const target = r'C:\anime\show';
      final root = p.rootPrefix(target);
      var rootReads = 0;
      final probe = WindowsFolderStatusProbe(
        readAttributes: (path) {
          if (path == root) {
            rootReads++;
            return (attributes: _directoryAttributes, error: 0);
          }
          return (attributes: _invalidAttributes, error: ERROR_FILE_NOT_FOUND);
        },
      );

      expect(probe.check(target), FolderAvailability.missing);
      expect(probe.check(r'C:\anime\other'), FolderAvailability.missing);
      expect(rootReads, 1);
    });

    test('a disconnected root keeps not-found paths unknown', () {
      final probe = WindowsFolderStatusProbe(
        readAttributes: (path) {
          if (path == p.rootPrefix(r'Z:\anime\show')) {
            return (attributes: _invalidAttributes, error: ERROR_ACCESS_DENIED);
          }
          return (attributes: _invalidAttributes, error: ERROR_PATH_NOT_FOUND);
        },
      );

      expect(probe.check(r'Z:\anime\show'), FolderAvailability.unknown);
    });

    test('a file at the volume root cannot confirm missing folders', () {
      final probe = WindowsFolderStatusProbe(
        readAttributes: (path) {
          if (path == p.rootPrefix(r'C:\anime\show')) {
            return (attributes: _fileAttributes, error: 0);
          }
          return (attributes: _invalidAttributes, error: ERROR_PATH_NOT_FOUND);
        },
      );

      expect(probe.check(r'C:\anime\show'), FolderAvailability.unknown);
    });

    test('paths without a volume root are unknown', () {
      final probe = WindowsFolderStatusProbe(
        readAttributes: (_) =>
            (attributes: _invalidAttributes, error: ERROR_PATH_NOT_FOUND),
      );

      expect(probe.check(r'relative\folder'), FolderAvailability.unknown);
    });

    test('probes real directories and files through Windows', () {
      final directory = Directory.systemTemp.createTempSync(
        'anime_library_probe_',
      );
      addTearDown(() => directory.deleteSync(recursive: true));
      final file = File(p.join(directory.path, 'episode.txt'))
        ..writeAsStringSync('video');
      final probe = WindowsFolderStatusProbe();

      expect(probe.check(directory.path), FolderAvailability.exists);
      expect(probe.check(file.path), FolderAvailability.missing);
      expect(
        probe.check(p.join(directory.path, 'missing-folder')),
        FolderAvailability.missing,
      );
    });
  });

  group('WindowsFolderStatusService', () {
    test(
      'returns an empty map without a runner call for empty input',
      () async {
        final runner = _RecordingRunner(const <String, FolderAvailability>{});
        final service = WindowsFolderStatusService(runner: runner);

        expect(await service.checkFolders(const []), isEmpty);
        expect(runner.paths, isEmpty);
      },
    );

    test('normalizes, deduplicates, and marks invalid paths unknown', () async {
      final normalized = p.normalize(r'C:\anime\show');
      final runner = _RecordingRunner({normalized: FolderAvailability.exists});
      final service = WindowsFolderStatusService(runner: runner);

      final result = await service.checkFolders([
        r'  C:\anime\show  ',
        r'C:\anime\show',
        r'relative\folder',
        '   ',
      ]);

      expect(runner.paths, [normalized]);
      expect(result[normalized], FolderAvailability.exists);
      expect(result[r'relative\folder'], FolderAvailability.unknown);
      expect(result[''], FolderAvailability.unknown);
    });

    test('fills unchecked paths with unknown', () async {
      final checked = p.normalize(r'C:\anime\checked');
      final skipped = p.normalize(r'C:\anime\skipped');
      final service = WindowsFolderStatusService(
        runner: _RecordingRunner({checked: FolderAvailability.missing}),
      );

      final result = await service.checkFolders([checked, skipped]);

      expect(result[checked], FolderAvailability.missing);
      expect(result[skipped], FolderAvailability.unknown);
    });

    test('treats runner failures as unknown for every path', () async {
      final path = p.normalize(r'C:\anime\show');
      final service = WindowsFolderStatusService(
        runner: _RecordingRunner(
          const <String, FolderAvailability>{},
          error: StateError('runner failed'),
        ),
      );

      expect(await service.checkFolders([path]), {
        path: FolderAvailability.unknown,
      });
    });
  });

  group('IsolateFolderStatusBatchRunner', () {
    test('returns worker results without spawning for empty input', () async {
      final runner = IsolateFolderStatusBatchRunner(
        workerEntry: _resultAndDoneWorker,
      );

      expect(await runner.run(const []), isEmpty);
    });

    test('collects results from the worker', () async {
      final runner = IsolateFolderStatusBatchRunner(
        workerEntry: _resultAndDoneWorker,
      );

      final result = await runner.run([r'C:\anime\a', r'C:\anime\b']);

      expect(result, {
        r'C:\anime\a': FolderAvailability.exists,
        r'C:\anime\b': FolderAvailability.exists,
      });
    });

    test('kills a hanging worker at the deadline', () async {
      final runner = IsolateFolderStatusBatchRunner(
        deadline: const Duration(milliseconds: 150),
        workerEntry: _hangingWorker,
      );
      final stopwatch = Stopwatch()..start();

      final result = await runner.run([r'C:\anime\a']);
      stopwatch.stop();

      expect(result, isEmpty);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('accepts results delivered before a silent worker exit', () async {
      final runner = IsolateFolderStatusBatchRunner(
        deadline: const Duration(seconds: 5),
        workerEntry: _partialThenSilentExitWorker,
      );

      final result = await runner.run([r'C:\anime\a']);

      expect(result, {r'C:\anime\a': FolderAvailability.missing});
    });

    test('returns promptly when a worker exits silently', () async {
      final runner = IsolateFolderStatusBatchRunner(
        deadline: const Duration(seconds: 5),
        workerEntry: _silentExitWorker,
      );
      final stopwatch = Stopwatch()..start();

      final result = await runner.run([r'C:\anime\a']);
      stopwatch.stop();

      expect(result, isEmpty);
      expect(stopwatch.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });
}

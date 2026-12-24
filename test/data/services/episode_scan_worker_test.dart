import 'dart:io';
import 'dart:isolate';

import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const int _directoryAttributes = 0x10;

WindowsFolderStatusProbe _existsProbe() {
  return WindowsFolderStatusProbe(
    readAttributes: (_) => (attributes: _directoryAttributes, error: 0),
  );
}

/// Sends a scanned result with one episode file.
void _filesWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': 1,
    'incomplete': false,
    'files': <Map<String, Object?>>[
      <String, Object?>{
        'relPath': 'Season 1/episode01.mp4',
        'fileName': 'episode01.mp4',
        'fileSize': 1234,
        'groupKey': 'Season 1',
      },
    ],
    'reason': null,
  });
}

void _countMismatchWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': 5,
    'incomplete': false,
    'files': <Map<String, Object?>>[
      <String, Object?>{
        'relPath': 'episode01.mp4',
        'fileName': 'episode01.mp4',
        'fileSize': 10,
        'groupKey': '',
      },
    ],
    'reason': null,
  });
}

void _malformedFilesWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': FolderScanStatus.scanned.name,
    'videoCount': 1,
    'incomplete': false,
    'files': <Object?>[
      <String, Object?>{'relPath': 'episode01.mp4'},
    ],
    'reason': null,
  });
}

void main() {
  group('FolderScanWorker episode metadata', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('anime_library_files_test_');
    });

    tearDown(() {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    });

    String createFile(String relativePath, String contents) {
      final file = File(p.join(root.path, relativePath));
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(contents);
      return file.path;
    }

    test('collects relative paths, groups, names, and sizes', () async {
      createFile('episode01.mp4', 'root-video'); // 10 bytes
      createFile(p.join('Season 1', 'episode02.mkv'), 'abcd'); // 4 bytes
      createFile(
        p.join('Season 1', 'Extras', 'NCOP1.mp4'),
        'extra',
      ); // first-level group stays Season 1
      createFile(p.join('Season 2', 'Disc 1', 'BD', 'episode03.m2ts'), 'x');
      createFile('notes.txt', 'ignored');
      createFile('download.part', 'ignored');

      final result = await FolderScanWorker().scanFolder(root.path);

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 4);
      expect(result.incomplete, isFalse);
      final files = result.files!;
      expect(files, hasLength(4));

      final byPath = {for (final file in files) file.relPath: file};
      expect(byPath.keys, {
        'episode01.mp4',
        'Season 1/episode02.mkv',
        'Season 1/Extras/NCOP1.mp4',
        'Season 2/Disc 1/BD/episode03.m2ts',
      });

      final rootFile = byPath['episode01.mp4']!;
      expect(rootFile.fileName, 'episode01.mp4');
      expect(rootFile.groupKey, '');
      expect(rootFile.fileSize, 10);

      final season1 = byPath['Season 1/episode02.mkv']!;
      expect(season1.fileName, 'episode02.mkv');
      expect(season1.groupKey, 'Season 1');
      expect(season1.fileSize, 4);

      final nested = byPath['Season 1/Extras/NCOP1.mp4']!;
      expect(nested.fileName, 'NCOP1.mp4');
      expect(nested.groupKey, 'Season 1');
      expect(nested.fileSize, 5);

      final deep = byPath['Season 2/Disc 1/BD/episode03.m2ts']!;
      expect(deep.fileName, 'episode03.m2ts');
      expect(deep.groupKey, 'Season 2');
      expect(deep.fileSize, 1);
    });

    test(
      'uses forward slashes and group keys with injected listings',
      () async {
        const scanRoot = r'C:\anime\Show';
        final seasonDir = p.join(scanRoot, 'Season 1');
        final nestedDir = p.join(seasonDir, 'Extras');
        final worker = FolderScanWorker(
          probe: _existsProbe(),
          listDirectory: (directoryPath) {
            if (directoryPath == scanRoot) {
              return Stream<FileSystemEntity>.fromIterable([
                File(p.join(scanRoot, 'episode01.mp4')),
                Directory(seasonDir),
              ]);
            }
            if (directoryPath == seasonDir) {
              return Stream<FileSystemEntity>.fromIterable([
                File(p.join(seasonDir, 'episode02.mkv')),
                Directory(nestedDir),
              ]);
            }
            if (directoryPath == nestedDir) {
              return Stream<FileSystemEntity>.fromIterable([
                File(p.join(nestedDir, 'episode03.mp4')),
              ]);
            }
            return const Stream<FileSystemEntity>.empty();
          },
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.scanned);
        expect(result.videoCount, 3);
        final files = result.files!;
        expect(files.map((file) => file.relPath), [
          'episode01.mp4',
          'Season 1/episode02.mkv',
          'Season 1/Extras/episode03.mp4',
        ]);
        expect(files.map((file) => file.groupKey), [
          '',
          'Season 1',
          'Season 1',
        ]);
        // Fake paths do not exist on disk, so sizes fall back to 0.
        expect(files.every((file) => file.fileSize == 0), isTrue);
      },
    );

    test(
      'keeps incomplete scans with files and drops empty unknowns',
      () async {
        const scanRoot = r'C:\anime\Show';
        final lockedDir = p.join(scanRoot, 'locked');
        final worker = FolderScanWorker(
          probe: _existsProbe(),
          listDirectory: (directoryPath) {
            if (directoryPath == scanRoot) {
              return Stream<FileSystemEntity>.fromIterable([
                File(p.join(scanRoot, 'episode01.mp4')),
                Directory(lockedDir),
              ]);
            }
            return Stream<FileSystemEntity>.error(
              const FileSystemException('Access denied'),
            );
          },
        );

        final result = await worker.scanFolder(scanRoot);

        expect(result.status, FolderScanStatus.scanned);
        expect(result.videoCount, 1);
        expect(result.incomplete, isTrue);
        expect(result.files!.single.relPath, 'episode01.mp4');
      },
    );
  });

  group('IsolateFolderScanRunner episode payloads', () {
    test('round-trips files through the isolate message', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _filesWorker);

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 1);
      expect(result.files, isNotNull);
      final file = result.files!.single;
      expect(file.relPath, 'Season 1/episode01.mp4');
      expect(file.fileName, 'episode01.mp4');
      expect(file.fileSize, 1234);
      expect(file.groupKey, 'Season 1');
    });

    test('rejects file payloads whose count differs', () async {
      final runner = IsolateFolderScanRunner(workerEntry: _countMismatchWorker);

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'invalid-result');
    });

    test('rejects malformed file entries', () async {
      final runner = IsolateFolderScanRunner(
        workerEntry: _malformedFilesWorker,
      );

      final result = await runner.scanFolder(r'C:\anime\Show');

      expect(result.status, FolderScanStatus.unknown);
      expect(result.reason, 'invalid-result');
    });

    test('end-to-end scan of real files includes metadata', () async {
      final root = Directory.systemTemp.createTempSync(
        'anime_library_scan_files_e2e_',
      );
      addTearDown(() => root.deleteSync(recursive: true));
      final nested = File(p.join(root.path, 'Season 1', 'episode02.mp4'));
      nested.parent.createSync(recursive: true);
      nested.writeAsStringSync('hello');
      final top = File(p.join(root.path, 'episode01.mkv'));
      top.writeAsStringSync('abc');

      final service = WindowsFolderScanService();
      final result = await service.scanFolder(root.path);

      expect(result.status, FolderScanStatus.scanned);
      expect(result.videoCount, 2);
      final files = result.files!;
      expect(files, hasLength(2));
      final seasonFile = files.firstWhere(
        (file) => file.relPath == 'Season 1/episode02.mp4',
      );
      expect(seasonFile.groupKey, 'Season 1');
      expect(seasonFile.fileSize, 5);
      final rootFile = files.firstWhere(
        (file) => file.relPath == 'episode01.mkv',
      );
      expect(rootFile.groupKey, '');
      expect(rootFile.fileSize, 3);
    });
  });
}

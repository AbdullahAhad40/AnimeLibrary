import 'dart:io';
import 'dart:isolate';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/season_group_detector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

void _resultWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'groups': <Map<String, Object?>>[
      <String, Object?>{'groupKey': '', 'videoCount': 2},
      <String, Object?>{'groupKey': 'S2', 'videoCount': 3},
    ],
  });
}

void _malformedWorker(Map<String, Object?> message) {
  final sendPort = message['sendPort']! as SendPort;
  sendPort.send(<String, Object?>{
    'type': 'result',
    'groups': <Object?>[
      <String, Object?>{'groupKey': 42, 'videoCount': 'two'},
    ],
  });
}

void _throwingWorker(Map<String, Object?> message) {
  throw StateError('worker failed');
}

void _hangingWorker(Map<String, Object?> message) {
  ReceivePort().listen((_) {});
}

void main() {
  late TestStorageFixture fixture;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_season_detect_test_');
  });

  tearDown(() {
    fixture.dispose();
  });

  group('IsolateSeasonGroupDetector', () {
    test('detects root-only videos as a single Main group', () async {
      final folder = fixture.createAnimeFolder(
        'Root Only',
        files: [
          'episode01.mkv',
          'episode02.mp4',
          'episode03.avi',
          'notes.txt',
          'cover.jpg',
        ],
      );

      final groups = await detectGroups(folder.path);

      expect(groups, const [DetectedGroup(groupKey: '', videoCount: 3)]);
    });

    test('detects a single subfolder group', () async {
      final folder = fixture.createAnimeFolder(
        'One Subfolder',
        files: ['Season 1/episode01.mkv', 'Season 1/episode02.mkv'],
      );

      final groups = await detectGroups(folder.path);

      expect(groups, const [
        DetectedGroup(groupKey: 'Season 1', videoCount: 2),
      ]);
    });

    test('detects four subfolders in natural order', () async {
      final folder = fixture.createAnimeFolder(
        'Four Subfolders',
        files: [
          'AOTs2/ep01.mkv',
          'AOTs10/ep01.mkv',
          'AOTs1/ep01.mkv',
          'AOTs1/ep02.mkv',
          'AOTs10/ep02.mkv',
          'AOTs3/ep01.mkv',
          'AOTs3/ep02.mkv',
          'AOTs3/ep03.mkv',
          'AOTs2/ep02.mkv',
        ],
      );

      final groups = await detectGroups(folder.path);

      expect(groups, const [
        DetectedGroup(groupKey: 'AOTs1', videoCount: 2),
        DetectedGroup(groupKey: 'AOTs2', videoCount: 2),
        DetectedGroup(groupKey: 'AOTs3', videoCount: 3),
        DetectedGroup(groupKey: 'AOTs10', videoCount: 2),
      ]);
    });

    test('detects root videos plus subfolders with Main first', () async {
      final folder = fixture.createAnimeFolder(
        'Root And Subfolders',
        files: [
          'OVA.mkv',
          'S10/ep01.mkv',
          'S2/ep01.mkv',
          'S2/ep02.mkv',
          'Specials/ep01.mkv',
        ],
      );

      final groups = await detectGroups(folder.path);

      expect(groups, const [
        DetectedGroup(groupKey: '', videoCount: 1),
        DetectedGroup(groupKey: 'S2', videoCount: 2),
        DetectedGroup(groupKey: 'S10', videoCount: 1),
        DetectedGroup(groupKey: 'Specials', videoCount: 1),
      ]);
    });

    test('groups nested videos under their first-level folder', () async {
      final folder = fixture.createAnimeFolder(
        'Nested',
        files: [
          'Season 1/Extras/recap.mkv',
          'Season 1/Bluray/ep01.mkv',
          'Season 2/ep01.mkv',
        ],
      );

      final groups = await detectGroups(folder.path);

      expect(groups, const [
        DetectedGroup(groupKey: 'Season 1', videoCount: 2),
        DetectedGroup(groupKey: 'Season 2', videoCount: 1),
      ]);
    });

    test(
      'returns an empty list for missing, empty, or relative paths',
      () async {
        final empty = fixture.createAnimeFolder('Empty');
        final missing = p.join(fixture.rootDirectory.path, 'does-not-exist');

        expect(await detectGroups(missing), isEmpty);
        expect(await detectGroups(empty.path), isEmpty);
        expect(await detectGroups('relative/folder'), isEmpty);
        expect(await detectGroups('   '), isEmpty);
      },
    );

    test(
      'is read-only: no files, thumbnails, or database rows change',
      () async {
        final folder = fixture.createAnimeFolder(
          'Read Only',
          files: [
            'episode01.mkv',
            'Season 1/episode01.mkv',
            'Season 2/episode01.mkv',
          ],
        );
        final snapshot = fixture.snapshotDirectory(folder);

        final AppDatabase db = createTestDatabase();
        addTearDown(db.close);
        await AnimeRepository(db)
            .insertAnime(title: 'Show', folderPath: folder.path);
        final userDataEntriesBefore = Directory(fixture.userDataDirectory)
            .listSync(recursive: true)
            .map((entity) => entity.path)
            .toSet();

        final groups = await detectGroups(folder.path);

        expect(groups, hasLength(3));
        expect(fixture.snapshotDirectory(folder), snapshot);
        expect(
          Directory(fixture.userDataDirectory)
              .listSync(recursive: true)
              .map((entity) => entity.path)
              .toSet(),
          userDataEntriesBefore,
        );
        expect(fixture.listThumbnails(), isEmpty);
        expect(await AnimeRepository(db).getAllAnime(), hasLength(1));
      },
    );

    test('resolves empty when a cancelled token is supplied', () async {
      final token = ScanCancellationToken()..cancel();
      final folder = fixture.createAnimeFolder(
        'Cancelled Before',
        files: ['episode01.mkv'],
      );

      expect(await detectGroups(folder.path, cancelToken: token), isEmpty);
    });

    test('resolves empty when cancelled while the worker runs', () async {
      final folder = fixture.createAnimeFolder(
        'Cancelled During',
        files: ['episode01.mkv'],
      );
      final detector = IsolateSeasonGroupDetector(workerEntry: _hangingWorker);
      final token = ScanCancellationToken();
      final pending = detector.detectGroups(folder.path, cancelToken: token);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      token.cancel();

      expect(await pending, isEmpty);
    });

    test('parses worker result messages', () async {
      final folder = fixture.createAnimeFolder('Parser');
      final detector = IsolateSeasonGroupDetector(workerEntry: _resultWorker);

      expect(await detector.detectGroups(folder.path), const [
        DetectedGroup(groupKey: '', videoCount: 2),
        DetectedGroup(groupKey: 'S2', videoCount: 3),
      ]);
    });

    test('rejects malformed worker messages safely', () async {
      final folder = fixture.createAnimeFolder('Malformed');
      final detector = IsolateSeasonGroupDetector(
        workerEntry: _malformedWorker,
      );

      expect(await detector.detectGroups(folder.path), isEmpty);
    });

    test('returns empty when the worker throws', () async {
      final folder = fixture.createAnimeFolder('Throwing');
      final detector = IsolateSeasonGroupDetector(workerEntry: _throwingWorker);

      expect(await detector.detectGroups(folder.path), isEmpty);
    });

    test('returns empty when the worker exceeds the deadline', () async {
      final folder = fixture.createAnimeFolder('Timeout');
      final detector = IsolateSeasonGroupDetector(
        deadline: const Duration(milliseconds: 150),
        workerEntry: _hangingWorker,
      );

      expect(await detector.detectGroups(folder.path), isEmpty);
    });
  });

  group('detectedGroupsFromScan', () {
    test('returns empty for non-scanned or file-less results', () {
      expect(detectedGroupsFromScan(const FolderScanResult.missing()), isEmpty);
      expect(
        detectedGroupsFromScan(const FolderScanResult.unknown(reason: 'x')),
        isEmpty,
      );
      expect(
        detectedGroupsFromScan(const FolderScanResult.scanned(0)),
        isEmpty,
      );
    });
  });
}

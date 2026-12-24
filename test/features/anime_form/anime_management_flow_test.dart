import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_storage.dart';

AppDatabase openFileDatabase(TestStorageFixture fixture) {
  return createAppDatabase(
    DatabaseConnection(
      NativeDatabase(File(fixture.databaseFilePath)),
      closeStreamsSynchronously: true,
    ),
  );
}

Future<void> expectSchemaVersionThree(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA user_version').getSingle();
  expect(row.read<int>('user_version'), 3);
}

void main() {
  late TestStorageFixture fixture;
  late Directory animeFolder;
  late Map<String, List<int>> folderSnapshot;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_integration_test_');
    animeFolder = fixture.createAnimeFolder(
      'Integration Show',
      files: ['episode01.mkv', 'season2/episode12.mkv'],
    );
    folderSnapshot = fixture.snapshotDirectory(animeFolder);
  });

  tearDown(() {
    fixture.dispose();
  });

  test(
    'create, edit, and delete persist across file-backed database restarts',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      var db = openFileDatabase(fixture);
      addTearDown(() async => db.close());

      await expectSchemaVersionThree(db);
      final columns = await db.customSelect('PRAGMA table_info(anime)').get();
      final columnNames = columns
          .map((row) => row.read<String>('name'))
          .toList();
      expect(
        columnNames,
        containsAll([
          'id',
          'title',
          'folder_path',
          'thumbnail_path',
          'description',
          'episode_current',
          'episode_total',
          'watch_status',
          'is_favorite',
          'video_count',
          'last_scanned_at',
          'created_at',
          'updated_at',
        ]),
      );
      expect(columnNames, isNot(contains('notes')));

      var animeRepository = AnimeRepository(db);
      var categoryRepository = CategoryRepository(db);
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      var storage = ThumbnailStorageService(fixture.storagePaths);
      var service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );

      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Integration Show',
          folderPath: animeFolder.path,
          description: 'Persisted description',
          episodeCurrent: 3,
          episodeTotal: 12,
          watchStatus: WatchStatusValues.watching,
          isFavorite: true,
          categoryIds: [action.id],
          newPosterSourcePath: oldSource.path,
        ),
      );
      expect(created.videoCount, isNull);
      expect(created.lastScannedAt, isNull);
      expect(
        created.thumbnailPath,
        matches(RegExp('^thumbnails/${created.id}_[a-z0-9]{6}\\.png\$')),
      );
      var posterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      expect(posterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(oldSource.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      await db.close();

      // Reopen the database file and verify user data survives a restart.
      db = openFileDatabase(fixture);
      await expectSchemaVersionThree(db);
      animeRepository = AnimeRepository(db);
      categoryRepository = CategoryRepository(db);
      storage = ThumbnailStorageService(fixture.storagePaths);
      service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );

      var reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.title, 'Integration Show');
      expect(reloaded.folderPath, p.normalize(animeFolder.path));
      expect(reloaded.description, 'Persisted description');
      expect(reloaded.episodeCurrent, 3);
      expect(reloaded.episodeTotal, 12);
      expect(reloaded.watchStatus, WatchStatusValues.watching);
      expect(reloaded.isFavorite, isTrue);
      expect(reloaded.thumbnailPath, created.thumbnailPath);
      expect(reloaded.videoCount, isNull);
      expect(reloaded.lastScannedAt, isNull);
      expect(
        (await animeRepository.getCategoriesForAnime(created.id))
            .map((category) => category.name),
        ['Action'],
      );
      expect(posterFile.existsSync(), isTrue);
      expect(posterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);

      // Simulate future scanner metadata and confirm edits preserve it.
      final scannerTime = DateTime.utc(2025, 6, 7, 8, 9, 10);
      await animeRepository.updateAnime(
        reloaded.copyWith(
          videoCount: const Value(4),
          lastScannedAt: Value(scannerTime),
        ),
      );
      final newBytes = [10, 20, 30, 40, 50];
      final newSource = fixture.writeFile('sources/new.webp', newBytes);
      final edited = await service.updateAnime(
        animeId: created.id,
        input: AnimeSaveInput(
          title: 'Integration Show Updated',
          folderPath: animeFolder.path,
          description: '   ',
          episodeCurrent: 14,
          episodeTotal: 12,
          watchStatus: WatchStatusValues.completed,
          isFavorite: false,
          categoryIds: [drama.id],
          newPosterSourcePath: newSource.path,
        ),
      );

      expect(edited.title, 'Integration Show Updated');
      expect(edited.description, isNull);
      expect(edited.episodeCurrent, 14);
      expect(edited.episodeTotal, 12);
      expect(edited.videoCount, 4);
      expect(edited.lastScannedAt, scannerTime);
      expect(edited.thumbnailPath, isNot(created.thumbnailPath));
      expect(posterFile.existsSync(), isFalse);
      final newPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(edited.thumbnailPath!),
      );
      expect(newPosterFile.existsSync(), isTrue);
      expect(newPosterFile.readAsBytesSync(), newBytes);
      expect(newSource.readAsBytesSync(), newBytes);
      expect(oldSource.existsSync(), isTrue);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      expect(
        (await animeRepository.getCategoriesForAnime(created.id))
            .map((category) => category.name),
        ['Drama'],
      );

      // Restart again to confirm the edit persisted and the schema is intact.
      await db.close();
      db = openFileDatabase(fixture);
      await expectSchemaVersionThree(db);
      animeRepository = AnimeRepository(db);
      storage = ThumbnailStorageService(fixture.storagePaths);
      service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );
      reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.title, 'Integration Show Updated');
      expect(reloaded.videoCount, 4);
      expect(reloaded.lastScannedAt, scannerTime);
      expect(reloaded.thumbnailPath, edited.thumbnailPath);
      expect(newPosterFile.existsSync(), isTrue);

      await service.deleteAnime(created.id);

      expect(await animeRepository.getAnimeById(created.id), isNull);
      final links = await db
          .customSelect('SELECT COUNT(*) AS count FROM anime_category')
          .getSingle();
      expect(links.read<int>('count'), 0);
      expect(newPosterFile.existsSync(), isFalse);
      expect(fixture.listThumbnails(), isEmpty);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      expect(oldSource.existsSync(), isTrue);
      expect(newSource.existsSync(), isTrue);
      await expectSchemaVersionThree(db);
    },
  );

  test(
    'database failures roll back edits and deletes without losing the poster',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newSource = fixture.writeTinyPng('sources/new.png');
      final db = openFileDatabase(fixture);
      addTearDown(() async => db.close());

      final animeRepository = AnimeRepository(db);
      final storage = ThumbnailStorageService(fixture.storagePaths);
      final service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );
      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Stable Show',
          folderPath: animeFolder.path,
          newPosterSourcePath: oldSource.path,
        ),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      expect(oldPosterFile.existsSync(), isTrue);

      await db.customStatement(
        "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      Object? updateError;
      try {
        await service.updateAnime(
          animeId: created.id,
          input: AnimeSaveInput(
            title: 'Blocked Update',
            folderPath: animeFolder.path,
            newPosterSourcePath: newSource.path,
          ),
        );
      } catch (error) {
        updateError = error;
      }
      expect(updateError, isA<PersistenceException>());
      expect(
        (updateError! as PersistenceException).message,
        'Could not update the anime record.',
      );

      final afterFailure = (await animeRepository.getAnimeById(created.id))!;
      expect(afterFailure.title, 'Stable Show');
      expect(afterFailure.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(oldPosterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.listThumbnails().map((entity) => entity.path).toList(), [
        oldPosterFile.path,
      ]);
      expect(newSource.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      await db.customStatement('DROP TRIGGER block_anime_update');

      await db.customStatement(
        "CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await expectLater(
        service.deleteAnime(created.id),
        throwsA(
          isA<PersistenceException>().having(
            (error) => error.message,
            'message',
            'Could not delete the anime record.',
          ),
        ),
      );
      expect(await animeRepository.getAnimeById(created.id), isNotNull);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      await db.customStatement('DROP TRIGGER block_anime_delete');

      // Sanity check that the same record can still be edited afterwards.
      final updated = await service.updateAnime(
        animeId: created.id,
        input: AnimeSaveInput(
          title: 'Recovered Update',
          folderPath: animeFolder.path,
        ),
      );
      expect(updated.title, 'Recovered Update');
      expect(updated.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
    },
  );

  test(
    'scan results, favourites, and re-links persist safely across restarts',
    () async {
      final posterSource = fixture.writeTinyPng('sources/poster.png');
      var db = openFileDatabase(fixture);
      addTearDown(() async => db.close());

      var animeRepository = AnimeRepository(db);
      var storage = ThumbnailStorageService(fixture.storagePaths);
      var service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );

      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Integration Show',
          folderPath: animeFolder.path,
          description: 'Scan target',
          newPosterSourcePath: posterSource.path,
        ),
      );
      final posterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      expect(posterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);

      final originalFolderPath = created.folderPath;
      expect(originalFolderPath, p.normalize(animeFolder.path));

      // A scan result is only written when the stored path matches exactly.
      final firstScannedAt = DateTime.utc(2025, 7, 8, 9, 10, 11);
      expect(
        await animeRepository.updateAnimeScanResult(
          animeId: created.id,
          expectedFolderPath: originalFolderPath,
          videoCount: 5,
          scannedAt: firstScannedAt,
        ),
        isTrue,
      );
      expect(
        await animeRepository.updateAnimeScanResult(
          animeId: created.id,
          expectedFolderPath: p.join(animeFolder.path, 'moved'),
          videoCount: 9,
          scannedAt: firstScannedAt,
        ),
        isFalse,
      );
      expect(
        await animeRepository.updateAnimeScanResult(
          animeId: created.id + 1,
          expectedFolderPath: originalFolderPath,
          videoCount: 9,
          scannedAt: firstScannedAt,
        ),
        isFalse,
      );
      await service.setFavorite(animeId: created.id, isFavorite: true);
      await db.close();

      // Reopen and confirm the scan result and favourite survive a restart.
      db = openFileDatabase(fixture);
      await expectSchemaVersionThree(db);
      animeRepository = AnimeRepository(db);
      storage = ThumbnailStorageService(fixture.storagePaths);
      service = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: storage,
      );

      var reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.folderPath, originalFolderPath);
      expect(reloaded.videoCount, 5);
      expect(reloaded.lastScannedAt, firstScannedAt);
      expect(reloaded.isFavorite, isTrue);
      expect(reloaded.thumbnailPath, created.thumbnailPath);
      expect(posterFile.existsSync(), isTrue);
      expect(posterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);

      // Re-link to a new folder: cached scan metadata is cleared, the poster
      // and other fields survive, and both folders stay untouched on disk.
      final newFolder = fixture.createAnimeFolder(
        'Relinked Show',
        files: ['episode01.mp4'],
      );
      final newFolderSnapshot = fixture.snapshotDirectory(newFolder);
      final relinked = await service.relinkFolder(
        animeId: created.id,
        newFolderPath: newFolder.path,
      );
      expect(relinked.folderPath, p.normalize(newFolder.path));
      expect(relinked.videoCount, isNull);
      expect(relinked.lastScannedAt, isNull);
      expect(relinked.isFavorite, isTrue);
      expect(relinked.title, 'Integration Show');
      expect(relinked.thumbnailPath, created.thumbnailPath);
      expect(relinked.description, 'Scan target');
      expect(relinked.updatedAt.isBefore(reloaded.updatedAt), isFalse);

      // A stale result captured before the re-link must be rejected.
      expect(
        await animeRepository.updateAnimeScanResult(
          animeId: created.id,
          expectedFolderPath: originalFolderPath,
          videoCount: 8,
          scannedAt: DateTime.utc(2025, 8, 1),
        ),
        isFalse,
      );
      reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.folderPath, relinked.folderPath);
      expect(reloaded.videoCount, isNull);
      expect(reloaded.lastScannedAt, isNull);

      // A result for the new path is accepted and does not bump updated_at.
      final secondScannedAt = DateTime.utc(2025, 8, 2, 3, 4, 5);
      expect(
        await animeRepository.updateAnimeScanResult(
          animeId: created.id,
          expectedFolderPath: relinked.folderPath,
          videoCount: 2,
          scannedAt: secondScannedAt,
        ),
        isTrue,
      );
      reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.videoCount, 2);
      expect(reloaded.lastScannedAt, secondScannedAt);
      expect(reloaded.updatedAt, relinked.updatedAt);

      await service.setFavorite(animeId: created.id, isFavorite: false);
      await db.close();

      // Reopen once more: re-link, scan result and favourite all persist.
      db = openFileDatabase(fixture);
      await expectSchemaVersionThree(db);
      animeRepository = AnimeRepository(db);
      reloaded = (await animeRepository.getAnimeById(created.id))!;
      expect(reloaded.folderPath, p.normalize(newFolder.path));
      expect(reloaded.videoCount, 2);
      expect(reloaded.lastScannedAt, secondScannedAt);
      expect(reloaded.isFavorite, isFalse);
      expect(reloaded.thumbnailPath, created.thumbnailPath);
      expect(reloaded.folderPath, relinked.folderPath);
      expect(posterFile.existsSync(), isTrue);
      expect(posterFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      expect(fixture.snapshotDirectory(newFolder), newFolderSnapshot);
    },
  );
}

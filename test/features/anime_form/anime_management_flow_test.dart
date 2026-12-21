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

Future<void> expectSchemaVersionOne(AppDatabase db) async {
  final row = await db.customSelect('PRAGMA user_version').getSingle();
  expect(row.read<int>('user_version'), 1);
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

      await expectSchemaVersionOne(db);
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
      await expectSchemaVersionOne(db);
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
      await expectSchemaVersionOne(db);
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
      await expectSchemaVersionOne(db);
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
}

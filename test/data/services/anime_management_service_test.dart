import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

class _CleanupFailingThumbnailStorage extends ThumbnailStorageService {
  _CleanupFailingThumbnailStorage(super.storagePaths);

  @override
  Future<void> deletePoster(String? storedRelativePath) async {
    throw const PersistenceException('Simulated cleanup failure.');
  }
}

void main() {
  late TestStorageFixture fixture;
  late AppDatabase db;
  late AnimeRepository animeRepository;
  late CategoryRepository categoryRepository;
  late ThumbnailStorageService thumbnailStorage;
  late AnimeManagementService service;
  late Directory animeFolder;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_management_test_');
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    categoryRepository = CategoryRepository(db);
    thumbnailStorage = ThumbnailStorageService(fixture.storagePaths);
    service = AnimeManagementService(
      repository: animeRepository,
      thumbnailStorage: thumbnailStorage,
    );
    animeFolder = fixture.createAnimeFolder(
      'Show',
      files: ['episode01.mkv', 'extras/readme.txt'],
    );
  });

  tearDown(() async {
    await db.close();
    fixture.dispose();
  });

  AnimeSaveInput buildInput({
    String title = 'Show',
    String? folderPath,
    String? description,
    int? current,
    int? total,
    String watchStatus = WatchStatusValues.none,
    bool favorite = false,
    List<int> categories = const [],
    String? posterSourcePath,
    bool removePoster = false,
  }) {
    return AnimeSaveInput(
      title: title,
      folderPath: folderPath ?? animeFolder.path,
      description: description,
      episodeCurrent: current,
      episodeTotal: total,
      watchStatus: watchStatus,
      isFavorite: favorite,
      categoryIds: categories,
      newPosterSourcePath: posterSourcePath,
      removePoster: removePoster,
    );
  }

  Future<void> createBlockUpdateTrigger() async {
    await db.customStatement(
      "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );
  }

  Future<void> dropBlockUpdateTrigger() async {
    await db.customStatement('DROP TRIGGER IF EXISTS block_anime_update');
  }

  Future<void> createBlockDeleteTrigger() async {
    await db.customStatement(
      "CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );
  }

  Future<void> dropBlockDeleteTrigger() async {
    await db.customStatement('DROP TRIGGER IF EXISTS block_anime_delete');
  }

  test(
    'creates an anime with categories, favourite, and current > total',
    () async {
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      final folderSnapshot = fixture.snapshotDirectory(animeFolder);

      final saved = await service.createAnime(
        buildInput(
          title: '  Frieren  ',
          description: '   ',
          current: 12,
          total: 5,
          watchStatus: WatchStatusValues.watching,
          favorite: true,
          categories: [drama.id, action.id, drama.id],
        ),
      );

      expect(saved.title, 'Frieren');
      expect(saved.folderPath, p.normalize(animeFolder.path));
      expect(saved.description, isNull);
      expect(saved.episodeCurrent, 12);
      expect(saved.episodeTotal, 5);
      expect(saved.watchStatus, WatchStatusValues.watching);
      expect(saved.isFavorite, isTrue);
      expect(saved.thumbnailPath, isNull);
      expect(saved.videoCount, isNull);
      expect(saved.lastScannedAt, isNull);
      expect(saved.createdAt.isUtc, isTrue);
      expect(saved.updatedAt.isUtc, isTrue);

      final linked = await animeRepository.getCategoriesForAnime(saved.id);
      expect(linked.map((category) => category.name), ['Action', 'Drama']);
      expect(await animeRepository.getAllAnime(), hasLength(1));
      expect(fixture.listThumbnails(), isEmpty);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
    },
  );

  test(
    'creates an anime with a byte-identical poster and untouched sources',
    () async {
      final source = fixture.writeTinyPng('sources/poster.png');
      final folderSnapshot = fixture.snapshotDirectory(animeFolder);

      final saved = await service.createAnime(
        buildInput(title: 'Poster Show', posterSourcePath: source.path),
      );

      expect(
        saved.thumbnailPath,
        matches(RegExp('^thumbnails/${saved.id}_[a-z0-9]{6}\\.png\$')),
      );
      final copied = File(
        fixture.storagePaths.thumbnailFilePath(saved.thumbnailPath!),
      );
      expect(copied.existsSync(), isTrue);
      expect(copied.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(source.existsSync(), isTrue);
      expect(source.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      expect(saved.videoCount, isNull);
      expect(saved.lastScannedAt, isNull);
    },
  );

  test('rolls back create when poster copy fails', () async {
    final unsupported = fixture.writeFile('sources/poster.gif', [1, 2, 3]);
    final missingPath = p.join(fixture.rootDirectory.path, 'missing.png');

    for (final sourcePath in [missingPath, unsupported.path]) {
      await expectLater(
        service.createAnime(
          buildInput(title: 'Bad Poster', posterSourcePath: sourcePath),
        ),
        throwsA(isA<ValidationException>()),
      );
    }

    expect(await animeRepository.getAllAnime(), isEmpty);
    expect(await _countLinks(db), 0);
    expect(fixture.listThumbnails(), isEmpty);
    expect(unsupported.existsSync(), isTrue);
  });

  test(
    'rolls back create and removes the new poster when DB persistence fails',
    () async {
      final action = await categoryRepository.createCategory('Action');
      final source = fixture.writeTinyPng('sources/poster.png');
      await createBlockUpdateTrigger();
      addTearDown(dropBlockUpdateTrigger);

      await expectLater(
        service.createAnime(
          buildInput(
            title: 'Blocked Create',
            categories: [action.id],
            posterSourcePath: source.path,
          ),
        ),
        throwsA(isA<PersistenceException>()),
      );

      expect(await animeRepository.getAllAnime(), isEmpty);
      expect(await _countLinks(db), 0);
      expect(fixture.listThumbnails(), isEmpty);
      expect(source.existsSync(), isTrue);
    },
  );

  test('rolls back create when a selected category is missing', () async {
    final source = fixture.writeTinyPng('sources/poster.png');

    await expectLater(
      service.createAnime(
        buildInput(
          title: 'Missing Category',
          categories: [999],
          posterSourcePath: source.path,
        ),
      ),
      throwsA(isA<CategoryNotFoundException>()),
    );

    expect(await animeRepository.getAllAnime(), isEmpty);
    expect(await _countLinks(db), 0);
    expect(fixture.listThumbnails(), isEmpty);
    expect(source.existsSync(), isTrue);
  });

  test(
    'edits fields and categories while preserving scanner fields and poster',
    () async {
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      final source = fixture.writeTinyPng('sources/poster.png');
      final created = await service.createAnime(
        buildInput(
          title: 'Original',
          description: 'Original description',
          current: 1,
          total: 12,
          watchStatus: WatchStatusValues.watching,
          favorite: true,
          categories: [action.id],
          posterSourcePath: source.path,
        ),
      );
      final scannerTime = DateTime.utc(2025, 5, 6, 7, 8, 9);
      await animeRepository.updateAnime(
        (await animeRepository.getAnimeById(created.id))!.copyWith(
          videoCount: const Value(9),
          lastScannedAt: Value(scannerTime),
        ),
      );
      final before = (await animeRepository.getAnimeById(created.id))!;

      final saved = await service.updateAnime(
        animeId: created.id,
        input: buildInput(
          title: 'Updated',
          description: 'New description',
          current: 14,
          total: 12,
          watchStatus: WatchStatusValues.completed,
          favorite: false,
          categories: [drama.id],
        ),
      );

      expect(saved.title, 'Updated');
      expect(saved.description, 'New description');
      expect(saved.episodeCurrent, 14);
      expect(saved.episodeTotal, 12);
      expect(saved.watchStatus, WatchStatusValues.completed);
      expect(saved.isFavorite, isFalse);
      expect(saved.videoCount, 9);
      expect(saved.lastScannedAt, scannerTime);
      expect(saved.createdAt, before.createdAt);
      expect(saved.thumbnailPath, before.thumbnailPath);
      expect(
        File(fixture.storagePaths.thumbnailFilePath(before.thumbnailPath!))
            .existsSync(),
        isTrue,
      );
      expect(
        (await animeRepository.getCategoriesForAnime(created.id))
            .map((category) => category.name),
        ['Drama'],
      );
      expect(fixture.listThumbnails(), hasLength(1));
    },
  );

  test(
    'replaces a poster and deletes the old managed file after commit',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newBytes = [9, 8, 7, 6, 5];
      final newSource = fixture.writeFile('sources/new.webp', newBytes);
      final created = await service.createAnime(
        buildInput(title: 'Poster Show', posterSourcePath: oldSource.path),
      );
      final oldThumbnailFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      expect(oldThumbnailFile.existsSync(), isTrue);

      final updated = await service.updateAnime(
        animeId: created.id,
        input: buildInput(
          title: 'Poster Show Updated',
          posterSourcePath: newSource.path,
        ),
      );

      expect(updated.thumbnailPath, isNot(created.thumbnailPath));
      expect(
        updated.thumbnailPath,
        matches(RegExp('^thumbnails/${created.id}_[a-z0-9]{6}\\.webp\$')),
      );
      expect(oldThumbnailFile.existsSync(), isFalse);
      final newFile = File(
        fixture.storagePaths.thumbnailFilePath(updated.thumbnailPath!),
      );
      expect(newFile.existsSync(), isTrue);
      expect(newFile.readAsBytesSync(), newBytes);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(oldSource.existsSync(), isTrue);
      expect(newSource.readAsBytesSync(), newBytes);
    },
  );

  test(
    'preserves the record and poster when poster copy fails during edit',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final action = await categoryRepository.createCategory('Action');
      final created = await service.createAnime(
        buildInput(
          title: 'Stable',
          categories: [action.id],
          posterSourcePath: oldSource.path,
        ),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      final missingPath = p.join(fixture.rootDirectory.path, 'missing.jpg');

      await expectLater(
        service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Should Not Apply',
            favorite: true,
            posterSourcePath: missingPath,
          ),
        ),
        throwsA(isA<ValidationException>()),
      );

      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable');
      expect(after.isFavorite, isFalse);
      expect(after.thumbnailPath, created.thumbnailPath);
      expect(after.updatedAt, created.updatedAt);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(
        (await animeRepository.getCategoriesForAnime(created.id))
            .map((category) => category.name),
        ['Action'],
      );
    },
  );

  test(
    'preserves the record and poster and cleans the new file on DB failure',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newSource = fixture.writeTinyPng('sources/new.png');
      final created = await service.createAnime(
        buildInput(title: 'Stable', posterSourcePath: oldSource.path),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );

      await createBlockUpdateTrigger();
      await expectLater(
        service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Blocked Update',
            posterSourcePath: newSource.path,
          ),
        ),
        throwsA(isA<PersistenceException>()),
      );

      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable');
      expect(after.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(newSource.existsSync(), isTrue);

      // Removing the poster must also leave the old poster intact when the DB
      // update fails.
      await expectLater(
        service.updateAnime(
          animeId: created.id,
          input: buildInput(title: 'Blocked Remove', removePoster: true),
        ),
        throwsA(isA<PersistenceException>()),
      );
      final afterRemoveFailure = (await animeRepository.getAnimeById(
        created.id,
      ))!;
      expect(afterRemoveFailure.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
      await dropBlockUpdateTrigger();
    },
  );

  test(
    'preserves the record and poster when a category disappears on edit',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newSource = fixture.writeTinyPng('sources/new.png');
      final created = await service.createAnime(
        buildInput(title: 'Stable', posterSourcePath: oldSource.path),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );

      await expectLater(
        service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Should Not Apply',
            categories: [12345],
            posterSourcePath: newSource.path,
          ),
        ),
        throwsA(isA<CategoryNotFoundException>()),
      );

      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable');
      expect(after.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(newSource.existsSync(), isTrue);
    },
  );

  test(
    'removes a poster after commit and tolerates a missing old file',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final created = await service.createAnime(
        buildInput(title: 'Poster Show', posterSourcePath: oldSource.path),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );

      final removed = await service.updateAnime(
        animeId: created.id,
        input: buildInput(title: 'No Poster', removePoster: true),
      );

      expect(removed.thumbnailPath, isNull);
      expect(oldPosterFile.existsSync(), isFalse);
      expect(fixture.listThumbnails(), isEmpty);

      final missingThumbnail = await animeRepository.insertAnime(
        title: 'Missing Poster',
        folderPath: animeFolder.path,
        thumbnailPath: 'thumbnails/does_not_exist.jpg',
      );
      final stillMissing = await service.updateAnime(
        animeId: missingThumbnail.id,
        input: buildInput(title: 'Missing Poster', removePoster: true),
      );
      expect(stillMissing.thumbnailPath, isNull);
    },
  );

  test(
    'deletes the record, links, and managed poster without touching the folder',
    () async {
      final action = await categoryRepository.createCategory('Action');
      final source = fixture.writeTinyPng('sources/poster.png');
      final folderSnapshot = fixture.snapshotDirectory(animeFolder);
      final created = await service.createAnime(
        buildInput(
          title: 'To Delete',
          categories: [action.id],
          posterSourcePath: source.path,
        ),
      );
      final posterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      expect(posterFile.existsSync(), isTrue);
      expect(await _countLinks(db), 1);

      await service.deleteAnime(created.id);

      expect(await animeRepository.getAnimeById(created.id), isNull);
      expect(await _countLinks(db), 0);
      expect(posterFile.existsSync(), isFalse);
      expect(fixture.listThumbnails(), isEmpty);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
      expect(source.existsSync(), isTrue);
    },
  );

  test('deletes a record whose managed thumbnail is already missing', () async {
    final anime = await animeRepository.insertAnime(
      title: 'Missing Poster',
      folderPath: animeFolder.path,
      thumbnailPath: 'thumbnails/missing_file.jpg',
    );

    await service.deleteAnime(anime.id);

    expect(await animeRepository.getAnimeById(anime.id), isNull);
  });

  test('keeps the record and poster when DB deletion fails', () async {
    final source = fixture.writeTinyPng('sources/poster.png');
    final created = await service.createAnime(
      buildInput(title: 'Safe', posterSourcePath: source.path),
    );
    final posterFile = File(
      fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
    );
    await createBlockDeleteTrigger();
    addTearDown(dropBlockDeleteTrigger);

    await expectLater(
      service.deleteAnime(created.id),
      throwsA(isA<PersistenceException>()),
    );

    expect(await animeRepository.getAnimeById(created.id), isNotNull);
    expect(posterFile.existsSync(), isTrue);
  });

  test(
    'reports the original DB error when cleanup of a new poster also fails',
    () async {
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newSource = fixture.writeTinyPng('sources/new.png');
      final created = await service.createAnime(
        buildInput(title: 'Stable', posterSourcePath: oldSource.path),
      );
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      final failingService = AnimeManagementService(
        repository: animeRepository,
        thumbnailStorage: _CleanupFailingThumbnailStorage(fixture.storagePaths),
      );
      await createBlockUpdateTrigger();
      addTearDown(dropBlockUpdateTrigger);

      Object? caught;
      try {
        await failingService.updateAnime(
          animeId: created.id,
          input: buildInput(title: 'Blocked', posterSourcePath: newSource.path),
        );
      } catch (error) {
        caught = error;
      }

      expect(caught, isA<PersistenceException>());
      expect(
        (caught! as PersistenceException).message,
        'Could not update the anime record.',
      );
      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable');
      expect(after.thumbnailPath, created.thumbnailPath);
      expect(oldPosterFile.existsSync(), isTrue);
    },
  );

  test('validates submission fields and duplicate-folder lookups', () async {
    final notAFolder = fixture.writeTinyPng('sources/poster.png');
    final missingFolder = p.join(fixture.rootDirectory.path, 'missing-folder');
    final poster = fixture.writeTinyPng('sources/poster.png');

    await expectLater(
      service.createAnime(buildInput(title: '   ')),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(folderPath: 'relative/folder')),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(folderPath: missingFolder)),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(folderPath: notAFolder.path)),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(current: -1)),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(total: -2)),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(buildInput(watchStatus: 'invalid')),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      service.createAnime(
        buildInput(posterSourcePath: poster.path, removePoster: true),
      ),
      throwsA(isA<ValidationException>()),
    );

    expect(await animeRepository.getAllAnime(), isEmpty);

    final first = await service.createAnime(buildInput(title: 'First'));
    final duplicate = await service.findDuplicateFolder(
      p.normalize(animeFolder.path).toUpperCase(),
    );
    expect(duplicate?.id, first.id);
    expect(
      await service.findDuplicateFolder(
        animeFolder.path,
        excludingAnimeId: first.id,
      ),
      isNull,
    );
    final normalizedVariant = p.join(animeFolder.path, 'sub', '..');
    expect(
      (await service.findDuplicateFolder(normalizedVariant))?.id,
      first.id,
    );

    final second = await service.createAnime(buildInput(title: 'Second'));
    expect(second.folderPath, first.folderPath);
    expect(
      (await service.findDuplicateFolder(
        animeFolder.path,
        excludingAnimeId: first.id,
      ))?.id,
      second.id,
    );
    expect(await service.findDuplicateFolder('relative/path'), isNull);
  });

  test(
    'relinkFolder validates empty, relative, missing, and file paths',
    () async {
      final anime = await service.createAnime(buildInput(title: 'Relink'));
      final notAFolder = fixture.writeTinyPng('sources/not-a-folder.png');
      final missingFolder = p.join(
        fixture.rootDirectory.path,
        'no-such-folder',
      );

      expect(
        () => service.relinkFolder(animeId: anime.id, newFolderPath: '   '),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            'Choose an anime folder.',
          ),
        ),
      );
      expect(
        () => service.relinkFolder(
          animeId: anime.id,
          newFolderPath: 'relative/folder',
        ),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            'Enter an absolute folder path.',
          ),
        ),
      );
      for (final invalidPath in [missingFolder, notAFolder.path]) {
        expect(
          () => service.relinkFolder(
            animeId: anime.id,
            newFolderPath: invalidPath,
          ),
          throwsA(
            isA<ValidationException>().having(
              (error) => error.message,
              'message',
              'The selected anime folder does not exist.',
            ),
          ),
          reason: invalidPath,
        );
      }

      final unchanged = (await animeRepository.getAnimeById(anime.id))!;
      expect(unchanged.folderPath, anime.folderPath);
      expect(unchanged.updatedAt, anime.updatedAt);
    },
  );

  test('relinkFolder clears scan metadata and preserves poster, categories, and folder contents', () async {
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    final source = fixture.writeTinyPng('sources/poster.png');
    final created = await service.createAnime(
      buildInput(
        title: 'Relink Show',
        description: 'Stays intact',
        current: 6,
        total: 12,
        watchStatus: WatchStatusValues.watching,
        favorite: true,
        categories: [drama.id, action.id],
        posterSourcePath: source.path,
      ),
    );
    final scanTime = DateTime.utc(2025, 8, 9, 10, 11, 12);
    await animeRepository.updateAnime(
      (await animeRepository.getAnimeById(
        created.id,
      ))!.copyWith(videoCount: const Value(11), lastScannedAt: Value(scanTime)),
    );
    final before = (await animeRepository.getAnimeById(created.id))!;
    final newFolder = fixture.createAnimeFolder(
      'NewHome',
      files: ['episode01.mkv', 'Season 1/episode02.mp4'],
    );
    final oldSnapshot = fixture.snapshotDirectory(animeFolder);
    final newSnapshot = fixture.snapshotDirectory(newFolder);
    final posterFile = File(
      fixture.storagePaths.thumbnailFilePath(before.thumbnailPath!),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final relinked = await service.relinkFolder(
      animeId: created.id,
      newFolderPath: '  ${p.join(newFolder.path, 'nested', '..')}  ',
    );

    expect(relinked.folderPath, p.normalize(newFolder.path));
    expect(relinked.videoCount, isNull);
    expect(relinked.lastScannedAt, isNull);
    expect(relinked.updatedAt.isAfter(before.updatedAt), isTrue);
    expect(relinked.createdAt, before.createdAt);
    expect(relinked.title, 'Relink Show');
    expect(relinked.description, 'Stays intact');
    expect(relinked.episodeCurrent, 6);
    expect(relinked.episodeTotal, 12);
    expect(relinked.watchStatus, WatchStatusValues.watching);
    expect(relinked.isFavorite, isTrue);
    expect(relinked.thumbnailPath, before.thumbnailPath);
    expect(posterFile.existsSync(), isTrue);
    expect(
      (await animeRepository.getCategoriesForAnime(created.id))
          .map((category) => category.name),
      ['Action', 'Drama'],
    );
    expect(fixture.snapshotDirectory(animeFolder), oldSnapshot);
    expect(fixture.snapshotDirectory(newFolder), newSnapshot);

    await expectLater(
      service.relinkFolder(animeId: 9999, newFolderPath: newFolder.path),
      throwsA(isA<AnimeNotFoundException>()),
    );
  });

  test(
    'setFavorite delegates to the repository and returns the saved record',
    () async {
      final created = await service.createAnime(
        buildInput(
          title: 'Favourite Show',
          description: 'Unchanged',
          watchStatus: WatchStatusValues.watching,
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final favorited = await service.setFavorite(
        animeId: created.id,
        isFavorite: true,
      );

      expect(favorited.id, created.id);
      expect(favorited.isFavorite, isTrue);
      expect(favorited.updatedAt.isAfter(created.updatedAt), isTrue);
      expect(favorited.title, 'Favourite Show');
      expect(favorited.description, 'Unchanged');
      expect(favorited.watchStatus, WatchStatusValues.watching);
      expect(favorited.folderPath, created.folderPath);
      expect(favorited.createdAt, created.createdAt);

      final unfavorited = await service.setFavorite(
        animeId: created.id,
        isFavorite: false,
      );
      expect(unfavorited.isFavorite, isFalse);

      await expectLater(
        service.setFavorite(animeId: 9999, isFavorite: true),
        throwsA(isA<AnimeNotFoundException>()),
      );
    },
  );

  test(
    'watchAllAnime emits ordered records and refreshes after writes',
    () async {
      final emissions = <List<String>>[];
      final subscription = animeRepository.watchAllAnime().listen(
        (records) =>
            emissions.add(records.map((record) => record.title).toList()),
      );
      addTearDown(subscription.cancel);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      await service.createAnime(buildInput(title: 'First'));
      await service.createAnime(buildInput(title: 'Second'));
      await Future<void>.delayed(const Duration(milliseconds: 50));

      expect(emissions, isNotEmpty);
      expect(emissions.last, ['First', 'Second']);
    },
  );
}

Future<int> _countLinks(AppDatabase db) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS link_count FROM anime_category')
      .getSingle();
  return row.read<int>('link_count');
}

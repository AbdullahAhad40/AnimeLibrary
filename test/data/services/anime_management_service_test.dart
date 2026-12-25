import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/episode_models.dart';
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
  late EpisodeRepository episodeRepository;
  late ThumbnailStorageService thumbnailStorage;
  late AnimeManagementService service;
  late Directory animeFolder;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_management_test_');
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    categoryRepository = CategoryRepository(db);
    episodeRepository = EpisodeRepository(db);
    thumbnailStorage = ThumbnailStorageService(fixture.storagePaths);
    service = AnimeManagementService(
      repository: animeRepository,
      thumbnailStorage: thumbnailStorage,
      episodeRepository: episodeRepository,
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
    List<SeasonPosterChange> seasonPosters = const [],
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
      seasonPosterChanges: seasonPosters,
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

  group('season posters', () {
    test('create copies season posters with season naming and creates group rows on demand', () async {
      final season1 = fixture.writeTinyPng('sources/season1.png');
      final season2 = fixture.writeFile('sources/season2.jpg', [7, 7, 7]);
      final folderSnapshot = fixture.snapshotDirectory(animeFolder);

      final created = await service.createAnime(
        buildInput(
          title: 'Season Show',
          seasonPosters: [
            SeasonPosterChange(groupKey: 'AOTs1', newSourcePath: season1.path),
            SeasonPosterChange(groupKey: 'AOTs2', newSourcePath: season2.path),
          ],
        ),
      );

      expect(created.thumbnailPath, isNull);
      final thumbnails = await episodeRepository.getGroupThumbnails(created.id);
      expect(thumbnails.keys.toSet(), {'AOTs1', 'AOTs2'});
      for (final path in thumbnails.values) {
        expect(
          path,
          matches(
            RegExp('^thumbnails/${created.id}_s_[a-z0-9]{6}\\.(png|jpg)\$'),
          ),
        );
      }
      expect(thumbnails['AOTs1'], endsWith('.png'));
      expect(thumbnails['AOTs2'], endsWith('.jpg'));
      expect(
        File(fixture.storagePaths.thumbnailFilePath(thumbnails['AOTs1']!))
            .readAsBytesSync(),
        season1.readAsBytesSync(),
      );
      expect(
        File(fixture.storagePaths.thumbnailFilePath(thumbnails['AOTs2']!))
            .readAsBytesSync(),
        [7, 7, 7],
      );
      expect(fixture.listThumbnails(), hasLength(2));
      final groups = await episodeRepository.getEpisodeGroups(created.id);
      expect(groups.map((group) => group.groupKey).toList(), [
        'AOTs1',
        'AOTs2',
      ]);
      expect(groups.map((group) => group.sortOrder).toList(), [0, 1]);
      expect(season1.existsSync(), isTrue);
      expect(season2.existsSync(), isTrue);
      expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
    });

    test(
      'update replaces a season poster and deletes the old file after commit',
      () async {
        final oldSource = fixture.writeTinyPng('sources/old-s1.png');
        final newSource = fixture.writeTinyPng('sources/new-s1.png');
        final created = await service.createAnime(
          buildInput(
            title: 'Replace Season',
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'AOTs1',
                newSourcePath: oldSource.path,
              ),
            ],
          ),
        );
        final oldStored = (await episodeRepository.getGroupThumbnails(
          created.id,
        ))['AOTs1']!;
        final oldFile = File(fixture.storagePaths.thumbnailFilePath(oldStored));
        expect(oldFile.existsSync(), isTrue);

        await service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Replace Season',
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'AOTs1',
                newSourcePath: newSource.path,
              ),
            ],
          ),
        );

        final newStored = (await episodeRepository.getGroupThumbnails(
          created.id,
        ))['AOTs1']!;
        expect(newStored, isNot(oldStored));
        expect(
          newStored,
          matches(RegExp('^thumbnails/${created.id}_s_[a-z0-9]{6}\\.png\$')),
        );
        final newFile = File(fixture.storagePaths.thumbnailFilePath(newStored));
        expect(newFile.existsSync(), isTrue);
        expect(oldFile.existsSync(), isFalse);
        expect(fixture.listThumbnails().single.path, newFile.path);
        expect(newSource.existsSync(), isTrue);
      },
    );

    test('update removes a season poster, keeps the group row, and deletes the file', () async {
      final source = fixture.writeTinyPng('sources/s3.png');
      final created = await service.createAnime(
        buildInput(
          title: 'Remove Season',
          seasonPosters: [
            SeasonPosterChange(groupKey: 'AOTs3', newSourcePath: source.path),
          ],
        ),
      );
      final stored = (await episodeRepository.getGroupThumbnails(
        created.id,
      ))['AOTs3']!;
      final file = File(fixture.storagePaths.thumbnailFilePath(stored));
      expect(file.existsSync(), isTrue);

      await service.updateAnime(
        animeId: created.id,
        input: buildInput(
          title: 'Remove Season',
          seasonPosters: const [
            SeasonPosterChange(groupKey: 'AOTs3', remove: true),
          ],
        ),
      );

      expect(await episodeRepository.getGroupThumbnails(created.id), isEmpty);
      final groups = await episodeRepository.getEpisodeGroups(created.id);
      expect(groups.single.groupKey, 'AOTs3');
      expect(groups.single.thumbnailPath, isNull);
      expect(file.existsSync(), isFalse);
      expect(fixture.listThumbnails(), isEmpty);
      expect(source.existsSync(), isTrue);

      // Repeating the removal or clearing an unknown season creates no row.
      await service.updateAnime(
        animeId: created.id,
        input: buildInput(
          title: 'Remove Season',
          seasonPosters: const [
            SeasonPosterChange(groupKey: 'AOTs3', remove: true),
            SeasonPosterChange(groupKey: 'AOTs9', remove: true),
          ],
        ),
      );
      expect(
        (await episodeRepository.getEpisodeGroups(created.id))
            .map((group) => group.groupKey),
        ['AOTs3'],
      );
    });

    test(
      'update without season changes leaves season posters and files untouched',
      () async {
        final source = fixture.writeTinyPng('sources/keep.png');
        final created = await service.createAnime(
          buildInput(
            title: 'Keep Season',
            seasonPosters: [
              SeasonPosterChange(groupKey: 'AOTs1', newSourcePath: source.path),
            ],
          ),
        );
        final stored = (await episodeRepository.getGroupThumbnails(
          created.id,
        ))['AOTs1']!;
        final file = File(fixture.storagePaths.thumbnailFilePath(stored));

        final updated = await service.updateAnime(
          animeId: created.id,
          input: buildInput(title: 'Renamed Only'),
        );

        expect(updated.title, 'Renamed Only');
        expect(await episodeRepository.getGroupThumbnails(created.id), {
          'AOTs1': stored,
        });
        expect(file.existsSync(), isTrue);
        expect(fixture.listThumbnails().single.path, file.path);
        expect(source.existsSync(), isTrue);
      },
    );

    test(
      'same source image can be used for several seasons as separate files',
      () async {
        final shared = fixture.writeTinyPng('sources/shared.png');
        final created = await service.createAnime(
          buildInput(
            title: 'Shared Poster',
            seasonPosters: [
              SeasonPosterChange(groupKey: 'S1', newSourcePath: shared.path),
              SeasonPosterChange(groupKey: 'S2', newSourcePath: shared.path),
            ],
          ),
        );

        final posters = await episodeRepository.getGroupThumbnails(created.id);
        expect(posters, hasLength(2));
        expect(posters['S1'], isNot(posters['S2']));
        final s1 = File(fixture.storagePaths.thumbnailFilePath(posters['S1']!));
        final s2 = File(fixture.storagePaths.thumbnailFilePath(posters['S2']!));
        expect(s1.existsSync(), isTrue);
        expect(s2.existsSync(), isTrue);
        expect(s1.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
        expect(s2.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
        expect(fixture.listThumbnails(), hasLength(2));
        expect(shared.existsSync(), isTrue);

        await service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Shared Poster',
            seasonPosters: const [
              SeasonPosterChange(groupKey: 'S1', remove: true),
            ],
          ),
        );

        expect(await episodeRepository.getGroupThumbnails(created.id), {
          'S2': posters['S2'],
        });
        expect(s1.existsSync(), isFalse);
        expect(s2.existsSync(), isTrue);
      },
    );

    test('failed season poster update rolls back the transaction and removes new files', () async {
      final oldSource = fixture.writeTinyPng('sources/old-s1.png');
      final newSource = fixture.writeTinyPng('sources/new-s1.png');
      final mainSource = fixture.writeTinyPng('sources/main.png');
      final created = await service.createAnime(
        buildInput(
          title: 'Stable Season',
          posterSourcePath: mainSource.path,
          seasonPosters: [
            SeasonPosterChange(
              groupKey: 'AOTs1',
              newSourcePath: oldSource.path,
            ),
          ],
        ),
      );
      final oldStored = (await episodeRepository.getGroupThumbnails(
        created.id,
      ))['AOTs1']!;
      final oldFile = File(fixture.storagePaths.thumbnailFilePath(oldStored));
      final mainFile = File(
        fixture.storagePaths.thumbnailFilePath(created.thumbnailPath!),
      );
      await db.customStatement(
        "CREATE TRIGGER block_group_update BEFORE UPDATE ON episode_group "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      addTearDown(() async {
        await db.customStatement('DROP TRIGGER IF EXISTS block_group_update');
      });

      await expectLater(
        service.updateAnime(
          animeId: created.id,
          input: buildInput(
            title: 'Should Not Apply',
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'AOTs1',
                newSourcePath: newSource.path,
              ),
            ],
          ),
        ),
        throwsA(isA<PersistenceException>()),
      );

      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable Season');
      expect(await episodeRepository.getGroupThumbnails(created.id), {
        'AOTs1': oldStored,
      });
      expect(oldFile.existsSync(), isTrue);
      expect(mainFile.existsSync(), isTrue);
      expect(fixture.listThumbnails().map((entity) => entity.path).toSet(), {
        oldFile.path,
        mainFile.path,
      });
      expect(newSource.existsSync(), isTrue);
    });

    test(
      'failed season poster create rolls back and removes already copied files',
      () async {
        final valid = fixture.writeTinyPng('sources/valid.png');
        final missingPath = p.join(
          fixture.rootDirectory.path,
          'sources',
          'missing.png',
        );

        await expectLater(
          service.createAnime(
            buildInput(
              title: 'Broken Season',
              seasonPosters: [
                SeasonPosterChange(
                  groupKey: 'AOTs1',
                  newSourcePath: valid.path,
                ),
                SeasonPosterChange(
                  groupKey: 'AOTs2',
                  newSourcePath: missingPath,
                ),
              ],
            ),
          ),
          throwsA(isA<ValidationException>()),
        );

        expect(await animeRepository.getAllAnime(), isEmpty);
        expect(await db.select(db.episodeGroupTable).get(), isEmpty);
        expect(fixture.listThumbnails(), isEmpty);
        expect(valid.existsSync(), isTrue);
      },
    );

    test(
      'deleteAnime removes the main poster and every season poster file',
      () async {
        final mainSource = fixture.writeTinyPng('sources/main.png');
        final s1 = fixture.writeTinyPng('sources/s1.png');
        final s2 = fixture.writeTinyPng('sources/s2.png');
        final created = await service.createAnime(
          buildInput(
            title: 'Delete Seasons',
            posterSourcePath: mainSource.path,
            seasonPosters: [
              SeasonPosterChange(groupKey: 'AOTs1', newSourcePath: s1.path),
              SeasonPosterChange(groupKey: 'AOTs2', newSourcePath: s2.path),
            ],
          ),
        );
        final folderSnapshot = fixture.snapshotDirectory(animeFolder);
        expect(fixture.listThumbnails(), hasLength(3));

        await service.deleteAnime(created.id);

        expect(await animeRepository.getAnimeById(created.id), isNull);
        expect(await db.select(db.episodeGroupTable).get(), isEmpty);
        expect(fixture.listThumbnails(), isEmpty);
        expect(fixture.snapshotDirectory(animeFolder), folderSnapshot);
        expect(mainSource.existsSync(), isTrue);
        expect(s1.existsSync(), isTrue);
        expect(s2.existsSync(), isTrue);
      },
    );

    test('rejects a Main season poster and ignores no-op changes', () async {
      final source = fixture.writeTinyPng('sources/poster.png');
      await expectLater(
        service.createAnime(
          buildInput(
            title: 'Main Poster Season',
            seasonPosters: [
              SeasonPosterChange(groupKey: '', newSourcePath: source.path),
            ],
          ),
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(await animeRepository.getAllAnime(), isEmpty);
      expect(fixture.listThumbnails(), isEmpty);

      final created = await service.createAnime(
        buildInput(
          title: 'No-op Season',
          seasonPosters: const [SeasonPosterChange(groupKey: 'AOTs1')],
        ),
      );
      expect(await episodeRepository.getEpisodeGroups(created.id), isEmpty);
      expect(fixture.listThumbnails(), isEmpty);
    });

    test('setSeasonPoster copies a season poster on demand and replaces the old file', () async {
      final created = await service.createAnime(
        buildInput(title: 'Inline Season'),
      );
      final firstSource = fixture.writeTinyPng('sources/inline-1.png');
      final secondSource = fixture.writeTinyPng('sources/inline-2.png');

      await service.setSeasonPoster(
        animeId: created.id,
        groupKey: 'Season 2',
        sourcePath: firstSource.path,
      );
      final firstStored = (await episodeRepository.getGroupThumbnails(
        created.id,
      ))['Season 2']!;
      expect(
        firstStored,
        matches(RegExp('^thumbnails/${created.id}_s_[a-z0-9]{6}\\.png\$')),
      );
      final firstFile = File(
        fixture.storagePaths.thumbnailFilePath(firstStored),
      );
      expect(firstFile.existsSync(), isTrue);
      final groups = await episodeRepository.getEpisodeGroups(created.id);
      expect(groups.single.groupKey, 'Season 2');
      expect(groups.single.thumbnailPath, firstStored);

      await service.setSeasonPoster(
        animeId: created.id,
        groupKey: 'Season 2',
        sourcePath: secondSource.path,
      );
      final secondStored = (await episodeRepository.getGroupThumbnails(
        created.id,
      ))['Season 2']!;
      expect(secondStored, isNot(firstStored));
      final secondFile = File(
        fixture.storagePaths.thumbnailFilePath(secondStored),
      );
      expect(secondFile.existsSync(), isTrue);
      expect(firstFile.existsSync(), isFalse);
      expect(fixture.listThumbnails().single.path, secondFile.path);
      expect(firstSource.existsSync(), isTrue);
      expect(secondSource.existsSync(), isTrue);
    });

    test(
      'setSeasonPoster failure keeps the old poster and removes the copy',
      () async {
        final oldSource = fixture.writeTinyPng('sources/inline-old.png');
        final newSource = fixture.writeTinyPng('sources/inline-new.png');
        final created = await service.createAnime(
          buildInput(
            title: 'Inline Failure',
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'Season 1',
                newSourcePath: oldSource.path,
              ),
            ],
          ),
        );
        final oldStored = (await episodeRepository.getGroupThumbnails(
          created.id,
        ))['Season 1']!;
        final oldFile = File(fixture.storagePaths.thumbnailFilePath(oldStored));
        await db.customStatement(
          "CREATE TRIGGER block_group_update BEFORE UPDATE ON episode_group "
          "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
        );
        addTearDown(() async {
          await db.customStatement('DROP TRIGGER IF EXISTS block_group_update');
        });

        await expectLater(
          service.setSeasonPoster(
            animeId: created.id,
            groupKey: 'Season 1',
            sourcePath: newSource.path,
          ),
          throwsA(isA<PersistenceException>()),
        );

        expect(await episodeRepository.getGroupThumbnails(created.id), {
          'Season 1': oldStored,
        });
        expect(oldFile.existsSync(), isTrue);
        expect(fixture.listThumbnails().single.path, oldFile.path);
        expect(newSource.existsSync(), isTrue);

        await expectLater(
          service.setSeasonPoster(
            animeId: created.id,
            groupKey: '',
            sourcePath: newSource.path,
          ),
          throwsA(isA<ValidationException>()),
        );
        await expectLater(
          service.setSeasonPoster(
            animeId: 9999,
            groupKey: 'Season 1',
            sourcePath: newSource.path,
          ),
          throwsA(isA<AnimeNotFoundException>()),
        );
      },
    );
  });

  group('bulk favourite and delete operations', () {
    Future<AnimeRecord> createWithFolder(
      String title, {
      bool favorite = false,
      String? posterSourcePath,
      List<SeasonPosterChange> seasonPosters = const [],
    }) {
      final folder = fixture.createAnimeFolder(
        title.replaceAll(' ', '_'),
        files: ['episode01.mkv'],
      );
      return service.createAnime(
        buildInput(
          title: title,
          folderPath: folder.path,
          favorite: favorite,
          posterSourcePath: posterSourcePath,
          seasonPosters: seasonPosters,
        ),
      );
    }

    Future<void> resetUpdatedAt(int animeId, DateTime value) async {
      await (db.update(db.animeTable)
            ..where((table) => table.id.equals(animeId)))
          .write(AnimeTableCompanion(updatedAt: Value(value)));
    }

    test(
      'setFavorites(true) favourites mixed selection and keeps others untouched',
      () async {
        final homeRepo = HomeCollectionRepository(db);
        final category = await categoryRepository.createCategory('Action');
        final custom = await homeRepo.createCollection('Custom');
        final posterSource = fixture.writeTinyPng('sources/kept.png');
        final selectedPlain = await createWithFolder('Alpha');
        final alreadyFavourite = await createWithFolder(
          'Beta',
          favorite: true,
        );
        final untouched = await createWithFolder(
          'Gamma',
          posterSourcePath: posterSource.path,
        );
        await animeRepository.setCategoriesForAnime(selectedPlain.id, [
          category.id,
        ]);
        await animeRepository.setCategoriesForAnime(untouched.id, [
          category.id,
        ]);
        await homeRepo.applyCollectionChanges(
          animeIds: [selectedPlain.id, alreadyFavourite.id],
          addCollectionIds: [custom.id],
        );
        final oldTime = DateTime.utc(2024, 1, 2, 3, 4, 5);
        await resetUpdatedAt(selectedPlain.id, oldTime);
        await resetUpdatedAt(alreadyFavourite.id, oldTime);
        await resetUpdatedAt(untouched.id, oldTime);
        final untouchedBefore = (await animeRepository.getAnimeById(
          untouched.id,
        ))!;
        final untouchedPoster = File(
          fixture.storagePaths.thumbnailFilePath(
            untouchedBefore.thumbnailPath!,
          ),
        );

        final result = await service.setFavorites(
          animeIds: [
            selectedPlain.id,
            alreadyFavourite.id,
            selectedPlain.id,
            9999,
            alreadyFavourite.id,
          ],
          isFavorite: true,
        );

        expect(result.changedCount, 1);
        expect(result.unchangedCount, 1);
        expect(result.missingCount, 1);

        final defaultTab = (await homeRepo.getCollections()).singleWhere(
          (tab) => tab.isDefault,
        );
        final memberships = await homeRepo.getMemberships();
        final afterPlain = (await animeRepository.getAnimeById(
          selectedPlain.id,
        ))!;
        final afterFavourite = (await animeRepository.getAnimeById(
          alreadyFavourite.id,
        ))!;
        final afterUntouched = (await animeRepository.getAnimeById(
          untouched.id,
        ))!;

        expect(afterPlain.isFavorite, isTrue);
        expect(afterPlain.updatedAt.isAfter(oldTime), isTrue);
        expect(afterFavourite.isFavorite, isTrue);
        expect(afterFavourite.updatedAt, oldTime);
        expect(memberships[selectedPlain.id], {
          defaultTab.id,
          custom.id,
        });
        expect(memberships[alreadyFavourite.id], {
          defaultTab.id,
          custom.id,
        });
        expect(
          (await animeRepository.getCategoriesForAnime(selectedPlain.id))
              .map((category) => category.id),
          [category.id],
        );

        expect(afterUntouched.isFavorite, isFalse);
        expect(afterUntouched.updatedAt, oldTime);
        expect(memberships.containsKey(untouched.id), isFalse);
        expect(
          (await animeRepository.getCategoriesForAnime(untouched.id))
              .map((category) => category.id),
          [category.id],
        );
        expect(untouchedPoster.existsSync(), isTrue);
      },
    );

    test(
      'setFavorites(false) removes Default membership, keeps custom membership, and is idempotent',
      () async {
        final homeRepo = HomeCollectionRepository(db);
        final custom = await homeRepo.createCollection('Custom');
        final favouriteA = await createWithFolder('Alpha', favorite: true);
        final favouriteB = await createWithFolder('Beta', favorite: true);
        final plain = await createWithFolder('Gamma');
        final customOnly = await createWithFolder('Delta');
        await homeRepo.applyCollectionChanges(
          animeIds: [
            favouriteA.id,
            favouriteB.id,
            plain.id,
            customOnly.id,
          ],
          addCollectionIds: [custom.id],
        );
        final oldTime = DateTime.utc(2024, 2, 3, 4, 5, 6);
        for (final anime in [favouriteA, favouriteB, plain, customOnly]) {
          await resetUpdatedAt(anime.id, oldTime);
        }
        final defaultTab = (await homeRepo.getCollections()).singleWhere(
          (tab) => tab.isDefault,
        );

        final result = await service.setFavorites(
          animeIds: [favouriteA.id, favouriteB.id, plain.id, 7777],
          isFavorite: false,
        );

        expect(result.changedCount, 2);
        expect(result.unchangedCount, 1);
        expect(result.missingCount, 1);

        final memberships = await homeRepo.getMemberships();
        final afterA = (await animeRepository.getAnimeById(favouriteA.id))!;
        final afterB = (await animeRepository.getAnimeById(favouriteB.id))!;
        final afterPlain = (await animeRepository.getAnimeById(plain.id))!;
        final afterCustomOnly = (await animeRepository.getAnimeById(
          customOnly.id,
        ))!;

        expect(afterA.isFavorite, isFalse);
        expect(afterB.isFavorite, isFalse);
        expect(afterA.updatedAt.isAfter(oldTime), isTrue);
        expect(afterB.updatedAt, afterA.updatedAt);
        expect(memberships[favouriteA.id], {custom.id});
        expect(memberships[favouriteB.id], {custom.id});
        expect(memberships[favouriteA.id]!.contains(defaultTab.id), isFalse);
        expect(afterPlain.updatedAt, oldTime);
        expect(afterPlain.isFavorite, isFalse);
        expect(memberships[plain.id], {custom.id});
        expect(afterCustomOnly.isFavorite, isFalse);
        expect(afterCustomOnly.updatedAt, oldTime);
        expect(memberships[customOnly.id], {custom.id});

        final repeat = await service.setFavorites(
          animeIds: [favouriteA.id, favouriteB.id, plain.id, customOnly.id],
          isFavorite: false,
        );

        expect(repeat.changedCount, 0);
        expect(repeat.unchangedCount, 4);
        expect(repeat.missingCount, 0);
        expect(
          (await animeRepository.getAnimeById(favouriteA.id))!.updatedAt,
          afterA.updatedAt,
        );
        expect(
          (await animeRepository.getAnimeById(favouriteB.id))!.updatedAt,
          afterB.updatedAt,
        );
        expect(
          (await animeRepository.getAnimeById(plain.id))!.updatedAt,
          oldTime,
        );
        expect(
          (await animeRepository.getAnimeById(customOnly.id))!.updatedAt,
          oldTime,
        );
      },
    );

    test('bulk operations handle empty input', () async {
      final favorites = await service.setFavorites(
        animeIds: const <int>[],
        isFavorite: true,
      );
      expect(favorites.changedCount, 0);
      expect(favorites.unchangedCount, 0);
      expect(favorites.missingCount, 0);

      final deleted = await service.deleteAnimes(const <int>[]);
      expect(deleted.deletedCount, 0);
      expect(deleted.missingCount, 0);
    });

    test('setFavorites rolls back completely when persistence fails', () async {
      final plain = await createWithFolder('Alpha');
      final oldTime = DateTime.utc(2024, 3, 4);
      await resetUpdatedAt(plain.id, oldTime);
      final homeTabsBefore = await db.select(db.homeTabTable).get();
      final linksBefore = await db.select(db.animeHomeTabTable).get();
      await createBlockUpdateTrigger();
      addTearDown(dropBlockUpdateTrigger);

      await expectLater(
        service.setFavorites(animeIds: [plain.id], isFavorite: true),
        throwsA(isA<PersistenceException>()),
      );

      final after = (await animeRepository.getAnimeById(plain.id))!;
      expect(after.isFavorite, isFalse);
      expect(after.updatedAt, oldTime);
      final homeTabsAfter = await db.select(db.homeTabTable).get();
      expect(
        homeTabsAfter.map((tab) => tab.id),
        homeTabsBefore.map((tab) => tab.id),
      );
      final linksAfter = await db.select(db.animeHomeTabTable).get();
      expect(
        linksAfter.map((link) => '${link.animeId}:${link.homeTabId}'),
        linksBefore.map((link) => '${link.animeId}:${link.homeTabId}'),
      );
    });

    test(
      'deleteAnimes removes selected records, managed main and season posters, and cascades rows',
      () async {
        final homeRepo = HomeCollectionRepository(db);
        final category = await categoryRepository.createCategory('Action');
        final custom = await homeRepo.createCollection('Custom');
        final sharedSource = fixture.writeTinyPng('sources/shared.png');
        final folderA = fixture.createAnimeFolder(
          'Delete_A',
          files: ['episode01.mkv'],
        );
        final folderB = fixture.createAnimeFolder(
          'Delete_B',
          files: ['episode02.mkv'],
        );
        final folderC = fixture.createAnimeFolder(
          'Keep_C',
          files: ['episode03.mkv'],
        );
        final snapshotA = fixture.snapshotDirectory(folderA);
        final snapshotB = fixture.snapshotDirectory(folderB);
        final snapshotC = fixture.snapshotDirectory(folderC);

        final animeA = await service.createAnime(
          buildInput(
            title: 'Alpha',
            folderPath: folderA.path,
            favorite: true,
            posterSourcePath: sharedSource.path,
          ),
        );
        await episodeRepository.applyScanResult(
          animeId: animeA.id,
          expectedFolderPath: animeA.folderPath,
          files: [
            ScannedEpisodeFile(
              relPath: 'episode01.mkv',
              fileName: 'episode01.mkv',
              fileSize: 10,
              groupKey: '',
            ),
          ],
          scannedAt: DateTime.utc(2026, 1, 2),
        );
        await service.setSeasonPoster(
          animeId: animeA.id,
          groupKey: 'Season 1',
          sourcePath: sharedSource.path,
        );
        final animeB = await service.createAnime(
          buildInput(
            title: 'Beta',
            folderPath: folderB.path,
            favorite: true,
            posterSourcePath: sharedSource.path,
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'S1',
                newSourcePath: sharedSource.path,
              ),
              SeasonPosterChange(
                groupKey: 'S2',
                newSourcePath: sharedSource.path,
              ),
            ],
          ),
        );
        final keep = await service.createAnime(
          buildInput(
            title: 'Gamma',
            folderPath: folderC.path,
            posterSourcePath: sharedSource.path,
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'S1',
                newSourcePath: sharedSource.path,
              ),
            ],
          ),
        );
        await animeRepository.setCategoriesForAnime(animeA.id, [
          category.id,
        ]);
        await animeRepository.setCategoriesForAnime(keep.id, [category.id]);
        await homeRepo.applyCollectionChanges(
          animeIds: [animeA.id, animeB.id, keep.id],
          addCollectionIds: [custom.id],
        );
        expect(fixture.listThumbnails(), hasLength(7));

        final aMain = File(
          fixture.storagePaths.thumbnailFilePath(animeA.thumbnailPath!),
        );
        final aSeason = File(
          fixture.storagePaths.thumbnailFilePath(
            (await episodeRepository.getGroupThumbnails(
              animeA.id,
            ))['Season 1']!,
          ),
        );
        final bMain = File(
          fixture.storagePaths.thumbnailFilePath(animeB.thumbnailPath!),
        );
        final bSeasonFiles = [
          for (final stored in (await episodeRepository.getGroupThumbnails(
            animeB.id,
          )).values)
            File(fixture.storagePaths.thumbnailFilePath(stored)),
        ];
        final keepFiles = [
          File(
            fixture.storagePaths.thumbnailFilePath(keep.thumbnailPath!),
          ),
          File(
            fixture.storagePaths.thumbnailFilePath(
              (await episodeRepository.getGroupThumbnails(
                keep.id,
              ))['S1']!,
            ),
          ),
        ];
        for (final file in [
          aMain,
          aSeason,
          bMain,
          ...bSeasonFiles,
          ...keepFiles,
        ]) {
          expect(file.existsSync(), isTrue);
        }

        final result = await service.deleteAnimes([
          animeA.id,
          animeB.id,
          animeA.id,
          4242,
        ]);

        expect(result.deletedCount, 2);
        expect(result.missingCount, 1);
        expect(await animeRepository.getAnimeById(animeA.id), isNull);
        expect(await animeRepository.getAnimeById(animeB.id), isNull);
        expect(await animeRepository.getAnimeById(keep.id), isNotNull);

        for (final file in [aMain, aSeason, bMain, ...bSeasonFiles]) {
          expect(file.existsSync(), isFalse);
        }
        for (final file in keepFiles) {
          expect(file.existsSync(), isTrue);
        }
        expect(
          fixture.listThumbnails().map((entity) => entity.path).toSet(),
          keepFiles.map((file) => file.path).toSet(),
        );

        final remainingEpisodes = await db.select(db.episodeTable).get();
        expect(
          remainingEpisodes.where((row) => row.animeId == animeA.id),
          isEmpty,
        );
        final remainingGroups = await db.select(db.episodeGroupTable).get();
        expect(
          remainingGroups.where((row) => row.animeId == animeA.id),
          isEmpty,
        );
        expect(
          remainingGroups.where((row) => row.animeId == animeB.id),
          isEmpty,
        );
        expect(
          remainingGroups.where((row) => row.animeId == keep.id),
          hasLength(1),
        );
        final remainingLinks = await db.select(db.animeCategoryTable).get();
        expect(
          remainingLinks.where(
            (row) => row.animeId == animeA.id || row.animeId == animeB.id,
          ),
          isEmpty,
        );
        expect(
          (await animeRepository.getCategoriesForAnime(keep.id))
              .map((category) => category.id),
          [category.id],
        );
        final memberships = await homeRepo.getMemberships();
        expect(memberships.containsKey(animeA.id), isFalse);
        expect(memberships.containsKey(animeB.id), isFalse);
        expect(memberships[keep.id], {custom.id});

        expect(fixture.snapshotDirectory(folderA), snapshotA);
        expect(fixture.snapshotDirectory(folderB), snapshotB);
        expect(fixture.snapshotDirectory(folderC), snapshotC);
        expect(sharedSource.existsSync(), isTrue);
      },
    );

    test(
      'deleteAnimes propagates persistence failures after earlier deletes',
      () async {
        final source = fixture.writeTinyPng('sources/bulk-delete.png');
        final folderA = fixture.createAnimeFolder(
          'Bulk_Fail_A',
          files: ['a.mkv'],
        );
        final folderB = fixture.createAnimeFolder(
          'Bulk_Fail_B',
          files: ['b.mkv'],
        );
        final snapshotA = fixture.snapshotDirectory(folderA);
        final snapshotB = fixture.snapshotDirectory(folderB);
        final animeA = await service.createAnime(
          buildInput(
            title: 'Alpha',
            folderPath: folderA.path,
            posterSourcePath: source.path,
          ),
        );
        final animeB = await service.createAnime(
          buildInput(
            title: 'Beta',
            folderPath: folderB.path,
            posterSourcePath: source.path,
            seasonPosters: [
              SeasonPosterChange(
                groupKey: 'S1',
                newSourcePath: source.path,
              ),
            ],
          ),
        );
        final aFile = File(
          fixture.storagePaths.thumbnailFilePath(animeA.thumbnailPath!),
        );
        final bMain = File(
          fixture.storagePaths.thumbnailFilePath(animeB.thumbnailPath!),
        );
        final bSeason = File(
          fixture.storagePaths.thumbnailFilePath(
            (await episodeRepository.getGroupThumbnails(animeB.id))['S1']!,
          ),
        );
        await db.customStatement(
          'CREATE TRIGGER block_specific_anime_delete '
          'BEFORE DELETE ON anime WHEN OLD.id = ${animeB.id} '
          "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
        );
        addTearDown(() async {
          await db.customStatement(
            'DROP TRIGGER IF EXISTS block_specific_anime_delete',
          );
        });

        await expectLater(
          service.deleteAnimes([animeA.id, animeB.id]),
          throwsA(isA<PersistenceException>()),
        );

        expect(await animeRepository.getAnimeById(animeA.id), isNull);
        expect(aFile.existsSync(), isFalse);
        expect(await animeRepository.getAnimeById(animeB.id), isNotNull);
        expect(bMain.existsSync(), isTrue);
        expect(bSeason.existsSync(), isTrue);
        expect(fixture.listThumbnails(), hasLength(2));
        expect(fixture.snapshotDirectory(folderA), snapshotA);
        expect(fixture.snapshotDirectory(folderB), snapshotB);
        expect(source.existsSync(), isTrue);
      },
    );
  });
}

Future<int> _countLinks(AppDatabase db) async {
  final row = await db
      .customSelect('SELECT COUNT(*) AS link_count FROM anime_category')
      .getSingle();
  return row.read<int>('link_count');
}

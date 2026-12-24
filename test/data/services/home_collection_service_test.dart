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
import 'package:anime_library/data/services/home_collection_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

ScannedEpisodeFile _scanned(String relPath) {
  final normalized = relPath.replaceAll('\\', '/');
  final parts = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: parts.last,
    fileSize: 4,
    groupKey: parts.length > 1 ? parts.first : '',
  );
}

void main() {
  late TestStorageFixture fixture;
  late AppDatabase db;
  late AnimeRepository animeRepository;
  late CategoryRepository categoryRepository;
  late EpisodeRepository episodeRepository;
  late ThumbnailStorageService thumbnailStorage;
  late AnimeManagementService animeManagement;
  late HomeCollectionRepository collectionRepository;
  late HomeCollectionService service;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_home_service_test_');
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    categoryRepository = CategoryRepository(db);
    episodeRepository = EpisodeRepository(db);
    thumbnailStorage = ThumbnailStorageService(fixture.storagePaths);
    animeManagement = AnimeManagementService(
      repository: animeRepository,
      thumbnailStorage: thumbnailStorage,
    );
    collectionRepository = HomeCollectionRepository(db);
    service = HomeCollectionService(collectionRepository, animeManagement);
  });

  tearDown(() async {
    await db.close();
    fixture.dispose();
  });

  Future<
    ({
      AnimeRecord anime,
      Directory folder,
      String posterPath,
      List<EpisodeRecord> episodes,
      int collectionId,
    })
  >
  seedAnime(
    String title, {
    bool favorite = true,
    int progressMs = 30000,
  }) async {
    final folder = fixture.createAnimeFolder(
      title,
      files: ['episode01.mp4', 'episode02.mp4'],
    );
    final posterSource = fixture.writeTinyPng('sources/$title.png');
    final category = await categoryRepository.createCategory('Category $title');
    final anime = await animeManagement.createAnime(
      AnimeSaveInput(
        title: title,
        folderPath: folder.path,
        description: 'Kept description',
        watchStatus: WatchStatusValues.watching,
        isFavorite: favorite,
        categoryIds: [category.id],
        newPosterSourcePath: posterSource.path,
      ),
    );
    await episodeRepository.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: [_scanned('episode01.mp4'), _scanned('episode02.mp4')],
      scannedAt: DateTime.utc(2026, 6, 1),
    );
    final episodes = await episodeRepository.getOrderedEpisodes(anime.id);
    await episodeRepository.saveProgress(
      episodeId: episodes.first.id,
      positionMs: progressMs,
      durationMs: 120000,
      thresholdPercent: 90,
    );
    final collection = await collectionRepository.createCollection(
      'Collection $title',
    );
    await collectionRepository.applyCollectionChanges(
      animeIds: [anime.id],
      addCollectionIds: [collection.id],
    );
    return (
      anime: anime,
      folder: folder,
      posterPath: anime.thumbnailPath!,
      episodes: episodes,
      collectionId: collection.id,
    );
  }

  test('removeFromHome without DB deletion unfavourites, clears memberships, and preserves everything else', () async {
    final first = await seedAnime('First');
    final second = await seedAnime('Second', favorite: false);
    final firstSnapshot = fixture.snapshotDirectory(first.folder);
    final secondSnapshot = fixture.snapshotDirectory(second.folder);
    final posterFile = File(
      fixture.storagePaths.thumbnailFilePath(first.posterPath),
    );
    expect(posterFile.existsSync(), isTrue);
    final tabsBefore = await collectionRepository.getCollections();

    final result = await service.removeFromHome([
      first.anime.id,
      second.anime.id,
    ], deleteFromDatabase: false);

    expect(result.removedCount, 2);
    expect(result.deletedCount, 0);

    final savedFirst = (await animeRepository.getAnimeById(first.anime.id))!;
    expect(savedFirst.isFavorite, isFalse);
    expect(savedFirst.title, 'First');
    expect(savedFirst.folderPath, first.anime.folderPath);
    expect(savedFirst.description, 'Kept description');
    expect(savedFirst.watchStatus, WatchStatusValues.watching);
    expect(savedFirst.thumbnailPath, first.posterPath);
    expect(await animeRepository.getAnimeById(second.anime.id), isNotNull);
    expect(
      (await animeRepository.getCategoriesForAnime(first.anime.id))
          .map((category) => category.name),
      ['Category First'],
    );

    // Memberships are gone; collections and anime rows remain.
    expect(await collectionRepository.getMemberships(), isEmpty);
    expect(
      (await collectionRepository.getCollections()).map((tab) => tab.id),
      tabsBefore.map((tab) => tab.id),
    );
    expect(await animeRepository.getAllAnime(), hasLength(2));

    // Managed poster, episodes, progress, Continue Watching and folders stay.
    expect(posterFile.existsSync(), isTrue);
    final episodes = await db.select(db.episodeTable).get();
    expect(episodes, hasLength(4));
    final progressed = episodes.firstWhere(
      (episode) => episode.animeId == first.anime.id && episode.positionMs > 0,
    );
    expect(progressed.positionMs, 30000);
    expect(progressed.durationMs, 120000);
    expect(progressed.isWatched, isFalse);
    expect(progressed.lastPlayedAt, isNotNull);
    final continueWatching = await episodeRepository
        .watchContinueWatching()
        .first;
    expect(continueWatching.map((entry) => entry.anime.id).toSet(), {
      first.anime.id,
      second.anime.id,
    });
    expect(fixture.snapshotDirectory(first.folder), firstSnapshot);
    expect(fixture.snapshotDirectory(second.folder), secondSnapshot);
  });

  test('removeFromHome with DB deletion removes records, episodes, and managed posters but keeps folders', () async {
    final first = await seedAnime('First');
    final second = await seedAnime('Second');
    final firstSnapshot = fixture.snapshotDirectory(first.folder);
    final secondSnapshot = fixture.snapshotDirectory(second.folder);
    final posterPaths = [
      fixture.storagePaths.thumbnailFilePath(first.posterPath),
      fixture.storagePaths.thumbnailFilePath(second.posterPath),
    ];
    for (final path in posterPaths) {
      expect(File(path).existsSync(), isTrue);
    }

    final result = await service.removeFromHome([
      first.anime.id,
      second.anime.id,
    ], deleteFromDatabase: true);

    expect(result.deletedCount, 2);
    expect(result.removedCount, 0);

    expect(await animeRepository.getAllAnime(), isEmpty);
    expect(await animeRepository.getAnimeById(first.anime.id), isNull);
    expect(await animeRepository.getAnimeById(second.anime.id), isNull);
    expect(await db.select(db.episodeTable).get(), isEmpty);
    expect(await collectionRepository.getMemberships(), isEmpty);
    for (final path in posterPaths) {
      expect(File(path).existsSync(), isFalse);
    }
    expect(fixture.listThumbnails(), isEmpty);

    // Original folders, video files, and source images are untouched.
    expect(fixture.snapshotDirectory(first.folder), firstSnapshot);
    expect(fixture.snapshotDirectory(second.folder), secondSnapshot);
    expect(
      File(p.join(fixture.rootDirectory.path, 'sources', 'First.png'))
          .existsSync(),
      isTrue,
    );
    // Categories and collections themselves remain.
    expect(await categoryRepository.getCategories(), hasLength(2));
    expect(await collectionRepository.getCollections(), hasLength(3));
  });

  test('missing ids are tolerated and database deletion failures leave records intact', () async {
    expect(
      (await service.removeFromHome(
        const [],
        deleteFromDatabase: false,
      )).removedCount,
      0,
    );
    final missing = await service.removeFromHome(const [
      9999,
    ], deleteFromDatabase: true);
    expect(missing.deletedCount, 0);
    expect(missing.removedCount, 0);

    final blocked = await seedAnime('Blocked');
    final other = await seedAnime('Other');
    final blockedPoster = File(
      fixture.storagePaths.thumbnailFilePath(blocked.posterPath),
    );
    await db.customStatement(
      'CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime '
      "WHEN OLD.id = ${blocked.anime.id} "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );
    addTearDown(
      () => db.customStatement('DROP TRIGGER IF EXISTS block_anime_delete'),
    );

    await expectLater(
      service.removeFromHome([
        blocked.anime.id,
        other.anime.id,
      ], deleteFromDatabase: true),
      throwsA(isA<PersistenceException>()),
    );

    // Neither the blocked record nor the later record was partially removed.
    expect(await animeRepository.getAnimeById(blocked.anime.id), isNotNull);
    expect(await animeRepository.getAnimeById(other.anime.id), isNotNull);
    expect(blockedPoster.existsSync(), isTrue);
    expect(
      (await collectionRepository.getMemberships())[blocked.anime.id],
      contains(blocked.collectionId),
    );
    expect(
      (await collectionRepository.getMemberships())[other.anime.id],
      contains(other.collectionId),
    );
    expect(await db.select(db.episodeTable).get(), hasLength(4));
  });
}

import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/features/scanning/library_scan_controller.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/test_database.dart';

String animeFolder(String name) {
  return p.join(
    Directory.systemTemp.path,
    'anime-library-library-scan-tests',
    name,
  );
}

void main() {
  late AppDatabase db;
  late AnimeRepository repository;

  setUp(() {
    db = createTestDatabase();
    repository = AnimeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  ProviderContainer createContainer(FakeFolderScanService scanService) {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        folderScanServiceProvider.overrideWithValue(scanService),
        folderStatusServiceProvider.overrideWithValue(
          StaticFolderStatusService(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(libraryScanControllerProvider, (previous, next) {});
    return container;
  }

  test('scans two folders at a time and applies files and counts', () async {
    final first = await repository.insertAnime(
      title: 'First',
      folderPath: animeFolder('first'),
    );
    final second = await repository.insertAnime(
      title: 'Second',
      folderPath: animeFolder('second'),
    );
    final third = await repository.insertAnime(
      title: 'Third',
      folderPath: animeFolder('third'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService);
    final notifier = container.read(libraryScanControllerProvider.notifier);

    final run = notifier.start();
    await pumpEventQueue();

    expect(scanService.callCount, 2);
    expect(scanService.maxConcurrentScans, 2);
    expect(container.read(libraryScanControllerProvider).isRunning, isTrue);
    expect(container.read(libraryScanControllerProvider).total, 3);

    scanService.completeForPath(
      p.normalize(first.folderPath),
      const FolderScanResult.scanned(
        2,
        files: [
          ScannedEpisodeFile(
            relPath: 'Season 1/S01E01.mp4',
            fileName: 'S01E01.mp4',
            fileSize: 100,
            groupKey: 'Season 1',
          ),
          ScannedEpisodeFile(
            relPath: 'Season 1/S01E02.mp4',
            fileName: 'S01E02.mp4',
            fileSize: 100,
            groupKey: 'Season 1',
          ),
        ],
      ),
    );
    await pumpEventQueue();
    expect(scanService.callCount, 3);
    expect(scanService.maxConcurrentScans, 2);

    scanService.completeForPath(
      p.normalize(second.folderPath),
      const FolderScanResult.scanned(5),
    );
    await pumpEventQueue();
    scanService.completeForPath(
      p.normalize(third.folderPath),
      const FolderScanResult.unknown(reason: 'timeout'),
    );
    await run;

    final state = container.read(libraryScanControllerProvider);
    expect(state.isRunning, isFalse);
    expect(state.total, 3);
    expect(state.completed, 3);
    expect(state.message, 'Scanned 3 of 3 folders.');

    final episodes = await db.select(db.episodeTable).get();
    expect(episodes, hasLength(2));
    expect(episodes.every((row) => row.animeId == first.id), isTrue);
    expect((await repository.getAnimeById(first.id))!.videoCount, 2);
    expect((await repository.getAnimeById(second.id))!.videoCount, 5);
    // Unknown results never change the stored scan data.
    expect((await repository.getAnimeById(third.id))!.videoCount, isNull);
  });

  test('cancel stops the queue and leaves the database unchanged', () async {
    await repository.insertAnime(
      title: 'One',
      folderPath: animeFolder('cancel-one'),
    );
    await repository.insertAnime(
      title: 'Two',
      folderPath: animeFolder('cancel-two'),
    );
    await repository.insertAnime(
      title: 'Three',
      folderPath: animeFolder('cancel-three'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService);
    final notifier = container.read(libraryScanControllerProvider.notifier);

    final run = notifier.start();
    await pumpEventQueue();
    expect(scanService.callCount, 2);

    notifier.cancel();
    final state = container.read(libraryScanControllerProvider);
    expect(state.isRunning, isFalse);
    expect(state.message, 'Scan cancelled.');

    await run;
    await pumpEventQueue();
    expect(scanService.callCount, 2);
    expect(await db.select(db.episodeTable).get(), isEmpty);
  });

  test('stale results are rejected after the folder path changes', () async {
    final anime = await repository.insertAnime(
      title: 'Moved',
      folderPath: animeFolder('moved-before'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService);
    final notifier = container.read(libraryScanControllerProvider.notifier);

    final run = notifier.start();
    await pumpEventQueue();
    expect(scanService.callCount, 1);

    await (db.update(
      db.animeTable,
    )..where((table) => table.id.equals(anime.id))).write(
      AnimeTableCompanion(folderPath: Value(animeFolder('moved-after'))),
    );
    scanService.completeForPath(
      p.normalize(anime.folderPath),
      const FolderScanResult.scanned(
        1,
        files: [
          ScannedEpisodeFile(
            relPath: 'E01.mp4',
            fileName: 'E01.mp4',
            fileSize: 10,
            groupKey: '',
          ),
        ],
      ),
    );
    await run;

    expect(await db.select(db.episodeTable).get(), isEmpty);
    expect(container.read(libraryScanControllerProvider).isRunning, isFalse);
  });

  test('missing folders keep existing episodes and progress', () async {
    final anime = await repository.insertAnime(
      title: 'Offline',
      folderPath: animeFolder('offline'),
    );
    await db
        .into(db.episodeTable)
        .insert(
          EpisodeTableCompanion.insert(
            animeId: anime.id,
            relPath: 'E01.mp4',
            fileName: 'E01.mp4',
            positionMs: const Value(65000),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService);
    final notifier = container.read(libraryScanControllerProvider.notifier);

    final run = notifier.start();
    await pumpEventQueue();
    scanService.completeForPath(
      p.normalize(anime.folderPath),
      const FolderScanResult.missing(),
    );
    await run;

    final episodes = await db.select(db.episodeTable).get();
    expect(episodes.single.positionMs, 65000);
    expect(episodes.single.isMissing, isFalse);
    expect(container.read(libraryScanControllerProvider).completed, 1);
  });

  test('an empty library reports that there is nothing to scan', () async {
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService);
    final notifier = container.read(libraryScanControllerProvider.notifier);

    await notifier.start();

    final state = container.read(libraryScanControllerProvider);
    expect(state.isRunning, isFalse);
    expect(state.message, 'There are no anime folders to scan yet.');
    expect(scanService.callCount, 0);
  });
}

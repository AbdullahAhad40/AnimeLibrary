import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/stats_repository.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> insertEpisode(
  AppDatabase db, {
  required int animeId,
  required String fileName,
  double? number,
  int? durationMs,
  int positionMs = 0,
  bool isWatched = false,
  bool isMissing = false,
  bool isExtra = false,
  String groupKey = '',
}) {
  return db
      .into(db.episodeTable)
      .insert(
        EpisodeTableCompanion.insert(
          animeId: animeId,
          groupKey: Value(groupKey),
          relPath: groupKey.isEmpty ? fileName : '$groupKey/$fileName',
          fileName: fileName,
          episodeNumber: Value(number),
          durationMs: Value(durationMs),
          positionMs: Value(positionMs),
          isWatched: Value(isWatched),
          isMissing: Value(isMissing),
          isExtra: Value(isExtra),
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
}

void main() {
  test('formatWatchDuration renders days, hours, and minutes', () {
    expect(formatWatchDuration(0), '0m');
    expect(formatWatchDuration(-5000), '0m');
    expect(formatWatchDuration(45 * 60000), '45m');
    expect(formatWatchDuration(12 * 3600000 + 30 * 60000), '12h 30m');
    expect(formatWatchDuration(12 * 3600000), '12h');
    expect(
      formatWatchDuration(3 * 24 * 3600000 + 4 * 3600000 + 59 * 60000),
      '3d 4h',
    );
    expect(formatWatchDuration(2 * 24 * 3600000), '2d');
  });

  test('formatWatchedPercent rounds and handles an empty library', () {
    expect(formatWatchedPercent(0, 0), '—');
    expect(formatWatchedPercent(1, 3), '33%');
    expect(formatWatchedPercent(2, 3), '67%');
    expect(formatWatchedPercent(5, 5), '100%');
  });

  test(
    'loadStatistics aggregates library, episode, and storage numbers',
    () async {
      final fixture = TestStorageFixture.create('anime_library_stats_test_');
      addTearDown(fixture.dispose);
      final db = createTestDatabase();
      addTearDown(db.close);

      final animeRepository = AnimeRepository(db);
      final categoryRepository = CategoryRepository(db);

      final frieren = await animeRepository.insertAnime(
        title: 'Frieren',
        folderPath: r'C:\anime\Frieren',
        isFavorite: true,
        watchStatus: WatchStatusValues.watching,
        videoCount: 3,
      );
      final bebop = await animeRepository.insertAnime(
        title: 'Cowboy Bebop',
        folderPath: r'C:\anime\Bebop',
        watchStatus: WatchStatusValues.completed,
        videoCount: 2,
      );
      await animeRepository.insertAnime(
        title: 'Dropped Show',
        folderPath: r'C:\anime\Dropped',
        watchStatus: WatchStatusValues.dropped,
        videoCount: 0,
      );
      await animeRepository.insertAnime(
        title: 'No Status',
        folderPath: r'C:\anime\NoStatus',
        videoCount: 0,
      );

      // Frieren: watched, in progress, unwatched, missing, and an extra.
      await insertEpisode(
        db,
        animeId: frieren.id,
        fileName: 'S01E01.mp4',
        number: 1,
        durationMs: 1000,
        isWatched: true,
        groupKey: 'Season 1',
      );
      await insertEpisode(
        db,
        animeId: frieren.id,
        fileName: 'S01E02.mp4',
        number: 2,
        durationMs: 1000,
        positionMs: 500,
        groupKey: 'Season 1',
      );
      await insertEpisode(
        db,
        animeId: frieren.id,
        fileName: 'S01E03.mp4',
        number: 3,
        groupKey: 'Season 1',
      );
      await insertEpisode(
        db,
        animeId: frieren.id,
        fileName: 'S01E04.mp4',
        number: 4,
        durationMs: 1000,
        isWatched: true,
        isMissing: true,
        groupKey: 'Season 1',
      );
      await insertEpisode(
        db,
        animeId: frieren.id,
        fileName: 'NCOP.mp4',
        durationMs: 1000,
        isWatched: true,
        isExtra: true,
        groupKey: 'Extras',
      );

      // Bebop: two watched episodes.
      await insertEpisode(
        db,
        animeId: bebop.id,
        fileName: 'E01.mp4',
        number: 1,
        durationMs: 2000,
        isWatched: true,
      );
      await insertEpisode(
        db,
        animeId: bebop.id,
        fileName: 'E02.mp4',
        number: 2,
        durationMs: 2000,
        isWatched: true,
      );

      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      await categoryRepository.createCategory('Comedy');
      await categoryRepository.createCategory('Empty');
      await animeRepository.setCategoriesForAnime(frieren.id, [
        action.id,
        drama.id,
      ]);
      await animeRepository.setCategoriesForAnime(bebop.id, [action.id]);

      await db
          .into(db.homeTabTable)
          .insert(HomeTabTableCompanion.insert(name: 'Favourites'));
      await db
          .into(db.homeTabTable)
          .insert(HomeTabTableCompanion.insert(name: 'Seasonal'));

      // Storage: the database file and top-level thumbnail files are measured.
      File(fixture.databaseFilePath).writeAsBytesSync(List.filled(123, 0));
      File(p.join(fixture.thumbnailsDirectory, 'a.png'))
          .writeAsBytesSync(List.filled(10, 0));
      File(p.join(fixture.thumbnailsDirectory, 'b.jpg'))
          .writeAsBytesSync(List.filled(5, 0));
      Directory(p.join(fixture.thumbnailsDirectory, 'nested')).createSync();

      final stats = await StatsRepository(
        db,
        fixture.storagePaths,
      ).loadStatistics();

      expect(stats.totalAnime, 4);
      expect(stats.favoriteAnime, 1);
      expect(stats.watchingAnime, 1);
      expect(stats.completedAnime, 1);
      expect(stats.droppedAnime, 1);
      expect(stats.noStatusAnime, 1);
      expect(stats.animeWithNoEpisodes, 2);

      expect(stats.totalEpisodes, 5);
      expect(stats.watchedEpisodes, 3);
      expect(stats.inProgressEpisodes, 1);
      expect(stats.unwatchedEpisodes, 1);
      expect(stats.timeWatchedMs, 5500);
      expect(stats.runtimeOfPlayedMs, 6000);

      expect(stats.categoriesCount, 4);
      expect(stats.homeTabsCount, 3);
      expect(
        stats.animePerCategory.map((row) => '${row.name}:${row.animeCount}'),
        ['Action:2', 'Drama:1', 'Comedy:0', 'Empty:0'],
      );
      expect(stats.topAnime.map((row) => '${row.title}:${row.watchedCount}'), [
        'Cowboy Bebop:2',
        'Frieren:1',
      ]);

      expect(stats.databaseSizeBytes, 123);
      expect(stats.thumbnailCount, 2);
      expect(stats.thumbnailSizeBytes, 15);
    },
  );

  test(
    'top anime lists at most five titles ordered by watched count',
    () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final animeRepository = AnimeRepository(db);

      Future<void> addAnime(String title, int watched, {int extra = 0}) async {
        final anime = await animeRepository.insertAnime(
          title: title,
          folderPath: 'C:\\anime\\$title',
        );
        for (var i = 0; i < watched; i++) {
          await insertEpisode(
            db,
            animeId: anime.id,
            fileName: 'E${i + 1}.mp4',
            isWatched: true,
            durationMs: 1000,
          );
        }
        for (var i = 0; i < extra; i++) {
          await insertEpisode(
            db,
            animeId: anime.id,
            fileName: 'Extra$i.mp4',
            isWatched: true,
            isExtra: true,
          );
        }
      }

      await addAnime('Foxtrot', 1, extra: 4);
      await addAnime('Echo', 1);
      await addAnime('Charlie', 2);
      await addAnime('Alpha', 3);
      await addAnime('Delta', 1);
      await addAnime('Bravo', 2);

      final stats = await StatsRepository(
        db,
        testStoragePaths(),
      ).loadStatistics();

      expect(stats.topAnime.map((row) => '${row.title}:${row.watchedCount}'), [
        'Alpha:3',
        'Bravo:2',
        'Charlie:2',
        'Delta:1',
        'Echo:1',
      ]);
    },
  );
}

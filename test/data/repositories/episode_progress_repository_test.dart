import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';

String animeFolder(String name) {
  return p.join(
    Directory.systemTemp.path,
    'anime-library-progress-tests',
    name,
  );
}

ScannedEpisodeFile scannedFile(
  String relPath, {
  int size = 100,
  String? groupKey,
}) {
  final normalized = relPath.replaceAll('\\', '/');
  final segments = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: segments.last,
    fileSize: size,
    groupKey: groupKey ?? (segments.length > 1 ? segments.first : ''),
  );
}

void main() {
  late AppDatabase db;
  late AnimeRepository animeRepository;
  late EpisodeRepository episodes;

  setUp(() {
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    episodes = EpisodeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  Future<AnimeRecord> insertAnime({
    String name = 'show-default',
    String watchStatus = WatchStatusValues.none,
  }) async {
    final anime = await animeRepository.insertAnime(
      title: 'Test Show',
      folderPath: animeFolder(name),
    );
    if (watchStatus != WatchStatusValues.none) {
      await (db.update(db.animeTable)
            ..where((table) => table.id.equals(anime.id)))
          .write(AnimeTableCompanion(watchStatus: Value(watchStatus)));
    }
    return anime;
  }

  Future<List<EpisodeRecord>> sync(
    AnimeRecord anime,
    List<ScannedEpisodeFile> files,
  ) async {
    final outcome = await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: files,
      scannedAt: DateTime.utc(2026, 1, 2, 3, 4, 5),
    );
    expect(outcome.applied, isTrue);
    return episodes.getOrderedEpisodes(anime.id);
  }

  Future<String> statusOf(int animeId) async {
    final anime = await animeRepository.getAnimeById(animeId);
    return anime!.watchStatus;
  }

  test(
    'bulk mark watched updates rows in one transaction and auto status',
    () async {
      final anime = await insertAnime(name: 'bulk-watched');
      final rows = await sync(anime, [
        scannedFile('episode01.mp4'),
        scannedFile('episode02.mp4'),
        scannedFile('episode03.mp4'),
      ]);
      final playedAt = DateTime.utc(2026, 3, 1, 10);
      await (db.update(
        db.episodeTable,
      )..where((table) => table.id.equals(rows[0].id))).write(
        EpisodeTableCompanion(
          positionMs: const Value(30000),
          lastPlayedAt: Value(playedAt),
        ),
      );

      final result = await episodes.bulkSetWatched(
        animeId: anime.id,
        episodeIds: [rows[0].id, rows[1].id],
        watched: true,
      );

      expect(result.changedCount, 2);
      expect(result.previousStates, hasLength(2));
      final firstSnapshot = result.previousStates.firstWhere(
        (state) => state.episodeId == rows[0].id,
      );
      expect(firstSnapshot.isWatched, isFalse);
      expect(firstSnapshot.positionMs, 30000);
      expect(result.animeWatchStatus, WatchStatusValues.watching);

      final after = await episodes.getOrderedEpisodes(anime.id);
      expect(after[0].isWatched, isTrue);
      expect(after[0].positionMs, 0);
      // Bulk marking never touches last_played_at.
      expect(after[0].lastPlayedAt, playedAt);
      expect(after[1].isWatched, isTrue);
      expect(after[1].positionMs, 0);
      expect(after[1].lastPlayedAt, isNull);
      expect(after[2].isWatched, isFalse);
      expect(await statusOf(anime.id), WatchStatusValues.watching);

      final rest = await episodes.bulkSetWatched(
        animeId: anime.id,
        episodeIds: [rows[2].id],
        watched: true,
      );
      expect(rest.animeWatchStatus, WatchStatusValues.completed);
      expect(await statusOf(anime.id), WatchStatusValues.completed);

      final oneUnwatched = await episodes.setEpisodeWatched(
        animeId: anime.id,
        episodeId: rows[0].id,
        watched: false,
      );
      expect(oneUnwatched.animeWatchStatus, WatchStatusValues.watching);
      expect(await statusOf(anime.id), WatchStatusValues.watching);
    },
  );

  test('bulk marking skips missing rows and unchanged rows', () async {
    final anime = await insertAnime(name: 'bulk-missing');
    await sync(anime, [
      scannedFile('episode01.mp4', size: 100),
      scannedFile('episode02.mp4', size: 200),
    ]);
    // episode02 disappears and stays missing.
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: [scannedFile('episode01.mp4', size: 100)],
      scannedAt: DateTime.utc(2026, 1, 3),
    );
    final rows = await episodes.getOrderedEpisodes(anime.id);
    final missing = rows.firstWhere((row) => row.isMissing);
    final present = rows.firstWhere((row) => !row.isMissing);

    final result = await episodes.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [missing.id, present.id],
      watched: true,
    );
    expect(result.changedCount, 1);
    expect(result.previousStates.map((state) => state.episodeId), [present.id]);
    final after = await episodes.getOrderedEpisodes(anime.id);
    expect(after.firstWhere((row) => row.id == missing.id).isWatched, isFalse);

    final unchanged = await episodes.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [present.id],
      watched: true,
    );
    expect(unchanged.changedCount, 0);
    expect(unchanged.previousStates, isEmpty);
  });

  test('auto status never overwrites dropped and respects opt-out', () async {
    final dropped = await insertAnime(
      name: 'dropped',
      watchStatus: WatchStatusValues.dropped,
    );
    final droppedRows = await sync(dropped, [scannedFile('episode01.mp4')]);
    final droppedResult = await episodes.bulkSetWatched(
      animeId: dropped.id,
      episodeIds: [droppedRows[0].id],
      watched: true,
    );
    expect(droppedResult.animeWatchStatus, isNull);
    expect(await statusOf(dropped.id), WatchStatusValues.dropped);

    final optedOut = await insertAnime(name: 'opted-out');
    final optedRows = await sync(optedOut, [scannedFile('episode01.mp4')]);
    final optedResult = await episodes.bulkSetWatched(
      animeId: optedOut.id,
      episodeIds: [optedRows[0].id],
      watched: true,
      autoUpdateStatus: false,
    );
    expect(optedResult.animeWatchStatus, isNull);
    expect(await statusOf(optedOut.id), WatchStatusValues.none);
  });

  test('missing-only anime does not change watch status', () async {
    final anime = await insertAnime(name: 'no-counted');
    await sync(anime, [scannedFile('episode01.mp4')]);
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: const [],
      scannedAt: DateTime.utc(2026, 1, 3),
    );
    final rows = await episodes.getOrderedEpisodes(anime.id);
    final result = await episodes.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [rows.single.id],
      watched: true,
    );
    expect(result.changedCount, 0);
    expect(await statusOf(anime.id), WatchStatusValues.none);
  });

  test('mark previous as watched respects group order', () async {
    final anime = await insertAnime(name: 'mark-previous');
    await sync(anime, [
      scannedFile('Season 1/episode01.mp4', size: 100),
      scannedFile('Season 1/episode02.mp4', size: 200),
      scannedFile('Season 1/episode03.mp4', size: 300),
      scannedFile('Season 1/episode04.mp4', size: 400),
      scannedFile('Season 2/episode01.mp4', size: 500),
    ]);
    final rows = await episodes.getOrderedEpisodes(anime.id);
    final target = rows.firstWhere(
      (row) => row.relPath == 'Season 1/episode03.mp4',
    );
    final season2First = rows.firstWhere(
      (row) => row.relPath == 'Season 2/episode01.mp4',
    );

    final result = await episodes.markPreviousWatched(
      animeId: anime.id,
      episodeId: target.id,
    );
    expect(result.changedCount, 2);
    final after = await episodes.getOrderedEpisodes(anime.id);
    expect(
      after
          .where((row) => row.groupKey == 'Season 1')
          .map((row) => row.isWatched),
      [true, true, false, false],
    );
    expect(
      after.firstWhere((row) => row.id == season2First.id).isWatched,
      isFalse,
    );
    expect(after.firstWhere((row) => row.id == target.id).isWatched, isFalse);
  });

  test(
    'reset progress clears positions only and undo restores state',
    () async {
      final anime = await insertAnime(name: 'reset-undo');
      final rows = await sync(anime, [
        scannedFile('episode01.mp4'),
        scannedFile('episode02.mp4'),
      ]);
      await (db.update(db.episodeTable)
            ..where((table) => table.id.isIn([rows[0].id, rows[1].id])))
          .write(const EpisodeTableCompanion(positionMs: Value(25000)));
      await (db.update(db.episodeTable)
            ..where((table) => table.id.equals(rows[1].id)))
          .write(const EpisodeTableCompanion(isWatched: Value(true)));

      final reset = await episodes.resetProgress(
        animeId: anime.id,
        episodeIds: [rows[0].id, rows[1].id],
      );
      expect(reset.changedCount, 2);
      final afterReset = await episodes.getOrderedEpisodes(anime.id);
      expect(afterReset.every((row) => row.positionMs == 0), isTrue);
      expect(afterReset[1].isWatched, isTrue);

      await episodes.restoreEpisodeStates(
        animeId: anime.id,
        states: reset.previousStates,
      );
      final restored = await episodes.getOrderedEpisodes(anime.id);
      expect(restored[0].positionMs, 25000);
      expect(restored[1].positionMs, 25000);
      expect(restored[1].isWatched, isTrue);

      final bulk = await episodes.bulkSetWatched(
        animeId: anime.id,
        episodeIds: [rows[0].id],
        watched: true,
      );
      await episodes.restoreEpisodeStates(
        animeId: anime.id,
        states: bulk.previousStates,
      );
      final undone = await episodes.getOrderedEpisodes(anime.id);
      expect(undone[0].isWatched, isFalse);
      expect(undone[0].positionMs, 25000);
    },
  );

  test('below threshold stores resume position and duration', () async {
    final anime = await insertAnime(name: 'threshold-below');
    final rows = await sync(anime, [scannedFile('episode01.mp4')]);

    final result = await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 60000,
      durationMs: 100000,
      thresholdPercent: 90,
    );

    expect(result.isWatched, isFalse);
    expect(result.becameWatched, isFalse);
    expect(result.animeWatchStatus, WatchStatusValues.watching);
    final after = await episodes.getEpisodeById(rows[0].id);
    expect(after!.positionMs, 60000);
    expect(after.durationMs, 100000);
    expect(after.isWatched, isFalse);
    expect(after.lastPlayedAt, isNotNull);
    expect(await statusOf(anime.id), WatchStatusValues.watching);
  });

  test(
    'reaching the watched threshold marks watched and resets position',
    () async {
      final anime = await insertAnime(name: 'threshold-reached');
      final rows = await sync(anime, [scannedFile('episode01.mp4')]);

      final result = await episodes.saveProgress(
        episodeId: rows[0].id,
        positionMs: 90000,
        durationMs: 100000,
        thresholdPercent: 90,
      );

      expect(result.isWatched, isTrue);
      expect(result.becameWatched, isTrue);
      final after = await episodes.getEpisodeById(rows[0].id);
      expect(after!.isWatched, isTrue);
      expect(after.positionMs, 0);
      expect(after.durationMs, 100000);
      expect(await statusOf(anime.id), WatchStatusValues.completed);

      // Rewatching keeps the watched flag and the stored duration.
      final rewatch = await episodes.saveProgress(
        episodeId: rows[0].id,
        positionMs: 10000,
        durationMs: 200000,
        thresholdPercent: 90,
      );
      expect(rewatch.isWatched, isTrue);
      expect(rewatch.becameWatched, isFalse);
      final rewatched = await episodes.getEpisodeById(rows[0].id);
      expect(rewatched!.isWatched, isTrue);
      expect(rewatched.positionMs, 0);
      expect(rewatched.durationMs, 100000);
    },
  );

  test('reaching the end counts as watched even below threshold', () async {
    final anime = await insertAnime(name: 'threshold-end');
    final rows = await sync(anime, [scannedFile('episode01.mp4')]);
    final result = await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 50000,
      durationMs: 50000,
      thresholdPercent: 90,
    );
    expect(result.becameWatched, isTrue);
  });

  test('saving progress can skip watched evaluation', () async {
    final anime = await insertAnime(name: 'threshold-skip-guard');
    final rows = await sync(anime, [scannedFile('episode01.mp4')]);

    final skipped = await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 95000,
      durationMs: 100000,
      thresholdPercent: 90,
      evaluateWatched: false,
    );
    expect(skipped.isWatched, isFalse);
    expect(skipped.becameWatched, isFalse);
    final afterSkip = await episodes.getEpisodeById(rows[0].id);
    expect(afterSkip!.isWatched, isFalse);
    expect(afterSkip.positionMs, 95000);
    expect(afterSkip.durationMs, 100000);
    expect(afterSkip.lastPlayedAt, isNotNull);
    expect(await statusOf(anime.id), WatchStatusValues.watching);

    final normal = await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 95000,
      durationMs: 100000,
      thresholdPercent: 90,
    );
    expect(normal.isWatched, isTrue);
    expect(normal.becameWatched, isTrue);
  });

  test(
    'save progress respects auto status opt-out and reports missing',
    () async {
      final anime = await insertAnime(name: 'threshold-opt-out');
      final rows = await sync(anime, [scannedFile('episode01.mp4')]);
      final result = await episodes.saveProgress(
        episodeId: rows[0].id,
        positionMs: 10000,
        durationMs: 100000,
        thresholdPercent: 90,
        autoUpdateStatus: false,
      );
      expect(result.animeWatchStatus, isNull);
      expect(await statusOf(anime.id), WatchStatusValues.none);

      await expectLater(
        episodes.saveProgress(
          episodeId: 9999,
          positionMs: 1,
          durationMs: 2,
          thresholdPercent: 90,
        ),
        throwsA(isA<EpisodeNotFoundException>()),
      );
    },
  );

  test('counts ignore missing and extras and stream updates', () async {
    final anime = await insertAnime(name: 'counts');
    final rows = await sync(anime, [
      scannedFile('episode01.mp4', size: 100),
      scannedFile('episode02.mp4', size: 200),
      scannedFile('Bonus/NCOP1.mp4', size: 50),
    ]);
    final mainRows = rows.where((row) => !row.isExtra).toList();
    await episodes.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [mainRows[0].id],
      watched: true,
    );

    var counts = await episodes.getEpisodeCounts();
    expect(counts[anime.id], const EpisodeCounts(watched: 1, total: 2));

    final streamed = episodes.watchEpisodeCounts();
    final firstEvent = await streamed.first;
    expect(firstEvent[anime.id], const EpisodeCounts(watched: 1, total: 2));

    // Making episode02 missing leaves only one counted episode (watched).
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: [scannedFile('episode01.mp4', size: 100)],
      scannedAt: DateTime.utc(2026, 1, 4),
    );
    counts = await episodes.getEpisodeCounts();
    expect(counts[anime.id], const EpisodeCounts(watched: 1, total: 1));

    final other = await insertAnime(name: 'counts-empty');
    counts = await episodes.getEpisodeCounts();
    expect(counts.containsKey(other.id), isFalse);
  });

  test(
    'continue watching picks in-progress, next unwatched, or latest',
    () async {
      final inProgressShow = await insertAnime(name: 'cw-in-progress');
      final inProgressRows = await sync(inProgressShow, [
        scannedFile('Season 1/episode01.mp4', size: 100),
        scannedFile('Season 1/episode02.mp4', size: 200),
      ]);
      await episodes.saveProgress(
        episodeId: inProgressRows[0].id,
        positionMs: 20000,
        durationMs: 100000,
        thresholdPercent: 90,
      );

      final nextShow = await insertAnime(name: 'cw-next');
      final nextRows = await sync(nextShow, [
        scannedFile('episode01.mp4', size: 100),
        scannedFile('episode02.mp4', size: 200),
        scannedFile('episode03.mp4', size: 300),
      ]);
      await episodes.saveProgress(
        episodeId: nextRows[0].id,
        positionMs: 95000,
        durationMs: 100000,
        thresholdPercent: 90,
      );

      final doneShow = await insertAnime(name: 'cw-done');
      final doneRows = await sync(doneShow, [scannedFile('episode01.mp4')]);
      await episodes.saveProgress(
        episodeId: doneRows[0].id,
        positionMs: 95000,
        durationMs: 100000,
        thresholdPercent: 90,
      );

      final entries = await episodes.getContinueWatching();
      expect(entries, hasLength(3));
      final byAnime = {for (final entry in entries) entry.anime.id: entry};
      expect(byAnime[inProgressShow.id]!.episode.id, inProgressRows[0].id);
      expect(byAnime[inProgressShow.id]!.groupDisplayName, 'Season 1');
      expect(byAnime[nextShow.id]!.episode.id, nextRows[1].id);
      expect(byAnime[nextShow.id]!.groupDisplayName, 'Main');
      expect(byAnime[doneShow.id]!.episode.id, doneRows[0].id);

      // The most recently played anime is listed first.
      expect(
        entries.map((entry) => entry.anime.id).toList().last,
        inProgressShow.id,
      );
    },
  );

  test('watchContinueWatching emits initial and updated entries', () async {
    final anime = await insertAnime(name: 'cw-stream');
    final rows = await sync(anime, [
      scannedFile('episode01.mp4'),
      scannedFile('episode02.mp4'),
    ]);

    final emissions = <List<ContinueWatchingEntry>>[];
    final subscription = episodes.watchContinueWatching().listen(emissions.add);

    Future<void> waitFor(bool Function() condition) async {
      for (var i = 0; i < 100 && !condition(); i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(condition(), isTrue);
    }

    // The initial emission is empty because nothing has been played yet.
    await waitFor(() => emissions.isNotEmpty);
    expect(emissions.last, isEmpty);

    await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 30000,
      durationMs: 100000,
      thresholdPercent: 90,
    );
    await waitFor(() => emissions.last.isNotEmpty);
    expect(emissions.last.single.episode.id, rows[0].id);

    // Finishing the episode moves the row to the next unwatched one.
    await episodes.saveProgress(
      episodeId: rows[0].id,
      positionMs: 95000,
      durationMs: 100000,
      thresholdPercent: 90,
    );
    await waitFor(() => emissions.last.single.episode.id == rows[1].id);

    await subscription.cancel();
  });
}

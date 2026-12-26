import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';

String animeFolder(String name) {
  return p.join(Directory.systemTemp.path, 'anime-library-episode-tests', name);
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

  Future<AnimeRecord> insertAnime({String name = 'show-default'}) {
    return animeRepository.insertAnime(
      title: 'Test Show',
      folderPath: animeFolder(name),
    );
  }

  Future<EpisodeSyncOutcome> sync(
    AnimeRecord anime,
    List<ScannedEpisodeFile> files, {
    DateTime? scannedAt,
  }) {
    return episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: files,
      scannedAt: scannedAt ?? DateTime.utc(2026, 1, 2, 3, 4, 5),
    );
  }

  Future<void> setProgress(
    int episodeId, {
    bool? watched,
    int? positionMs,
    int? durationMs,
    DateTime? lastPlayedAt,
  }) {
    return (db.update(
      db.episodeTable,
    )..where((table) => table.id.equals(episodeId))).write(
      EpisodeTableCompanion(
        isWatched: watched == null ? const Value.absent() : Value(watched),
        positionMs: positionMs == null
            ? const Value.absent()
            : Value(positionMs),
        durationMs: durationMs == null
            ? const Value.absent()
            : Value(durationMs),
        lastPlayedAt: lastPlayedAt == null
            ? const Value.absent()
            : Value(lastPlayedAt),
      ),
    );
  }

  test('first scan groups files, parses numbers, sorts naturally, and updates '
      'anime scan fields without touching updated_at', () async {
    final anime = await insertAnime();
    final outcome = await sync(anime, [
      scannedFile('episode10.mp4', size: 1000),
      scannedFile('episode2.mp4', size: 900),
      scannedFile('Season 1/Show - 10.mp4', size: 300),
      scannedFile('Season 1/Show - 2.mp4', size: 200),
      scannedFile('Season 2/episode01.mkv', size: 400),
      scannedFile('Bonus/NCOP1.mp4', size: 50),
    ]);

    expect(outcome.applied, isTrue);
    expect(outcome.added, 6);
    expect(outcome.videoCount, 5);
    expect(outcome.renamed, 0);
    expect(outcome.markedMissing, 0);

    final saved = (await animeRepository.getAnimeById(anime.id))!;
    expect(saved.videoCount, 5);
    expect(saved.lastScannedAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    expect(saved.lastScannedAt!.isUtc, isTrue);
    expect(saved.updatedAt, anime.updatedAt);

    final groups = await episodes.getEpisodeGroups(anime.id);
    expect(groups.map((group) => group.groupKey), [
      '',
      'Bonus',
      'Season 1',
      'Season 2',
    ]);
    expect(groups.map((group) => group.sortOrder), [0, 1, 2, 3]);

    final ordered = await episodes.getOrderedEpisodes(anime.id);
    expect(ordered, hasLength(6));
    expect(ordered.map((row) => row.relPath), [
      'episode2.mp4',
      'episode10.mp4',
      'Bonus/NCOP1.mp4',
      'Season 1/Show - 2.mp4',
      'Season 1/Show - 10.mp4',
      'Season 2/episode01.mkv',
    ]);
    expect(ordered.map((row) => row.sortIndex), [0, 1, 0, 0, 1, 0]);
    expect(ordered.map((row) => row.episodeNumber), [2, 10, 1, 2, 10, 1]);
    expect(ordered.map((row) => row.isExtra), [
      false,
      false,
      true,
      false,
      false,
      false,
    ]);
    expect(ordered.map((row) => row.fileSize), [900, 1000, 50, 200, 300, 400]);

    // The ordered stream matches the future query.
    final streamed = await episodes.watchOrderedEpisodes(anime.id).first;
    expect(streamed.map((row) => row.relPath), ordered.map((r) => r.relPath));
  });

  test(
    'falls back to natural file-name order when numbers are missing',
    () async {
      final anime = await insertAnime(name: 'natural-fallback');
      await sync(anime, [
        scannedFile('episode b.mp4'),
        scannedFile('episode 01.mp4'),
        scannedFile('episode a.mp4'),
      ]);

      final ordered = await episodes.getOrderedEpisodes(anime.id);
      expect(ordered.map((row) => row.fileName), [
        'episode 01.mp4',
        'episode a.mp4',
        'episode b.mp4',
      ]);
      expect(ordered.map((row) => row.sortIndex), [0, 1, 2]);
      expect(ordered.map((row) => row.episodeNumber), [1, null, null]);
    },
  );

  test('rescan keeps progress, retains missing rows, and restores them when '
      'the file returns', () async {
    final anime = await insertAnime(name: 'missing-retention');
    await sync(anime, [
      scannedFile('episode01.mp4', size: 100),
      scannedFile('episode02.mp4', size: 200),
    ]);
    final initial = await episodes.getOrderedEpisodes(anime.id);
    final first = initial[0];
    final second = initial[1];
    final playedAt = DateTime.utc(2026, 2, 1, 12);
    await setProgress(
      second.id,
      watched: true,
      positionMs: 42000,
      durationMs: 60000,
      lastPlayedAt: playedAt,
    );

    // episode02 is temporarily absent; episode01 changed size; episode03 new.
    final secondScan = await sync(anime, [
      scannedFile('episode01.mp4', size: 111),
      scannedFile('episode03.mp4', size: 300),
    ], scannedAt: DateTime.utc(2026, 1, 3));
    expect(secondScan.applied, isTrue);
    expect(secondScan.added, 1);
    expect(secondScan.markedMissing, 1);
    expect(secondScan.videoCount, 2);

    final afterMissing = await episodes.getOrderedEpisodes(anime.id);
    expect(afterMissing, hasLength(3));
    final missingRow = afterMissing.firstWhere((row) => row.id == second.id);
    expect(missingRow.isMissing, isTrue);
    expect(missingRow.isWatched, isTrue);
    expect(missingRow.positionMs, 42000);
    expect(missingRow.durationMs, 60000);
    expect(missingRow.lastPlayedAt, playedAt);
    expect(afterMissing.firstWhere((row) => row.id == first.id).fileSize, 111);
    expect((await animeRepository.getAnimeById(anime.id))!.videoCount, 2);

    // episode02 returns with the same size and path: same row is restored.
    final thirdScan = await sync(anime, [
      scannedFile('episode01.mp4', size: 111),
      scannedFile('episode02.mp4', size: 200),
      scannedFile('episode03.mp4', size: 300),
    ]);
    expect(thirdScan.restored, 1);
    expect(thirdScan.added, 0);
    expect(thirdScan.renamed, 0);
    expect(thirdScan.markedMissing, 0);
    expect(thirdScan.videoCount, 3);

    final restored = await episodes.getOrderedEpisodes(anime.id);
    expect(restored, hasLength(3));
    final restoredRow = restored.firstWhere((row) => row.id == second.id);
    expect(restoredRow.isMissing, isFalse);
    expect(restoredRow.isWatched, isTrue);
    expect(restoredRow.positionMs, 42000);
    expect(restoredRow.lastPlayedAt, playedAt);
  });

  test(
    'detects a unique same-size rename in the same group and keeps progress',
    () async {
      final anime = await insertAnime(name: 'rename-same-group');
      await sync(anime, [
        scannedFile('episode01.mp4', size: 100),
        scannedFile('episode02.mp4', size: 200),
      ]);
      final before = await episodes.getOrderedEpisodes(anime.id);
      final renamedRow = before.first;
      await setProgress(
        renamedRow.id,
        watched: true,
        positionMs: 12000,
        durationMs: 30000,
        lastPlayedAt: DateTime.utc(2026, 2, 2),
      );

      final outcome = await sync(anime, [
        scannedFile('episode01-renamed.mp4', size: 100),
        scannedFile('episode02.mp4', size: 200),
      ]);

      expect(outcome.renamed, 1);
      expect(outcome.added, 0);
      expect(outcome.markedMissing, 0);
      expect(outcome.restored, 0);
      expect(outcome.videoCount, 2);

      final after = await episodes.getOrderedEpisodes(anime.id);
      expect(after, hasLength(2));
      final kept = after.firstWhere((row) => row.id == renamedRow.id);
      expect(kept.relPath, 'episode01-renamed.mp4');
      expect(kept.fileName, 'episode01-renamed.mp4');
      expect(kept.isMissing, isFalse);
      expect(kept.isWatched, isTrue);
      expect(kept.positionMs, 12000);
      expect(kept.lastPlayedAt, DateTime.utc(2026, 2, 2));
    },
  );

  test('detects a unique same-size move when the file name is unchanged and '
      'updates the group rows', () async {
    final anime = await insertAnime(name: 'rename-move');
    await sync(anime, [scannedFile('Season 1/episode01.mp4', size: 500)]);
    final before = await episodes.getOrderedEpisodes(anime.id);
    final moved = before.single;
    await setProgress(moved.id, watched: true, positionMs: 5000);

    final outcome = await sync(anime, [
      scannedFile('Season 2/episode01.mp4', size: 500),
    ]);

    expect(outcome.renamed, 1);
    expect(outcome.added, 0);
    expect(outcome.markedMissing, 0);

    final after = await episodes.getOrderedEpisodes(anime.id);
    expect(after, hasLength(1));
    expect(after.single.id, moved.id);
    expect(after.single.relPath, 'Season 2/episode01.mp4');
    expect(after.single.groupKey, 'Season 2');
    expect(after.single.isWatched, isTrue);
    expect(after.single.positionMs, 5000);

    final groups = await episodes.getEpisodeGroups(anime.id);
    expect(groups.map((group) => group.groupKey), ['Season 2']);
  });

  test('does not guess when a rename is ambiguous', () async {
    final anime = await insertAnime(name: 'rename-ambiguous');
    await sync(anime, [
      scannedFile('a.mp4', size: 100),
      scannedFile('b.mp4', size: 100),
    ]);
    final before = await episodes.getOrderedEpisodes(anime.id);
    final firstA = before.firstWhere((row) => row.fileName == 'a.mp4');
    await setProgress(firstA.id, watched: true, positionMs: 9000);

    final outcome = await sync(anime, [scannedFile('c.mp4', size: 100)]);

    expect(outcome.renamed, 0);
    expect(outcome.added, 1);
    expect(outcome.markedMissing, 2);
    expect(outcome.videoCount, 1);

    final after = await episodes.getOrderedEpisodes(anime.id);
    expect(after, hasLength(3));
    expect(
      after.firstWhere((row) => row.fileName == 'a.mp4').isMissing,
      isTrue,
    );
    expect(
      after.firstWhere((row) => row.fileName == 'a.mp4').isWatched,
      isTrue,
    );
    expect(
      after.firstWhere((row) => row.fileName == 'c.mp4').isMissing,
      isFalse,
    );
  });

  test('never guesses renames for zero-byte files', () async {
    final anime = await insertAnime(name: 'rename-zero-size');
    await sync(anime, [scannedFile('old.mp4', size: 0)]);

    final outcome = await sync(anime, [scannedFile('new.mp4', size: 0)]);

    expect(outcome.renamed, 0);
    expect(outcome.added, 1);
    expect(outcome.markedMissing, 1);
    final after = await episodes.getOrderedEpisodes(anime.id);
    expect(after, hasLength(2));
    expect(
      after.firstWhere((row) => row.fileName == 'old.mp4').isMissing,
      isTrue,
    );
  });

  test(
    'matches relative paths case-insensitively with forward slashes',
    () async {
      final anime = await insertAnime(name: 'case-insensitive');
      await sync(anime, [scannedFile('Season 1/Ep01.mp4', size: 100)]);
      final original = (await episodes.getOrderedEpisodes(anime.id)).single;
      await setProgress(original.id, watched: true, positionMs: 7000);

      final outcome = await sync(anime, [
        scannedFile(r'season 1\EP01.MP4', size: 100),
      ]);

      expect(outcome.added, 0);
      expect(outcome.renamed, 0);
      expect(outcome.markedMissing, 0);
      final after = (await episodes.getOrderedEpisodes(anime.id)).single;
      expect(after.id, original.id);
      expect(after.relPath, 'season 1/EP01.MP4');
      expect(after.isWatched, isTrue);
      expect(after.positionMs, 7000);
      expect(after.groupKey, 'season 1');
    },
  );

  test('rejects stale results when the folder path or anime changed', () async {
    final anime = await insertAnime(name: 'stale-old');
    final newPath = p.normalize(animeFolder('stale-new'));

    final wrongPath = await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: newPath,
      files: [scannedFile('episode01.mp4')],
      scannedAt: DateTime.utc(2026, 1, 2),
    );
    expect(wrongPath.applied, isFalse);
    expect(wrongPath.videoCount, 0);
    expect(await db.select(db.episodeTable).get(), isEmpty);
    expect(await db.select(db.episodeGroupTable).get(), isEmpty);
    final untouched = (await animeRepository.getAnimeById(anime.id))!;
    expect(untouched.videoCount, isNull);
    expect(untouched.lastScannedAt, isNull);

    final deleted = await episodes.applyScanResult(
      animeId: 9999,
      expectedFolderPath: animeFolder('nonexistent'),
      files: [scannedFile('episode01.mp4')],
      scannedAt: DateTime.utc(2026, 1, 2),
    );
    expect(deleted.applied, isFalse);
    expect(await db.select(db.episodeTable).get(), isEmpty);
  });

  test(
    're-linking keeps progress and the next scan matches by relative path',
    () async {
      final anime = await insertAnime(name: 'relink-old');
      await sync(anime, [
        scannedFile('episode01.mp4', size: 100),
        scannedFile('Season 1/episode02.mp4', size: 200),
      ]);
      final before = await episodes.getOrderedEpisodes(anime.id);
      final watched = before.first;
      await setProgress(
        watched.id,
        watched: true,
        positionMs: 45000,
        durationMs: 60000,
        lastPlayedAt: DateTime.utc(2026, 2, 5),
      );

      final newPath = p.normalize(animeFolder('relink-new'));
      final relinked = await animeRepository.updateAnimeFolderPath(
        animeId: anime.id,
        folderPath: newPath,
      );
      expect(relinked.folderPath, newPath);
      expect(relinked.videoCount, isNull);
      expect(relinked.lastScannedAt, isNull);

      // Rows and progress survive re-linking before any rescan.
      final preserved = await episodes.getOrderedEpisodes(anime.id);
      expect(preserved, hasLength(2));
      expect(preserved.first.id, watched.id);
      expect(preserved.first.isWatched, isTrue);
      expect(preserved.first.positionMs, 45000);

      // A late result for the old path is stale and ignored.
      final stale = await episodes.applyScanResult(
        animeId: anime.id,
        expectedFolderPath: animeFolder('relink-old'),
        files: [scannedFile('episode01.mp4', size: 100)],
        scannedAt: DateTime.utc(2026, 2, 6),
      );
      expect(stale.applied, isFalse);
      expect((await episodes.getOrderedEpisodes(anime.id)), hasLength(2));

      // Scanning the new path matches the same relative paths: no re-insert.
      final rescan = await episodes.applyScanResult(
        animeId: anime.id,
        expectedFolderPath: newPath,
        files: [
          scannedFile('episode01.mp4', size: 100),
          scannedFile('Season 1/episode02.mp4', size: 200),
        ],
        scannedAt: DateTime.utc(2026, 2, 7),
      );
      expect(rescan.applied, isTrue);
      expect(rescan.added, 0);
      expect(rescan.renamed, 0);
      expect(rescan.markedMissing, 0);
      expect(rescan.videoCount, 2);
      final after = await episodes.getOrderedEpisodes(anime.id);
      expect(after, hasLength(2));
      expect(after.first.id, watched.id);
      expect(after.first.isWatched, isTrue);
      expect(after.first.positionMs, 45000);
      final saved = (await animeRepository.getAnimeById(anime.id))!;
      expect(saved.videoCount, 2);
      expect(saved.lastScannedAt, DateTime.utc(2026, 2, 7));
    },
  );

  test('keeps custom group display names across rescans', () async {
    final anime = await insertAnime(name: 'group-display-name');
    await sync(anime, [scannedFile('Season 1/episode01.mp4')]);
    await (db.update(db.episodeGroupTable)..where(
          (table) =>
              table.animeId.equals(anime.id) &
              table.groupKey.equals('Season 1'),
        ))
        .write(const EpisodeGroupTableCompanion(displayName: Value('Arc One')));

    await sync(anime, [
      scannedFile('Season 1/episode01.mp4'),
      scannedFile('Specials/episode01.mp4'),
    ]);

    final groups = await episodes.getEpisodeGroups(anime.id);
    expect(groups.map((group) => group.groupKey), ['Season 1', 'Specials']);
    expect(
      groups.firstWhere((group) => group.groupKey == 'Season 1').displayName,
      'Arc One',
    );
    expect(
      groups.firstWhere((group) => group.groupKey == 'Specials').displayName,
      isNull,
    );
  });

  test('rescan repairs a misparsed episode number in place and preserves '
      'progress', () async {
    final anime = await insertAnime(name: 'repair-misparsed-number');
    const fileName = 'AnimePahe_Aldnoah_Zero_-_01_BD_1080p_FFF.mp4';
    await sync(anime, [scannedFile(fileName, size: 100)]);
    final original = (await episodes.getOrderedEpisodes(anime.id)).single;
    final playedAt = DateTime.utc(2026, 2, 1, 12);
    await setProgress(
      original.id,
      watched: true,
      positionMs: 42000,
      durationMs: 60000,
      lastPlayedAt: playedAt,
    );
    await (db.update(
      db.episodeTable,
    )..where((table) => table.id.equals(original.id))).write(
      const EpisodeTableCompanion(
        episodeNumber: Value(1080),
        sortIndex: Value(7),
      ),
    );
    final animeBefore = (await animeRepository.getAnimeById(anime.id))!;

    final outcome = await sync(anime, [
      scannedFile(fileName, size: 100),
    ], scannedAt: DateTime.utc(2026, 1, 3));

    expect(outcome.applied, isTrue);
    expect(outcome.added, 0);
    expect(outcome.renamed, 0);
    expect(outcome.markedMissing, 0);
    final repaired = (await episodes.getOrderedEpisodes(anime.id)).single;
    expect(repaired.id, original.id);
    expect(repaired.episodeNumber, 1);
    expect(repaired.sortIndex, 0);
    expect(repaired.positionMs, 42000);
    expect(repaired.isWatched, isTrue);
    expect(repaired.durationMs, 60000);
    expect(repaired.lastPlayedAt, playedAt);
    final animeAfter = (await animeRepository.getAnimeById(anime.id))!;
    expect(animeAfter.updatedAt, animeBefore.updatedAt);

    final repeated = await sync(anime, [
      scannedFile(fileName, size: 100),
    ], scannedAt: DateTime.utc(2026, 1, 4));
    expect(repeated.applied, isTrue);
    expect(repeated.added, 0);
    expect(repeated.renamed, 0);
    expect(repeated.markedMissing, 0);
    final afterRepeated = (await episodes.getOrderedEpisodes(anime.id)).single;
    expect(afterRepeated.id, original.id);
    expect(afterRepeated.episodeNumber, 1);
    expect(afterRepeated.sortIndex, 0);
    expect(afterRepeated.positionMs, 42000);
    expect(afterRepeated.isWatched, isTrue);
    expect(afterRepeated.durationMs, 60000);
    expect(afterRepeated.lastPlayedAt, playedAt);
    expect(await db.select(db.episodeTable).get(), hasLength(1));
  });

  test(
    'rescan repairs group episode numbers and restores numeric ordering',
    () async {
      final anime = await insertAnime(name: 'repair-group-ordering');
      final files = [
        scannedFile('Show_01_1080p.mp4', size: 100),
        scannedFile('Show_02_720p.mp4', size: 200),
        scannedFile('Show_10_480p.mp4', size: 300),
      ];
      await sync(anime, files);
      final original = await episodes.getOrderedEpisodes(anime.id);
      final byName = {for (final row in original) row.fileName: row};
      final first = byName['Show_01_1080p.mp4']!;
      final second = byName['Show_02_720p.mp4']!;
      final tenth = byName['Show_10_480p.mp4']!;
      await (db.update(
        db.episodeTable,
      )..where((table) => table.id.equals(first.id))).write(
        const EpisodeTableCompanion(
          episodeNumber: Value(1080),
          sortIndex: Value(2),
        ),
      );
      await (db.update(
        db.episodeTable,
      )..where((table) => table.id.equals(second.id))).write(
        const EpisodeTableCompanion(
          episodeNumber: Value(720),
          sortIndex: Value(1),
        ),
      );
      await (db.update(
        db.episodeTable,
      )..where((table) => table.id.equals(tenth.id))).write(
        const EpisodeTableCompanion(
          episodeNumber: Value(480),
          sortIndex: Value(0),
        ),
      );

      final outcome = await sync(
        anime,
        files,
        scannedAt: DateTime.utc(2026, 1, 3),
      );
      expect(outcome.applied, isTrue);
      expect(outcome.added, 0);
      expect(outcome.renamed, 0);
      expect(outcome.markedMissing, 0);
      final ordered = await episodes.getOrderedEpisodes(anime.id);
      expect(ordered.map((row) => row.id), [first.id, second.id, tenth.id]);
      expect(ordered.map((row) => row.episodeNumber), [1, 2, 10]);
      expect(ordered.map((row) => row.sortIndex), [0, 1, 2]);
    },
  );

  test('rolls back the entire sync when persistence fails', () async {
    final anime = await insertAnime(name: 'rollback');
    addTearDown(() async {
      await db.customStatement('DROP TRIGGER IF EXISTS block_anime_update');
    });
    await db.customStatement(
      "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );

    await expectLater(
      sync(anime, [scannedFile('episode01.mp4')]),
      throwsA(isA<PersistenceException>()),
    );

    expect(await db.select(db.episodeTable).get(), isEmpty);
    expect(await db.select(db.episodeGroupTable).get(), isEmpty);
    final saved = (await animeRepository.getAnimeById(anime.id))!;
    expect(saved.videoCount, isNull);
    expect(saved.lastScannedAt, isNull);
  });

  test('rejects relative expected folder paths as validation errors', () async {
    final anime = await insertAnime(name: 'validation');
    await expectLater(
      episodes.applyScanResult(
        animeId: anime.id,
        expectedFolderPath: r'relative\folder',
        files: const [],
        scannedAt: DateTime.utc(2026, 1, 2),
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  group('season group thumbnails', () {
    test('creates the group row on demand and reads it back', () async {
      final anime = await insertAnime(name: 'season-poster');
      expect(await episodes.getEpisodeGroups(anime.id), isEmpty);

      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'Season 2',
        storedRelativePath: 'thumbnails/1_s_a1b2c3.png',
      );

      final groups = await episodes.getEpisodeGroups(anime.id);
      expect(groups, hasLength(1));
      expect(groups.single.groupKey, 'Season 2');
      expect(groups.single.thumbnailPath, 'thumbnails/1_s_a1b2c3.png');
      expect(groups.single.displayName, isNull);
      expect(await episodes.getGroupThumbnails(anime.id), {
        'Season 2': 'thumbnails/1_s_a1b2c3.png',
      });
    });

    test('orders an on-demand group naturally next to existing rows', () async {
      final anime = await insertAnime(name: 'season-order');
      await sync(anime, [
        scannedFile('episode01.mp4'),
        scannedFile('S10/episode01.mp4'),
        scannedFile('S2/episode01.mp4'),
      ]);

      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'S3',
        storedRelativePath: 'thumbnails/1_s_aaaaaa.png',
      );

      final groups = await episodes.getEpisodeGroups(anime.id);
      expect(groups.map((group) => group.groupKey), ['', 'S2', 'S3', 'S10']);
      final added = groups.firstWhere((group) => group.groupKey == 'S3');
      expect(added.thumbnailPath, 'thumbnails/1_s_aaaaaa.png');
      expect(added.sortOrder, 2);
      expect(
        groups.firstWhere((group) => group.groupKey == 'S10').sortOrder,
        3,
      );
    });

    test('updates and clears the poster without deleting the row', () async {
      final anime = await insertAnime(name: 'season-update');
      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'Season 1',
        storedRelativePath: 'thumbnails/1_s_aaaaaa.png',
      );
      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'Season 1',
        storedRelativePath: 'thumbnails/1_s_bbbbbb.webp',
      );
      expect(await episodes.getGroupThumbnails(anime.id), {
        'Season 1': 'thumbnails/1_s_bbbbbb.webp',
      });

      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'Season 1',
        storedRelativePath: null,
      );

      final groups = await episodes.getEpisodeGroups(anime.id);
      expect(groups, hasLength(1));
      expect(groups.single.thumbnailPath, isNull);
      expect(await episodes.getGroupThumbnails(anime.id), isEmpty);
    });

    test('keeps season posters across a later scan sync', () async {
      final anime = await insertAnime(name: 'season-sync');
      await episodes.setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'Season 1',
        storedRelativePath: 'thumbnails/1_s_aaaaaa.png',
      );

      await sync(anime, [
        scannedFile('Season 1/episode01.mp4'),
        scannedFile('Season 2/episode01.mp4'),
      ]);
      final groups = await episodes.getEpisodeGroups(anime.id);
      expect(groups.map((group) => group.groupKey), ['Season 1', 'Season 2']);
      expect(
        groups
            .firstWhere((group) => group.groupKey == 'Season 1')
            .thumbnailPath,
        'thumbnails/1_s_aaaaaa.png',
      );
      expect(
        groups
            .firstWhere((group) => group.groupKey == 'Season 2')
            .thumbnailPath,
        isNull,
      );
    });

    test('rejects the Main group, invalid paths, and missing anime', () async {
      final anime = await insertAnime(name: 'season-validation');

      await expectLater(
        episodes.setGroupThumbnail(
          animeId: anime.id,
          groupKey: '',
          storedRelativePath: 'thumbnails/1_s_aaaaaa.png',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        episodes.setGroupThumbnail(
          animeId: anime.id,
          groupKey: 'Season 1',
          storedRelativePath: '../outside.png',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        episodes.setGroupThumbnail(
          animeId: anime.id,
          groupKey: 'Season 1',
          storedRelativePath: 'thumbnails/nested/1_s_aaaaaa.png',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        episodes.setGroupThumbnail(
          animeId: anime.id + 999,
          groupKey: 'Season 1',
          storedRelativePath: 'thumbnails/1_s_aaaaaa.png',
        ),
        throwsA(isA<AnimeNotFoundException>()),
      );
      expect(await db.select(db.episodeGroupTable).get(), isEmpty);
    });
  });
}

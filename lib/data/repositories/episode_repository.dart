import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/storage_paths.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import '../db/tables.dart';
import '../services/episode_models.dart';
import '../services/natural_sort.dart';
import 'repository_exceptions.dart';

/// Persistence for episode rows and season groups.
///
/// Episode rows are synchronized from a scan result without deleting rows:
/// matching is done by relative path first, then by a conservative rename
/// check, and unmatched existing rows are only flagged as missing. Watch
/// progress, durations, and watched flags are never touched by a scan.
class EpisodeRepository {
  EpisodeRepository(this._db);

  final AppDatabase _db;

  /// Applies [files] from a completed scan to [animeId] in one transaction.
  ///
  /// The write is skipped and [EpisodeSyncOutcome.stale] is returned when the
  /// anime no longer exists or its stored folder path no longer equals
  /// [expectedFolderPath]. All episode changes, ordering, group rows, and the
  /// cached `video_count`/`last_scanned_at` on the anime row commit together.
  Future<EpisodeSyncOutcome> applyScanResult({
    required int animeId,
    required String expectedFolderPath,
    required List<ScannedEpisodeFile> files,
    required DateTime scannedAt,
  }) async {
    final normalizedExpected = _validateFolderPath(expectedFolderPath);
    final scannedAtUtc = scannedAt.toUtc();

    return _guard('Could not save the scan result.', () async {
      try {
        return await _db.transaction(() async {
          final anime = await _findAnime(animeId);
          if (anime == null || anime.folderPath != normalizedExpected) {
            return const EpisodeSyncOutcome.stale();
          }

          final existing =
              await (_db.select(_db.episodeTable)
                    ..where((table) => table.animeId.equals(animeId))
                    ..orderBy([(table) => OrderingTerm.asc(table.id)]))
                  .get();

          // Deduplicate scanned files by case-insensitive relative path key.
          final scannedByKey = <String, ScannedEpisodeFile>{};
          for (final file in files) {
            final normalizedPath = file.relPath.replaceAll('\\', '/');
            final key = normalizeEpisodeRelPathKey(normalizedPath);
            if (key.isEmpty) {
              continue;
            }
            scannedByKey.putIfAbsent(
              key,
              () => ScannedEpisodeFile(
                relPath: normalizedPath,
                fileName: file.fileName,
                fileSize: file.fileSize,
                groupKey: file.groupKey,
              ),
            );
          }

          final existingByKey = <String, EpisodeRecord>{
            for (final row in existing)
              normalizeEpisodeRelPathKey(row.relPath): row,
          };

          final matchedExistingIds = <int>{};
          final matchedFileKeys = <String>{};
          var restored = 0;
          var renamed = 0;
          var added = 0;
          var markedMissing = 0;

          // 1. Exact relative-path matches keep their row and all progress.
          for (final entry in scannedByKey.entries) {
            final row = existingByKey[entry.key];
            if (row == null) {
              continue;
            }
            matchedExistingIds.add(row.id);
            matchedFileKeys.add(entry.key);
            final file = entry.value;
            final needsUpdate =
                row.fileSize != file.fileSize ||
                row.fileName != file.fileName ||
                row.groupKey != file.groupKey ||
                row.relPath != file.relPath ||
                row.isMissing;
            if (needsUpdate) {
              await _updateEpisode(
                row.id,
                EpisodeTableCompanion(
                  relPath: Value(file.relPath),
                  fileName: Value(file.fileName),
                  fileSize: Value(file.fileSize),
                  groupKey: Value(file.groupKey),
                  isMissing: const Value(false),
                ),
              );
              if (row.isMissing) {
                restored++;
              }
            }
          }

          // 2. Conservative rename detection for remaining rows and files.
          final leftoverExisting = [
            for (final row in existing)
              if (!matchedExistingIds.contains(row.id)) row,
          ];
          final leftoverKeys = [
            for (final key in scannedByKey.keys)
              if (!matchedFileKeys.contains(key)) key,
          ];

          final candidatesByExistingId = <int, List<String>>{
            for (final row in leftoverExisting)
              row.id: [
                for (final key in leftoverKeys)
                  if (_couldBeRename(row, scannedByKey[key]!)) key,
              ],
          };
          final existingByFileKey = <String, List<EpisodeRecord>>{
            for (final key in leftoverKeys)
              key: [
                for (final row in leftoverExisting)
                  if (_couldBeRename(row, scannedByKey[key]!)) row,
              ],
          };

          for (final row in leftoverExisting) {
            final candidates = candidatesByExistingId[row.id]!;
            if (candidates.length != 1) {
              continue;
            }
            final key = candidates.single;
            final reverseCandidates = existingByFileKey[key]!;
            if (reverseCandidates.length != 1) {
              continue;
            }
            final file = scannedByKey[key]!;
            await _updateEpisode(
              row.id,
              EpisodeTableCompanion(
                relPath: Value(file.relPath),
                fileName: Value(file.fileName),
                fileSize: Value(file.fileSize),
                groupKey: Value(file.groupKey),
                isMissing: const Value(false),
              ),
            );
            matchedExistingIds.add(row.id);
            matchedFileKeys.add(key);
            renamed++;
            if (row.isMissing) {
              restored++;
            }
          }

          // 3. Insert genuinely new files.
          for (final key in leftoverKeys) {
            if (matchedFileKeys.contains(key)) {
              continue;
            }
            final file = scannedByKey[key]!;
            await _db
                .into(_db.episodeTable)
                .insert(
                  EpisodeTableCompanion.insert(
                    animeId: animeId,
                    groupKey: Value(file.groupKey),
                    relPath: file.relPath,
                    fileName: file.fileName,
                    fileSize: Value(file.fileSize),
                    createdAt: scannedAtUtc,
                  ),
                );
            matchedFileKeys.add(key);
            added++;
          }

          // 4. Mark unmatched existing rows missing; never delete them.
          for (final row in existing) {
            if (matchedExistingIds.contains(row.id) || row.isMissing) {
              continue;
            }
            await _updateEpisode(
              row.id,
              const EpisodeTableCompanion(isMissing: Value(true)),
            );
            markedMissing++;
          }

          // 5. Recompute numbers, extras, ordering, and group rows.
          final allRows =
              await (_db.select(_db.episodeTable)
                    ..where((table) => table.animeId.equals(animeId))
                    ..orderBy([(table) => OrderingTerm.asc(table.id)]))
                  .get();

          final extraById = <int, bool>{
            for (final row in allRows)
              row.id: isExtraEpisodeName(episodeBaseName(row.fileName)),
          };
          final grouped = <String, List<EpisodeRecord>>{};
          for (final row in allRows) {
            grouped.putIfAbsent(row.groupKey, () => <EpisodeRecord>[]).add(row);
          }
          final groupKeys = grouped.keys.toList()
            ..sort(compareEpisodeGroupKeys);

          for (final groupKey in groupKeys) {
            final rows = grouped[groupKey]!;
            final numbers = <int, double?>{
              for (final row in rows)
                row.id: parseEpisodeNumber(episodeBaseName(row.fileName)),
            };
            final allParsed = rows.every((row) => numbers[row.id] != null);
            final sorted = List<EpisodeRecord>.of(rows);
            sorted.sort((a, b) {
              if (allParsed) {
                final numberComparison = numbers[a.id]!.compareTo(
                  numbers[b.id]!,
                );
                if (numberComparison != 0) {
                  return numberComparison;
                }
              }
              final nameComparison = compareNatural(a.fileName, b.fileName);
              if (nameComparison != 0) {
                return nameComparison;
              }
              return a.id.compareTo(b.id);
            });

            for (var index = 0; index < sorted.length; index++) {
              final row = sorted[index];
              final number = numbers[row.id];
              final isExtra = extraById[row.id]!;
              if (row.sortIndex != index ||
                  row.episodeNumber != number ||
                  row.isExtra != isExtra) {
                await _updateEpisode(
                  row.id,
                  EpisodeTableCompanion(
                    episodeNumber: Value(number),
                    sortIndex: Value(index),
                    isExtra: Value(isExtra),
                  ),
                );
              }
            }
          }

          await _syncGroupRows(animeId, groupKeys);

          final videoCount = allRows.where((row) {
            return !row.isMissing && !(extraById[row.id] ?? false);
          }).length;

          final updatedAnime =
              await (_db.update(_db.animeTable)..where(
                    (table) =>
                        table.id.equals(animeId) &
                        table.folderPath.equals(normalizedExpected),
                  ))
                  .write(
                    AnimeTableCompanion(
                      videoCount: Value(videoCount),
                      lastScannedAt: Value(scannedAtUtc),
                    ),
                  );
          if (updatedAnime == 0) {
            // Unreachable inside this transaction because the folder path was
            // checked above, but throwing rolls the transaction back safely.
            throw const _StaleScanException();
          }

          return EpisodeSyncOutcome(
            applied: true,
            videoCount: videoCount,
            added: added,
            renamed: renamed,
            markedMissing: markedMissing,
            restored: restored,
          );
        });
      } on _StaleScanException {
        return const EpisodeSyncOutcome.stale();
      }
    });
  }

  /// Streams all episodes of [animeId] ordered by group order, then natural
  /// episode order (the stored `sort_index`).
  Stream<List<EpisodeRecord>> watchOrderedEpisodes(int animeId) {
    final query =
        _db.select(_db.episodeTable).join([
            innerJoin(
              _db.episodeGroupTable,
              _db.episodeGroupTable.animeId.equalsExp(
                    _db.episodeTable.animeId,
                  ) &
                  _db.episodeGroupTable.groupKey.equalsExp(
                    _db.episodeTable.groupKey,
                  ),
            ),
          ])
          ..where(_db.episodeTable.animeId.equals(animeId))
          ..orderBy([
            OrderingTerm.asc(_db.episodeGroupTable.sortOrder),
            OrderingTerm.asc(_db.episodeTable.sortIndex),
            OrderingTerm.asc(_db.episodeTable.id),
          ]);
    return _guardStream(
      query.watch().map((rows) {
        return [for (final row in rows) row.readTable(_db.episodeTable)];
      }),
    );
  }

  Future<List<EpisodeRecord>> getOrderedEpisodes(int animeId) {
    return _guard('Could not load episodes.', () async {
      final groups = await _getGroupRows(animeId);
      final groupOrder = {
        for (final group in groups) group.groupKey: group.sortOrder,
      };
      final rows = await (_db.select(
        _db.episodeTable,
      )..where((table) => table.animeId.equals(animeId))).get();
      final sorted = List<EpisodeRecord>.of(rows);
      sorted.sort((a, b) {
        final groupComparison = (groupOrder[a.groupKey] ?? 1 << 30).compareTo(
          groupOrder[b.groupKey] ?? 1 << 30,
        );
        if (groupComparison != 0) {
          return groupComparison;
        }
        final indexComparison = a.sortIndex.compareTo(b.sortIndex);
        if (indexComparison != 0) {
          return indexComparison;
        }
        return a.id.compareTo(b.id);
      });
      return sorted;
    });
  }

  Stream<List<EpisodeGroupRecord>> watchEpisodeGroups(int animeId) {
    final query = _db.select(_db.episodeGroupTable)
      ..where((table) => table.animeId.equals(animeId))
      ..orderBy([
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.groupKey),
      ]);
    return _guardStream(query.watch());
  }

  Future<List<EpisodeGroupRecord>> getEpisodeGroups(int animeId) {
    return _guard(
      'Could not load episode groups.',
      () => _getGroupRows(animeId),
    );
  }

  /// Returns the stored season poster paths of [animeId], keyed by group key.
  /// Groups without a season poster are omitted.
  Future<Map<String, String>> getGroupThumbnails(int animeId) {
    return _guard('Could not load season posters.', () async {
      final groups = await _getGroupRows(animeId);
      return {
        for (final group in groups)
          if (group.thumbnailPath != null) group.groupKey: group.thumbnailPath!,
      };
    });
  }

  /// Sets or clears the season poster of the `(animeId, groupKey)` group.
  ///
  /// The `episode_group` row is created on demand when it does not exist yet,
  /// so saving a poster never depends on the scanner having run first. Pass
  /// `null` for [storedRelativePath] to clear the poster. Non-null paths are
  /// stored relative to `userdata/`, e.g. `thumbnails/12_s_a1b2c3.jpg`.
  /// The Main group (`groupKey == ''`) cannot hold a season poster.
  Future<void> setGroupThumbnail({
    required int animeId,
    required String groupKey,
    required String? storedRelativePath,
  }) async {
    if (groupKey.isEmpty) {
      throw const ValidationException(
        'The Main group always uses the main poster.',
      );
    }
    final normalizedPath = _validateGroupThumbnailPath(storedRelativePath);
    return _guard('Could not save the season poster.', () async {
      await _db.transaction(() async {
        final anime = await _findAnime(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }
        final existing =
            await (_db.select(_db.episodeGroupTable)..where(
                  (table) =>
                      table.animeId.equals(animeId) &
                      table.groupKey.equals(groupKey),
                ))
                .getSingleOrNull();
        if (existing == null) {
          // Clearing a poster that was never stored needs no row at all.
          if (normalizedPath == null) {
            return;
          }
          await _db
              .into(_db.episodeGroupTable)
              .insert(
                EpisodeGroupTableCompanion.insert(
                  animeId: animeId,
                  groupKey: groupKey,
                  thumbnailPath: Value(normalizedPath),
                ),
              );
          // Keep the same natural group order the scanner produces so chips
          // and episode ordering stay stable for on-demand rows too.
          final groups = await _getGroupRows(animeId);
          final orderedKeys = [for (final group in groups) group.groupKey]
            ..sort(compareEpisodeGroupKeys);
          for (var index = 0; index < orderedKeys.length; index++) {
            final key = orderedKeys[index];
            final group = groups.firstWhere((row) => row.groupKey == key);
            if (group.sortOrder == index) {
              continue;
            }
            await (_db.update(_db.episodeGroupTable)..where(
                  (table) =>
                      table.animeId.equals(animeId) &
                      table.groupKey.equals(key),
                ))
                .write(EpisodeGroupTableCompanion(sortOrder: Value(index)));
          }
          return;
        }
        await (_db.update(_db.episodeGroupTable)..where(
              (table) =>
                  table.animeId.equals(animeId) &
                  table.groupKey.equals(groupKey),
            ))
            .write(
              EpisodeGroupTableCompanion(thumbnailPath: Value(normalizedPath)),
            );
      });
    });
  }

  Future<List<EpisodeGroupRecord>> _getGroupRows(int animeId) {
    final query = _db.select(_db.episodeGroupTable)
      ..where((table) => table.animeId.equals(animeId))
      ..orderBy([(table) => OrderingTerm.asc(table.sortOrder)]);
    return query.get();
  }

  /// Loads one episode row together with its anime record.
  Future<EpisodeWithAnime?> getEpisodeWithAnime(int episodeId) {
    return _guard('Could not load the episode.', () async {
      final episode = await _findEpisode(episodeId);
      if (episode == null) {
        return null;
      }
      final anime = await _findAnime(episode.animeId);
      if (anime == null) {
        return null;
      }
      return EpisodeWithAnime(episode: episode, anime: anime);
    });
  }

  Future<EpisodeRecord?> getEpisodeById(int episodeId) {
    return _guard('Could not load the episode.', () => _findEpisode(episodeId));
  }

  /// Sets the watched flag for one episode. Missing files are ignored.
  Future<EpisodeBulkResult> setEpisodeWatched({
    required int animeId,
    required int episodeId,
    required bool watched,
    bool autoUpdateStatus = true,
  }) {
    return bulkSetWatched(
      animeId: animeId,
      episodeIds: <int>[episodeId],
      watched: watched,
      autoUpdateStatus: autoUpdateStatus,
    );
  }

  /// Sets the watched flag for several episodes in one transaction.
  ///
  /// Marking watched sets `is_watched = 1` and `position_ms = 0`; marking
  /// unwatched sets `is_watched = 0` and `position_ms = 0`. `last_played_at`
  /// is never changed here, so bulk marking does not create Continue Watching
  /// entries. Missing rows are skipped. The returned snapshots capture the
  /// previous state for Undo, and the anime's automatic watch status is
  /// recomputed when [autoUpdateStatus] is enabled.
  Future<EpisodeBulkResult> bulkSetWatched({
    required int animeId,
    required Iterable<int> episodeIds,
    required bool watched,
    bool autoUpdateStatus = true,
  }) {
    final ids = episodeIds.toSet().toList()..sort();
    return _guard('Could not update episodes.', () {
      return _db.transaction(() async {
        final anime = await _findAnime(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }
        if (ids.isEmpty) {
          return const EpisodeBulkResult(changedCount: 0);
        }
        return _applyWatched(
          animeId,
          ids,
          watched: watched,
          autoUpdateStatus: autoUpdateStatus,
        );
      });
    });
  }

  Future<EpisodeBulkResult> _applyWatched(
    int animeId,
    List<int> ids, {
    required bool watched,
    required bool autoUpdateStatus,
  }) async {
    final rows =
        await (_db.select(_db.episodeTable)..where(
              (table) => table.animeId.equals(animeId) & table.id.isIn(ids),
            ))
            .get();
    final previous = <EpisodeProgressSnapshot>[];
    var changed = 0;
    for (final row in rows) {
      if (row.isMissing) {
        continue;
      }
      if (row.isWatched == watched && row.positionMs == 0) {
        continue;
      }
      previous.add(
        EpisodeProgressSnapshot(
          episodeId: row.id,
          animeId: animeId,
          isWatched: row.isWatched,
          positionMs: row.positionMs,
        ),
      );
      await _updateEpisode(
        row.id,
        EpisodeTableCompanion(
          isWatched: Value(watched),
          positionMs: const Value(0),
        ),
      );
      changed++;
    }
    final status = await _recomputeAutoStatus(
      animeId,
      autoUpdateStatus: autoUpdateStatus,
    );
    return EpisodeBulkResult(
      changedCount: changed,
      previousStates: previous,
      animeWatchStatus: status,
    );
  }

  /// Marks every non-missing episode before [episodeId] in the same group's
  /// stored order as watched.
  Future<EpisodeBulkResult> markPreviousWatched({
    required int animeId,
    required int episodeId,
    bool autoUpdateStatus = true,
  }) {
    return _guard('Could not update episodes.', () {
      return _db.transaction(() async {
        final anime = await _findAnime(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }
        final target = await _findEpisode(episodeId);
        if (target == null || target.animeId != animeId) {
          throw EpisodeNotFoundException(episodeId);
        }
        final ids =
            await (_db.select(_db.episodeTable)..where(
                  (table) =>
                      table.animeId.equals(animeId) &
                      table.groupKey.equals(target.groupKey) &
                      table.sortIndex.isSmallerThanValue(target.sortIndex) &
                      table.isMissing.equals(false) &
                      table.isWatched.equals(false),
                ))
                .map((table) => table.id)
                .get();
        if (ids.isEmpty) {
          final status = await _recomputeAutoStatus(
            animeId,
            autoUpdateStatus: autoUpdateStatus,
          );
          return EpisodeBulkResult(changedCount: 0, animeWatchStatus: status);
        }
        return _applyWatched(
          animeId,
          ids,
          watched: true,
          autoUpdateStatus: autoUpdateStatus,
        );
      });
    });
  }

  /// Clears the saved resume position of the selected episodes without
  /// touching their watched flag or `last_played_at`.
  Future<EpisodeBulkResult> resetProgress({
    required int animeId,
    required Iterable<int> episodeIds,
  }) {
    final ids = episodeIds.toSet().toList()..sort();
    return _guard('Could not reset episode progress.', () {
      return _db.transaction(() async {
        final anime = await _findAnime(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }
        if (ids.isEmpty) {
          return const EpisodeBulkResult(changedCount: 0);
        }
        final rows =
            await (_db.select(_db.episodeTable)..where(
                  (table) => table.animeId.equals(animeId) & table.id.isIn(ids),
                ))
                .get();
        final previous = <EpisodeProgressSnapshot>[];
        var changed = 0;
        for (final row in rows) {
          if (row.positionMs == 0) {
            continue;
          }
          previous.add(
            EpisodeProgressSnapshot(
              episodeId: row.id,
              animeId: animeId,
              isWatched: row.isWatched,
              positionMs: row.positionMs,
            ),
          );
          await _updateEpisode(
            row.id,
            const EpisodeTableCompanion(positionMs: Value(0)),
          );
          changed++;
        }
        return EpisodeBulkResult(
          changedCount: changed,
          previousStates: previous,
        );
      });
    });
  }

  /// Restores watch states captured by [bulkSetWatched] or [resetProgress].
  /// Used by the snackbar Undo action.
  Future<void> restoreEpisodeStates({
    required int animeId,
    required List<EpisodeProgressSnapshot> states,
    bool autoUpdateStatus = true,
  }) {
    if (states.isEmpty) {
      return Future<void>.value();
    }
    return _guard('Could not restore episode progress.', () {
      return _db.transaction(() async {
        final anime = await _findAnime(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }
        for (final state in states) {
          if (state.animeId != animeId) {
            continue;
          }
          await (_db.update(_db.episodeTable)..where(
                (table) =>
                    table.id.equals(state.episodeId) &
                    table.animeId.equals(animeId),
              ))
              .write(
                EpisodeTableCompanion(
                  isWatched: Value(state.isWatched),
                  positionMs: Value(state.positionMs),
                ),
              );
        }
        await _recomputeAutoStatus(animeId, autoUpdateStatus: autoUpdateStatus);
      });
    });
  }

  /// Persists player progress for [episodeId] in one transaction.
  ///
  /// The watched threshold is evaluated on every save: an episode becomes
  /// watched when the position reaches [thresholdPercent] of the duration or
  /// the end. A watched episode stays watched, its stored position resets to
  /// zero, and its duration is stored the first time it is known.
  ///
  /// Pass `evaluateWatched: false` to store progress without letting that
  /// save flip the episode to watched. The player uses it for seek-only
  /// saves such as the opening-skip button, so jumping past the threshold
  /// does not mark the episode watched by itself.
  Future<EpisodeProgressResult> saveProgress({
    required int episodeId,
    required int positionMs,
    required int durationMs,
    required int thresholdPercent,
    bool autoUpdateStatus = true,
    bool evaluateWatched = true,
  }) {
    final safeThreshold = thresholdPercent.clamp(1, 100);
    final safePosition = positionMs < 0 ? 0 : positionMs;
    final safeDuration = durationMs < 0 ? 0 : durationMs;
    return _guard('Could not save playback progress.', () {
      return _db.transaction(() async {
        final episode = await _findEpisode(episodeId);
        if (episode == null) {
          throw EpisodeNotFoundException(episodeId);
        }
        final anime = await _findAnime(episode.animeId);
        if (anime == null) {
          throw AnimeNotFoundException(episode.animeId);
        }
        final endReached =
            evaluateWatched && safeDuration > 0 && safePosition >= safeDuration;
        final thresholdReached =
            evaluateWatched &&
            safeDuration > 0 &&
            safePosition * 100 >= safeDuration * safeThreshold;
        final reachedWatched = endReached || thresholdReached;
        final becameWatched = !episode.isWatched && reachedWatched;
        final isWatched = episode.isWatched || reachedWatched;
        final existingDuration = episode.durationMs;
        final storedDuration = existingDuration != null && existingDuration > 0
            ? existingDuration
            : (safeDuration > 0 ? safeDuration : null);
        final storedPosition = isWatched ? 0 : safePosition;
        await _updateEpisode(
          episodeId,
          EpisodeTableCompanion(
            positionMs: Value(storedPosition),
            durationMs: Value<int?>(storedDuration),
            isWatched: Value(isWatched),
            lastPlayedAt: Value<DateTime?>(DateTime.now().toUtc()),
          ),
        );
        final status = await _recomputeAutoStatus(
          episode.animeId,
          autoUpdateStatus: autoUpdateStatus,
        );
        return EpisodeProgressResult(
          episodeId: episodeId,
          isWatched: isWatched,
          becameWatched: becameWatched,
          animeWatchStatus: status,
        );
      });
    });
  }

  /// Watched and total counts for every anime that has counted episodes.
  Stream<Map<int, EpisodeCounts>> watchEpisodeCounts() {
    return _guardStream(
      _db.select(_db.episodeTable).watch().map(_countEpisodesByAnime),
    );
  }

  Future<Map<int, EpisodeCounts>> getEpisodeCounts() {
    return _guard('Could not load episode counts.', () async {
      final rows = await _db.select(_db.episodeTable).get();
      return _countEpisodesByAnime(rows);
    });
  }

  Map<int, EpisodeCounts> _countEpisodesByAnime(List<EpisodeRecord> rows) {
    final watchedByAnime = <int, int>{};
    final totalByAnime = <int, int>{};
    for (final row in rows) {
      if (row.isMissing || row.isExtra) {
        continue;
      }
      totalByAnime[row.animeId] = (totalByAnime[row.animeId] ?? 0) + 1;
      if (row.isWatched) {
        watchedByAnime[row.animeId] = (watchedByAnime[row.animeId] ?? 0) + 1;
      }
    }
    return <int, EpisodeCounts>{
      for (final animeId in totalByAnime.keys)
        animeId: EpisodeCounts(
          watched: watchedByAnime[animeId] ?? 0,
          total: totalByAnime[animeId]!,
        ),
    };
  }

  /// Returns entries for the Home Continue Watching row, newest first.
  ///
  /// Each anime appears once, using its most recently played non-missing
  /// episode. When that episode is already watched, the next unwatched
  /// episode in watch order is used instead.
  Future<List<ContinueWatchingEntry>> getContinueWatching({int limit = 10}) {
    return _guard('Could not load continue watching.', () async {
      final played =
          await (_db.select(_db.episodeTable)
                ..where(
                  (table) =>
                      table.lastPlayedAt.isNotNull() &
                      table.isMissing.equals(false),
                )
                ..orderBy([(table) => OrderingTerm.desc(table.lastPlayedAt)]))
              .get();
      final latestByAnime = <int, EpisodeRecord>{};
      for (final row in played) {
        latestByAnime.putIfAbsent(row.animeId, () => row);
      }

      final entries = <ContinueWatchingEntry>[];
      for (final latest in latestByAnime.values) {
        if (entries.length >= limit) {
          break;
        }
        final anime = await _findAnime(latest.animeId);
        if (anime == null) {
          continue;
        }
        final groups = await _getGroupRows(anime.id);
        final groupOrder = <String, int>{
          for (final group in groups) group.groupKey: group.sortOrder,
        };
        final ordered = await _orderedEpisodes(anime.id, groupOrder);
        final usable = [
          for (final row in ordered)
            if (!row.isMissing && !row.isExtra) row,
        ];

        var candidate = latest;
        if (!latest.isWatched && latest.positionMs > 0) {
          candidate = latest;
        } else if (latest.isWatched) {
          final index = usable.indexWhere((row) => row.id == latest.id);
          EpisodeRecord? nextUnwatched;
          if (index >= 0) {
            for (final row in usable.skip(index + 1)) {
              if (!row.isWatched) {
                nextUnwatched = row;
                break;
              }
            }
          }
          candidate = nextUnwatched ?? latest;
        }
        String? groupDisplay;
        for (final group in groups) {
          if (group.groupKey == candidate.groupKey) {
            groupDisplay = group.displayName;
            break;
          }
        }
        entries.add(
          ContinueWatchingEntry(
            anime: anime,
            episode: candidate,
            groupDisplayName: episodeGroupDisplayName(
              candidate.groupKey,
              groupDisplay,
            ),
          ),
        );
      }
      return entries;
    });
  }

  /// Streams [getContinueWatching] and re-runs it whenever episode, group, or
  /// anime rows change, so the Home row stays in sync with playback.
  Stream<List<ContinueWatchingEntry>> watchContinueWatching({int limit = 10}) {
    final controller = StreamController<List<ContinueWatchingEntry>>();
    final subscriptions = <StreamSubscription<Object?>>[];
    var sequence = 0;
    var closed = false;

    Future<void> reload() async {
      final current = ++sequence;
      try {
        final entries = await getContinueWatching(limit: limit);
        if (!closed && current == sequence) {
          controller.add(entries);
        }
      } on RepositoryException catch (error, stackTrace) {
        if (!closed && current == sequence) {
          controller.addError(error, stackTrace);
        }
      }
    }

    controller
      ..onListen = () {
        // Each Drift watch stream emits its initial rows on listen; the
        // explicit reload below covers that first load, so later emissions
        // are the only change signals.
        subscriptions
          ..add(
            _db
                .select(_db.episodeTable)
                .watch()
                .skip(1)
                .listen((_) => unawaited(reload())),
          )
          ..add(
            _db
                .select(_db.animeTable)
                .watch()
                .skip(1)
                .listen((_) => unawaited(reload())),
          )
          ..add(
            _db
                .select(_db.episodeGroupTable)
                .watch()
                .skip(1)
                .listen((_) => unawaited(reload())),
          );
        unawaited(reload());
      }
      ..onCancel = () async {
        closed = true;
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      };
    return _guardStream(controller.stream);
  }

  Future<List<EpisodeRecord>> _orderedEpisodes(
    int animeId,
    Map<String, int> groupOrder,
  ) async {
    final rows = await _episodesForAnime(animeId);
    final sorted = List<EpisodeRecord>.of(rows);
    sorted.sort((a, b) {
      final groupComparison = (groupOrder[a.groupKey] ?? 1 << 30).compareTo(
        groupOrder[b.groupKey] ?? 1 << 30,
      );
      if (groupComparison != 0) {
        return groupComparison;
      }
      final indexComparison = a.sortIndex.compareTo(b.sortIndex);
      if (indexComparison != 0) {
        return indexComparison;
      }
      return a.id.compareTo(b.id);
    });
    return sorted;
  }

  Future<List<EpisodeRecord>> _episodesForAnime(int animeId) {
    return (_db.select(
      _db.episodeTable,
    )..where((table) => table.animeId.equals(animeId))).get();
  }

  /// Recomputes the anime's automatic watch status after a progress change.
  ///
  /// Rules: `none` becomes `watching` once any counted episode has progress or
  /// is watched; `watching` (or `none`) becomes `completed` when every
  /// countable episode is watched. `dropped` is never overwritten. Returns the
  /// new status when it changed, otherwise `null`.
  Future<String?> _recomputeAutoStatus(
    int animeId, {
    required bool autoUpdateStatus,
  }) async {
    if (!autoUpdateStatus) {
      return null;
    }
    final anime = await _findAnime(animeId);
    if (anime == null || anime.watchStatus == WatchStatusValues.dropped) {
      return null;
    }
    final rows = await _episodesForAnime(animeId);
    final counted = [
      for (final row in rows)
        if (!row.isMissing && !row.isExtra) row,
    ];
    if (counted.isEmpty) {
      return null;
    }
    final allWatched = counted.every((row) => row.isWatched);
    final hasProgress = counted.any(
      (row) => row.isWatched || row.positionMs > 0,
    );
    final String? next;
    if (allWatched) {
      next = WatchStatusValues.completed;
    } else if (anime.watchStatus == WatchStatusValues.completed) {
      next = hasProgress ? WatchStatusValues.watching : WatchStatusValues.none;
    } else if (anime.watchStatus == WatchStatusValues.none && hasProgress) {
      next = WatchStatusValues.watching;
    } else {
      next = null;
    }
    if (next == null || next == anime.watchStatus) {
      return null;
    }
    await (_db.update(_db.animeTable)
          ..where((table) => table.id.equals(animeId)))
        .write(AnimeTableCompanion(watchStatus: Value(next)));
    return next;
  }

  Future<EpisodeRecord?> _findEpisode(int episodeId) {
    return (_db.select(
      _db.episodeTable,
    )..where((table) => table.id.equals(episodeId))).getSingleOrNull();
  }

  Future<AnimeRecord?> _findAnime(int animeId) {
    return (_db.select(
      _db.animeTable,
    )..where((table) => table.id.equals(animeId))).getSingleOrNull();
  }

  Future<void> _updateEpisode(int episodeId, EpisodeTableCompanion companion) {
    return (_db.update(
      _db.episodeTable,
    )..where((table) => table.id.equals(episodeId))).write(companion);
  }

  Future<void> _syncGroupRows(int animeId, List<String> groupKeys) async {
    final existingGroups = await _getGroupRows(animeId);
    final existingByKey = {
      for (final group in existingGroups) group.groupKey: group,
    };
    for (var index = 0; index < groupKeys.length; index++) {
      final groupKey = groupKeys[index];
      final existing = existingByKey[groupKey];
      if (existing == null) {
        await _db
            .into(_db.episodeGroupTable)
            .insert(
              EpisodeGroupTableCompanion.insert(
                animeId: animeId,
                groupKey: groupKey,
                sortOrder: Value(index),
              ),
            );
      } else if (existing.sortOrder != index) {
        await (_db.update(_db.episodeGroupTable)..where(
              (table) =>
                  table.animeId.equals(animeId) &
                  table.groupKey.equals(groupKey),
            ))
            .write(EpisodeGroupTableCompanion(sortOrder: Value(index)));
      }
    }
    final currentKeys = groupKeys.toSet();
    for (final group in existingGroups) {
      if (currentKeys.contains(group.groupKey)) {
        continue;
      }
      await (_db.delete(_db.episodeGroupTable)..where(
            (table) =>
                table.animeId.equals(animeId) &
                table.groupKey.equals(group.groupKey),
          ))
          .go();
    }
  }

  /// Two leftover rows may be treated as a rename when sizes are equal and
  /// positive and either the file name or the group matches.
  bool _couldBeRename(EpisodeRecord row, ScannedEpisodeFile file) {
    if (row.fileSize <= 0 || row.fileSize != file.fileSize) {
      return false;
    }
    return row.fileName.toLowerCase() == file.fileName.toLowerCase() ||
        row.groupKey == file.groupKey;
  }

  String _validateFolderPath(String folderPath) {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Anime folder path cannot be empty.');
    }
    if (!p.isAbsolute(trimmed)) {
      throw const ValidationException(
        'Anime folder path must be an absolute path.',
      );
    }
    return p.normalize(trimmed);
  }

  String? _validateGroupThumbnailPath(String? storedRelativePath) {
    if (storedRelativePath == null) {
      return null;
    }
    try {
      return StoragePaths.normalizeStoredThumbnailPath(
        storedRelativePath.trim(),
      );
    } on StorageException {
      throw const ValidationException(
        'Season poster path must be relative to userdata/ and inside the '
        'thumbnails folder.',
      );
    }
  }

  Future<T> _guard<T>(String message, Future<T> Function() operation) async {
    try {
      return await operation();
    } on RepositoryException {
      rethrow;
    } catch (error) {
      throw PersistenceException(message, cause: error);
    }
  }

  Stream<T> _guardStream<T>(Stream<T> source) {
    return source.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (error is RepositoryException) {
            sink.addError(error, stackTrace);
          } else {
            sink.addError(
              PersistenceException('Could not load episodes.', cause: error),
              stackTrace,
            );
          }
        },
      ),
    );
  }
}

class _StaleScanException implements Exception {
  const _StaleScanException();
}

/// One episode row together with the anime it belongs to.
class EpisodeWithAnime {
  const EpisodeWithAnime({required this.episode, required this.anime});

  final EpisodeRecord episode;
  final AnimeRecord anime;
}

/// One entry for the Home Continue Watching row.
class ContinueWatchingEntry {
  const ContinueWatchingEntry({
    required this.anime,
    required this.episode,
    required this.groupDisplayName,
  });

  final AnimeRecord anime;
  final EpisodeRecord episode;
  final String groupDisplayName;
}

final episodeRepositoryProvider = Provider<EpisodeRepository>((ref) {
  return EpisodeRepository(ref.watch(databaseProvider));
});

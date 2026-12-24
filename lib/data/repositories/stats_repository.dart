import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import '../db/tables.dart';
import 'repository_exceptions.dart';

/// One row of the "Anime per category" list.
class CategoryAnimeCount {
  const CategoryAnimeCount({required this.name, required this.animeCount});

  final String name;
  final int animeCount;
}

/// One row of the "Top anime by watched episodes" list.
class TopAnimeWatched {
  const TopAnimeWatched({required this.title, required this.watchedCount});

  final String title;
  final int watchedCount;
}

/// All numbers shown on the Statistics page.
///
/// Episode numbers ignore missing files and extras, matching the episode
/// list counts and card progress chips.
class LibraryStatistics {
  const LibraryStatistics({
    required this.totalAnime,
    required this.favoriteAnime,
    required this.watchingAnime,
    required this.completedAnime,
    required this.droppedAnime,
    required this.noStatusAnime,
    required this.animeWithNoEpisodes,
    required this.totalEpisodes,
    required this.watchedEpisodes,
    required this.inProgressEpisodes,
    required this.unwatchedEpisodes,
    required this.timeWatchedMs,
    required this.runtimeOfPlayedMs,
    required this.categoriesCount,
    required this.homeTabsCount,
    required this.animePerCategory,
    required this.topAnime,
    required this.databaseSizeBytes,
    required this.thumbnailCount,
    required this.thumbnailSizeBytes,
  });

  final int totalAnime;
  final int favoriteAnime;
  final int watchingAnime;
  final int completedAnime;
  final int droppedAnime;
  final int noStatusAnime;
  final int animeWithNoEpisodes;

  final int totalEpisodes;
  final int watchedEpisodes;
  final int inProgressEpisodes;
  final int unwatchedEpisodes;
  final int timeWatchedMs;
  final int runtimeOfPlayedMs;

  final int categoriesCount;
  final int homeTabsCount;
  final List<CategoryAnimeCount> animePerCategory;
  final List<TopAnimeWatched> topAnime;

  final int databaseSizeBytes;
  final int thumbnailCount;
  final int thumbnailSizeBytes;
}

/// Formats a watched-time duration as `3d 4h`, `12h 30m`, or `45m`.
String formatWatchDuration(int milliseconds) {
  final totalMinutes = milliseconds <= 0 ? 0 : milliseconds ~/ 60000;
  final days = totalMinutes ~/ (24 * 60);
  final hours = (totalMinutes % (24 * 60)) ~/ 60;
  final minutes = totalMinutes % 60;
  if (days > 0) {
    return hours > 0 ? '${days}d ${hours}h' : '${days}d';
  }
  if (hours > 0) {
    return minutes > 0 ? '${hours}h ${minutes}m' : '${hours}h';
  }
  return '${minutes}m';
}

/// Formats the watched share of episodes as a whole percentage.
String formatWatchedPercent(int watched, int total) {
  if (total <= 0) {
    return '—';
  }
  return '${(watched * 100 / total).round()}%';
}

/// Aggregates library and episode numbers with plain SQL queries.
///
/// Storage numbers are read from the existing `userdata` layout: the
/// database file and the top-level files inside `userdata/thumbnails`.
class StatsRepository {
  StatsRepository(this._db, this._storagePaths);

  final AppDatabase _db;
  final StoragePaths _storagePaths;

  Future<LibraryStatistics> loadStatistics() {
    return _guard('Could not load statistics.', () async {
      final totalAnime = await _count('SELECT COUNT(*) AS value FROM anime');
      final favoriteAnime = await _count(
        'SELECT COUNT(*) AS value FROM anime WHERE is_favorite = 1',
      );
      final statusRows = await _db
          .customSelect(
            'SELECT watch_status AS status, COUNT(*) AS value '
            'FROM anime GROUP BY watch_status',
          )
          .get();
      final statusCounts = <String, int>{
        for (final row in statusRows)
          row.read<String>('status'): row.read<int>('value'),
      };
      final animeWithNoEpisodes = await _count(
        'SELECT COUNT(*) AS value FROM anime WHERE video_count = 0',
      );

      final episodeRow = await _db
          .customSelect(
            'SELECT COUNT(*) AS total, '
            'COALESCE(SUM(is_watched), 0) AS watched, '
            'COALESCE(SUM(CASE WHEN is_watched = 0 AND position_ms > 0 '
            'THEN 1 ELSE 0 END), 0) AS in_progress, '
            'COALESCE(SUM(CASE WHEN is_watched = 0 AND position_ms = 0 '
            'THEN 1 ELSE 0 END), 0) AS unwatched '
            'FROM episode WHERE is_missing = 0 AND is_extra = 0',
          )
          .getSingle();
      final timeWatchedMs = await _count(
        'SELECT COALESCE(SUM(CASE WHEN is_watched = 1 '
        'THEN COALESCE(duration_ms, 0) ELSE position_ms END), 0) AS value '
        'FROM episode WHERE is_missing = 0 AND is_extra = 0',
      );
      final runtimeOfPlayedMs = await _count(
        'SELECT COALESCE(SUM(duration_ms), 0) AS value FROM episode '
        'WHERE is_missing = 0 AND is_extra = 0 '
        'AND duration_ms IS NOT NULL AND duration_ms > 0',
      );

      final categoriesCount = await _count(
        'SELECT COUNT(*) AS value FROM category',
      );
      final homeTabsCount = await _count(
        'SELECT COUNT(*) AS value FROM home_tab',
      );

      final categoryRows = await _db
          .customSelect(
            'SELECT c.name AS name, COUNT(ac.anime_id) AS n '
            'FROM category c '
            'LEFT JOIN anime_category ac ON ac.category_id = c.id '
            'GROUP BY c.id, c.name '
            'ORDER BY n DESC, c.name COLLATE NOCASE ASC',
          )
          .get();
      final topRows = await _db
          .customSelect(
            'SELECT a.title AS title, COUNT(*) AS watched '
            'FROM episode e JOIN anime a ON a.id = e.anime_id '
            'WHERE e.is_watched = 1 AND e.is_missing = 0 AND e.is_extra = 0 '
            'GROUP BY a.id, a.title '
            'ORDER BY watched DESC, a.title COLLATE NOCASE ASC LIMIT 5',
          )
          .get();

      final storage = _readStorageSizes();

      return LibraryStatistics(
        totalAnime: totalAnime,
        favoriteAnime: favoriteAnime,
        watchingAnime: statusCounts[WatchStatusValues.watching] ?? 0,
        completedAnime: statusCounts[WatchStatusValues.completed] ?? 0,
        droppedAnime: statusCounts[WatchStatusValues.dropped] ?? 0,
        noStatusAnime: statusCounts[WatchStatusValues.none] ?? 0,
        animeWithNoEpisodes: animeWithNoEpisodes,
        totalEpisodes: episodeRow.read<int>('total'),
        watchedEpisodes: episodeRow.read<int>('watched'),
        inProgressEpisodes: episodeRow.read<int>('in_progress'),
        unwatchedEpisodes: episodeRow.read<int>('unwatched'),
        timeWatchedMs: timeWatchedMs,
        runtimeOfPlayedMs: runtimeOfPlayedMs,
        categoriesCount: categoriesCount,
        homeTabsCount: homeTabsCount,
        animePerCategory: [
          for (final row in categoryRows)
            CategoryAnimeCount(
              name: row.read<String>('name'),
              animeCount: row.read<int>('n'),
            ),
        ],
        topAnime: [
          for (final row in topRows)
            TopAnimeWatched(
              title: row.read<String>('title'),
              watchedCount: row.read<int>('watched'),
            ),
        ],
        databaseSizeBytes: storage.databaseSizeBytes,
        thumbnailCount: storage.thumbnailCount,
        thumbnailSizeBytes: storage.thumbnailSizeBytes,
      );
    });
  }

  Future<int> _count(String sql) async {
    final row = await _db.customSelect(sql).getSingle();
    return row.read<int>('value');
  }

  ({int databaseSizeBytes, int thumbnailCount, int thumbnailSizeBytes})
  _readStorageSizes() {
    var databaseSizeBytes = 0;
    try {
      final databaseFile = File(_storagePaths.databaseFilePath);
      if (databaseFile.existsSync()) {
        databaseSizeBytes = databaseFile.lengthSync();
      }
    } on FileSystemException {
      databaseSizeBytes = 0;
    }

    var thumbnailCount = 0;
    var thumbnailSizeBytes = 0;
    try {
      final directory = Directory(_storagePaths.thumbnailsDirectory);
      if (directory.existsSync()) {
        for (final entity in directory.listSync()) {
          if (entity is File) {
            thumbnailCount++;
            thumbnailSizeBytes += entity.lengthSync();
          }
        }
      }
    } on FileSystemException {
      // Unreadable thumbnail folders simply report what was counted so far.
    }
    return (
      databaseSizeBytes: databaseSizeBytes,
      thumbnailCount: thumbnailCount,
      thumbnailSizeBytes: thumbnailSizeBytes,
    );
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
}

final statsRepositoryProvider = Provider<StatsRepository>((ref) {
  return StatsRepository(
    ref.watch(databaseProvider),
    ref.watch(storagePathsProvider),
  );
});

/// Loaded statistics for the Statistics page. Invalidate to recompute.
final statisticsProvider = FutureProvider<LibraryStatistics>((ref) {
  return ref.watch(statsRepositoryProvider).loadStatistics();
});

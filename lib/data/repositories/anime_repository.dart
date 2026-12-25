import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/storage_paths.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import '../db/tables.dart';
import 'repository_exceptions.dart';

/// One anime record together with the IDs of its linked categories.
class AnimeLibraryEntry {
  AnimeLibraryEntry({required this.anime, required Set<int> categoryIds})
    : categoryIds = Set<int>.unmodifiable(categoryIds);

  final AnimeRecord anime;
  final Set<int> categoryIds;
}

/// Outcome of a bulk favourite update.
class AnimeBulkFavoriteResult {
  const AnimeBulkFavoriteResult({
    required this.changedCount,
    required this.unchangedCount,
    required this.missingCount,
  });

  /// Records whose favourite flag differed and were updated.
  final int changedCount;

  /// Existing records already in the requested favourite state.
  final int unchangedCount;

  /// Requested IDs that no longer exist and were skipped.
  final int missingCount;
}

class AnimeRepository {
  AnimeRepository(this._db);

  final AppDatabase _db;

  Future<AnimeRecord> insertAnime({
    required String title,
    required String folderPath,
    String? thumbnailPath,
    String? description,
    int? episodeCurrent,
    int? episodeTotal,
    String watchStatus = WatchStatusValues.none,
    bool isFavorite = false,
    int? videoCount,
    DateTime? lastScannedAt,
  }) async {
    final normalizedTitle = _validateTitle(title);
    final normalizedFolderPath = _validateFolderPath(folderPath);
    final normalizedThumbnailPath = _validateThumbnailPath(thumbnailPath);
    _validateWatchStatus(watchStatus);

    final now = DateTime.now().toUtc();
    return _guard('Could not save the anime record.', () async {
      return _db.transaction(() async {
        final id = await _db
            .into(_db.animeTable)
            .insert(
              AnimeTableCompanion.insert(
                title: normalizedTitle,
                folderPath: normalizedFolderPath,
                thumbnailPath: Value(normalizedThumbnailPath),
                description: Value(description),
                episodeCurrent: Value(episodeCurrent),
                episodeTotal: Value(episodeTotal),
                watchStatus: Value(watchStatus),
                isFavorite: Value(isFavorite),
                videoCount: Value(videoCount),
                lastScannedAt: Value(lastScannedAt),
                createdAt: now,
                updatedAt: now,
              ),
            );
        final inserted = await _findById(id);
        if (inserted == null) {
          throw const PersistenceException('Could not save the anime record.');
        }
        await _syncDefaultCollectionMembership(id, isFavorite: isFavorite);
        return inserted;
      });
    });
  }

  Future<AnimeRecord?> getAnimeById(int animeId) {
    return _guard('Could not load the anime record.', () => _findById(animeId));
  }

  Future<List<AnimeRecord>> getAllAnime() {
    return _guard('Could not load anime records.', () {
      final query = _db.select(_db.animeTable)
        ..orderBy([(table) => OrderingTerm.asc(table.id)]);
      return query.get();
    });
  }

  Stream<List<AnimeRecord>> watchAllAnime() {
    final query = _db.select(_db.animeTable)
      ..orderBy([(table) => OrderingTerm.asc(table.id)]);
    return _guardStream(query.watch());
  }

  /// Streams anime records with their category IDs in a single joined query.
  Stream<List<AnimeLibraryEntry>> watchLibraryEntries() {
    final query =
        _db.select(_db.animeTable).join([
          leftOuterJoin(
            _db.animeCategoryTable,
            _db.animeCategoryTable.animeId.equalsExp(_db.animeTable.id),
          ),
        ])..orderBy([
          OrderingTerm.asc(_db.animeTable.id),
          OrderingTerm.asc(_db.animeCategoryTable.categoryId),
        ]);

    return _guardStream(query.watch().map(_groupLibraryRows));
  }

  /// Converts unexpected stream errors into [PersistenceException].
  Stream<T> _guardStream<T>(Stream<T> source) {
    return source.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (error is RepositoryException) {
            sink.addError(error, stackTrace);
          } else {
            sink.addError(
              PersistenceException(
                'Could not load anime records.',
                cause: error,
              ),
              stackTrace,
            );
          }
        },
      ),
    );
  }

  List<AnimeLibraryEntry> _groupLibraryRows(List<TypedResult> rows) {
    final grouped = <int, AnimeLibraryEntry>{};
    for (final row in rows) {
      final anime = row.readTable(_db.animeTable);
      final categoryId = row
          .readTableOrNull(_db.animeCategoryTable)
          ?.categoryId;
      final existing = grouped[anime.id];
      final categoryIds = <int>{...?existing?.categoryIds};
      if (categoryId != null) {
        categoryIds.add(categoryId);
      }
      grouped[anime.id] = AnimeLibraryEntry(
        anime: anime,
        categoryIds: categoryIds,
      );
    }
    return grouped.values.toList(growable: false);
  }

  /// Finds an existing anime whose normalized folder path matches
  /// [folderPath] case-insensitively.
  Future<AnimeRecord?> findAnimeByFolderPath(
    String folderPath, {
    int? excludingAnimeId,
  }) {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty || !p.isAbsolute(trimmed)) {
      return Future.value(null);
    }
    final normalizedLower = p.normalize(trimmed).toLowerCase();
    return _guard('Could not check for duplicate anime folders.', () {
      final query = _db.select(_db.animeTable)
        ..where((table) {
          var predicate = table.folderPath.lower().equals(normalizedLower);
          if (excludingAnimeId != null) {
            predicate = predicate & table.id.isNotValue(excludingAnimeId);
          }
          return predicate;
        });
      return query.getSingleOrNull();
    });
  }

  /// Inserts an anime row, copies an optional poster through [posterWriter],
  /// runs an optional [seasonPosterWriter] (e.g. to upsert season posters) and
  /// replaces its category links in one transaction.
  ///
  /// Scanner fields remain `NULL` because video scanning is deferred.
  Future<AnimeRecord> createAnimeWithCategories({
    required String title,
    required String folderPath,
    String? description,
    int? episodeCurrent,
    int? episodeTotal,
    String watchStatus = WatchStatusValues.none,
    bool isFavorite = false,
    Iterable<int> categoryIds = const <int>[],
    Future<String> Function(int animeId)? posterWriter,
    Future<void> Function(int animeId)? seasonPosterWriter,
  }) async {
    final normalizedTitle = _validateTitle(title);
    final normalizedFolderPath = _validateFolderPath(folderPath);
    _validateWatchStatus(watchStatus);
    _validateEpisodeCount(episodeCurrent, 'Current episode');
    _validateEpisodeCount(episodeTotal, 'Total episodes');
    final uniqueCategoryIds = categoryIds.toSet().toList()..sort();

    return _guard('Could not save the anime record.', () {
      return _db.transaction(() async {
        await _validateCategoriesExist(uniqueCategoryIds);
        final now = DateTime.now().toUtc();
        final id = await _db
            .into(_db.animeTable)
            .insert(
              AnimeTableCompanion.insert(
                title: normalizedTitle,
                folderPath: normalizedFolderPath,
                thumbnailPath: const Value(null),
                description: Value(description),
                episodeCurrent: Value(episodeCurrent),
                episodeTotal: Value(episodeTotal),
                watchStatus: Value(watchStatus),
                isFavorite: Value(isFavorite),
                videoCount: const Value(null),
                lastScannedAt: const Value(null),
                createdAt: now,
                updatedAt: now,
              ),
            );

        if (posterWriter != null) {
          final stored = await posterWriter(id);
          final normalizedPoster = _validateThumbnailPath(stored);
          if (normalizedPoster == null) {
            throw const ValidationException('Poster path cannot be empty.');
          }
          await (_db.update(
            _db.animeTable,
          )..where((table) => table.id.equals(id))).write(
            AnimeTableCompanion(thumbnailPath: Value(normalizedPoster)),
          );
        }

        if (seasonPosterWriter != null) {
          await seasonPosterWriter(id);
        }

        await _replaceCategoryLinks(id, uniqueCategoryIds);
        await _syncDefaultCollectionMembership(id, isFavorite: isFavorite);
        final saved = await _findById(id);
        if (saved == null) {
          throw const PersistenceException('Could not save the anime record.');
        }
        return saved;
      });
    });
  }

  /// Updates an anime row, optionally writes/removes its poster through
  /// [posterWriter]/[removePoster], runs an optional [seasonPosterWriter]
  /// inside the same transaction, and replaces its category links while
  /// preserving `created_at`.
  ///
  /// Cached scanner fields (`video_count`/`last_scanned_at`) are preserved
  /// while the stored folder path is unchanged and cleared in the same
  /// transaction when the path actually changes, because any previous scan
  /// result belongs to the old folder.
  Future<AnimeRecord> updateAnimeWithCategories({
    required int animeId,
    required String title,
    required String folderPath,
    String? description,
    int? episodeCurrent,
    int? episodeTotal,
    String watchStatus = WatchStatusValues.none,
    bool isFavorite = false,
    Iterable<int> categoryIds = const <int>[],
    Future<String> Function(int animeId)? posterWriter,
    bool removePoster = false,
    Future<void> Function(int animeId)? seasonPosterWriter,
  }) async {
    if (posterWriter != null && removePoster) {
      throw const ValidationException(
        'Cannot replace and remove the poster at the same time.',
      );
    }
    final normalizedTitle = _validateTitle(title);
    final normalizedFolderPath = _validateFolderPath(folderPath);
    _validateWatchStatus(watchStatus);
    _validateEpisodeCount(episodeCurrent, 'Current episode');
    _validateEpisodeCount(episodeTotal, 'Total episodes');
    final uniqueCategoryIds = categoryIds.toSet().toList()..sort();

    return _guard('Could not update the anime record.', () {
      return _db.transaction(() async {
        final existing = await _findById(animeId);
        if (existing == null) {
          throw AnimeNotFoundException(animeId);
        }
        await _validateCategoriesExist(uniqueCategoryIds);

        var thumbnailPath = const Value<String?>.absent();
        if (removePoster) {
          thumbnailPath = const Value<String?>(null);
        } else if (posterWriter != null) {
          final stored = await posterWriter(animeId);
          final normalizedPoster = _validateThumbnailPath(stored);
          if (normalizedPoster == null) {
            throw const ValidationException('Poster path cannot be empty.');
          }
          thumbnailPath = Value<String?>(normalizedPoster);
        }

        final folderChanged = normalizedFolderPath != existing.folderPath;
        final companion = AnimeTableCompanion(
          title: Value(normalizedTitle),
          folderPath: Value(normalizedFolderPath),
          description: Value(description),
          episodeCurrent: Value(episodeCurrent),
          episodeTotal: Value(episodeTotal),
          watchStatus: Value(watchStatus),
          isFavorite: Value(isFavorite),
          thumbnailPath: thumbnailPath,
          videoCount: folderChanged
              ? const Value<int?>(null)
              : const Value<int?>.absent(),
          lastScannedAt: folderChanged
              ? const Value<DateTime?>(null)
              : const Value<DateTime?>.absent(),
          updatedAt: Value(DateTime.now().toUtc()),
        );
        final updated = await (_db.update(
          _db.animeTable,
        )..where((table) => table.id.equals(animeId))).write(companion);
        if (updated == 0) {
          throw AnimeNotFoundException(animeId);
        }
        if (seasonPosterWriter != null) {
          await seasonPosterWriter(animeId);
        }
        await _replaceCategoryLinks(animeId, uniqueCategoryIds);
        await _syncDefaultCollectionMembership(animeId, isFavorite: isFavorite);
        final saved = await _findById(animeId);
        if (saved == null) {
          throw AnimeNotFoundException(animeId);
        }
        return saved;
      });
    });
  }

  Future<AnimeRecord> updateAnime(AnimeRecord anime) async {
    final normalizedTitle = _validateTitle(anime.title);
    final normalizedFolderPath = _validateFolderPath(anime.folderPath);
    final normalizedThumbnailPath = _validateThumbnailPath(anime.thumbnailPath);
    _validateWatchStatus(anime.watchStatus);

    final updatedRecord = anime.copyWith(
      title: normalizedTitle,
      folderPath: normalizedFolderPath,
      thumbnailPath: Value(normalizedThumbnailPath),
      updatedAt: DateTime.now().toUtc(),
    );

    return _guard('Could not update the anime record.', () async {
      return _db.transaction(() async {
        final companion = updatedRecord
            .toCompanion(false)
            .copyWith(id: const Value.absent());
        final updated = await (_db.update(
          _db.animeTable,
        )..where((table) => table.id.equals(anime.id))).write(companion);
        if (updated == 0) {
          throw AnimeNotFoundException(anime.id);
        }
        await _syncDefaultCollectionMembership(
          anime.id,
          isFavorite: updatedRecord.isFavorite,
        );
        final saved = await _findById(anime.id);
        if (saved == null) {
          throw AnimeNotFoundException(anime.id);
        }
        return saved;
      });
    });
  }

  Future<void> deleteAnime(int animeId) {
    return _guard(
      'Could not delete the anime record.',
      () => _db.transaction(() async {
        final deleted = await (_db.delete(
          _db.animeTable,
        )..where((table) => table.id.equals(animeId))).go();
        if (deleted == 0) {
          throw AnimeNotFoundException(animeId);
        }
      }),
    );
  }

  /// Persists a completed scan result only while the stored folder path still
  /// matches [expectedFolderPath] exactly (after normalization).
  ///
  /// [expectedFolderPath] is the normalized `folder_path` captured from the
  /// saved record when the scan started, so the comparison is an exact path
  /// equality check and never relies on SQLite's Unicode-unaware `lower()`.
  /// `updated_at` is deliberately left untouched because a background scan is
  /// not a user edit. Returns `true` when the row was updated, or `false` when
  /// the anime was deleted or its folder changed (a stale result that must be
  /// discarded without error).
  Future<bool> updateAnimeScanResult({
    required int animeId,
    required String expectedFolderPath,
    required int videoCount,
    required DateTime scannedAt,
  }) {
    if (videoCount < 0) {
      throw const ValidationException('Video count cannot be negative.');
    }
    final normalizedExpectedPath = _validateFolderPath(expectedFolderPath);
    final scannedAtUtc = scannedAt.toUtc();
    return _guard('Could not save the scan result.', () async {
      final updated =
          await (_db.update(_db.animeTable)..where(
                (table) =>
                    table.id.equals(animeId) &
                    table.folderPath.equals(normalizedExpectedPath),
              ))
              .write(
                AnimeTableCompanion(
                  videoCount: Value(videoCount),
                  lastScannedAt: Value(scannedAtUtc),
                ),
              );
      return updated > 0;
    });
  }

  /// Updates only the stored folder path for [animeId], clears cached scan
  /// metadata (`video_count`/`last_scanned_at`) and bumps `updated_at` in one
  /// transaction.
  ///
  /// Every other field, the managed poster reference, and category links are
  /// preserved; nothing on disk is touched.
  Future<AnimeRecord> updateAnimeFolderPath({
    required int animeId,
    required String folderPath,
  }) async {
    final normalizedFolderPath = _validateFolderPath(folderPath);
    return _guard('Could not re-link the anime folder.', () {
      return _db.transaction(() async {
        final existing = await _findById(animeId);
        if (existing == null) {
          throw AnimeNotFoundException(animeId);
        }
        await (_db.update(
          _db.animeTable,
        )..where((table) => table.id.equals(animeId))).write(
          AnimeTableCompanion(
            folderPath: Value(normalizedFolderPath),
            videoCount: const Value<int?>(null),
            lastScannedAt: const Value<DateTime?>(null),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        final saved = await _findById(animeId);
        if (saved == null) {
          throw AnimeNotFoundException(animeId);
        }
        return saved;
      });
    });
  }

  /// Toggles only the favourite flag for [animeId] and bumps `updated_at`.
  Future<AnimeRecord> setAnimeFavorite({
    required int animeId,
    required bool isFavorite,
  }) async {
    return _guard('Could not update the anime record.', () {
      return _db.transaction(() async {
        final existing = await _findById(animeId);
        if (existing == null) {
          throw AnimeNotFoundException(animeId);
        }
        await (_db.update(
          _db.animeTable,
        )..where((table) => table.id.equals(animeId))).write(
          AnimeTableCompanion(
            isFavorite: Value(isFavorite),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        await _syncDefaultCollectionMembership(animeId, isFavorite: isFavorite);
        final saved = await _findById(animeId);
        if (saved == null) {
          throw AnimeNotFoundException(animeId);
        }
        return saved;
      });
    });
  }

  /// Sets the favourite flag for multiple anime in one transaction.
  ///
  /// IDs are deduplicated and sorted; missing IDs are skipped and counted.
  /// Only records whose flag actually changes are written with a common
  /// `updatedAt`. Default Home collection membership is synchronized for all
  /// existing targeted records while custom collection links are untouched.
  Future<AnimeBulkFavoriteResult> setAnimeFavorites({
    required Iterable<int> animeIds,
    required bool isFavorite,
  }) async {
    final uniqueIds = animeIds.toSet().toList()..sort();
    if (uniqueIds.isEmpty) {
      return const AnimeBulkFavoriteResult(
        changedCount: 0,
        unchangedCount: 0,
        missingCount: 0,
      );
    }
    return _guard('Could not update the anime records.', () {
      return _db.transaction(() async {
        final existingRows = await (_db.select(
          _db.animeTable,
        )..where((table) => table.id.isIn(uniqueIds))).get();
        final missingCount = uniqueIds.length - existingRows.length;
        final changedRows = existingRows
            .where((row) => row.isFavorite != isFavorite)
            .toList(growable: false);
        final unchangedCount = existingRows.length - changedRows.length;
        if (changedRows.isNotEmpty) {
          final changedIds = [for (final row in changedRows) row.id];
          await (_db.update(
            _db.animeTable,
          )..where((table) => table.id.isIn(changedIds))).write(
            AnimeTableCompanion(
              isFavorite: Value(isFavorite),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
        }
        await _syncDefaultCollectionMemberships(
          [for (final row in existingRows) row.id],
          isFavorite: isFavorite,
        );
        return AnimeBulkFavoriteResult(
          changedCount: changedRows.length,
          unchangedCount: unchangedCount,
          missingCount: missingCount,
        );
      });
    });
  }

  Future<void> setCategoriesForAnime(
    int animeId,
    Iterable<int> categoryIds,
  ) async {
    final uniqueIds = categoryIds.toSet().toList()..sort();
    return _guard(
      'Could not update anime categories.',
      () => _db.transaction(() async {
        final anime = await _findById(animeId);
        if (anime == null) {
          throw AnimeNotFoundException(animeId);
        }

        await _validateCategoriesExist(uniqueIds);
        await _replaceCategoryLinks(animeId, uniqueIds);
      }),
    );
  }

  Future<List<Category>> getCategoriesForAnime(int animeId) {
    return _guard('Could not load anime categories.', () async {
      final anime = await _findById(animeId);
      if (anime == null) {
        throw AnimeNotFoundException(animeId);
      }

      final query =
          _db.select(_db.categoryTable).join([
              innerJoin(
                _db.animeCategoryTable,
                _db.animeCategoryTable.categoryId.equalsExp(
                  _db.categoryTable.id,
                ),
              ),
            ])
            ..where(_db.animeCategoryTable.animeId.equals(animeId))
            ..orderBy([
              OrderingTerm.asc(_db.categoryTable.sortOrder),
              OrderingTerm.asc(_db.categoryTable.id),
            ]);
      final rows = await query.get();
      return [for (final row in rows) row.readTable(_db.categoryTable)];
    });
  }

  Future<AnimeRecord?> _findById(int animeId) {
    return (_db.select(
      _db.animeTable,
    )..where((table) => table.id.equals(animeId))).getSingleOrNull();
  }

  /// Keeps the built-in Default Home collection membership aligned with the
  /// favourite flag inside the caller's transaction.
  Future<void> _syncDefaultCollectionMembership(
    int animeId, {
    required bool isFavorite,
  }) {
    return _syncDefaultCollectionMemberships(
      [animeId],
      isFavorite: isFavorite,
    );
  }

  /// Synchronizes Default Home collection membership for [animeIds] inside
  /// the caller's transaction, resolving or creating the Default tab once.
  Future<void> _syncDefaultCollectionMemberships(
    Iterable<int> animeIds, {
    required bool isFavorite,
  }) async {
    final ids = animeIds.toSet().toList(growable: false);
    if (ids.isEmpty) {
      return;
    }
    final defaultTab = await _resolveDefaultCollectionTab(
      allowCreate: isFavorite,
    );
    if (defaultTab == null) {
      return;
    }
    if (isFavorite) {
      await _db.batch((batch) {
        batch.insertAll(
          _db.animeHomeTabTable,
          [
            for (final animeId in ids)
              AnimeHomeTabTableCompanion.insert(
                animeId: animeId,
                homeTabId: defaultTab.id,
              ),
          ],
          mode: InsertMode.insertOrIgnore,
        );
      });
    } else {
      await (_db.delete(_db.animeHomeTabTable)..where(
            (table) =>
                table.animeId.isIn(ids) &
                table.homeTabId.equals(defaultTab.id),
          ))
          .go();
    }
  }

  /// Finds the marked Default tab, optionally promoting a tab named "Default"
  /// or creating one when favouriting.
  Future<HomeTab?> _resolveDefaultCollectionTab({
    required bool allowCreate,
  }) async {
    final marked =
        await (_db.select(_db.homeTabTable)
              ..where((table) => table.isDefault.equals(true))
              ..orderBy([(table) => OrderingTerm.asc(table.id)])
              ..limit(1))
            .getSingleOrNull();
    if (marked != null) {
      return marked;
    }
    if (!allowCreate) {
      return null;
    }
    final named =
        await (_db.select(_db.homeTabTable)
              ..where((table) => table.name.lower().equals('default')))
            .getSingleOrNull();
    if (named != null) {
      await (_db.update(_db.homeTabTable)
            ..where((table) => table.id.equals(named.id)))
          .write(const HomeTabTableCompanion(isDefault: Value(true)));
      return named.copyWith(isDefault: true);
    }
    final id = await _db
        .into(_db.homeTabTable)
        .insert(
          HomeTabTableCompanion.insert(
            name: 'Default',
            sortOrder: const Value(0),
            isDefault: const Value(true),
          ),
        );
    return (_db.select(
      _db.homeTabTable,
    )..where((table) => table.id.equals(id))).getSingle();
  }

  Future<void> _validateCategoriesExist(List<int> uniqueCategoryIds) async {
    if (uniqueCategoryIds.isEmpty) {
      return;
    }
    final existingCategories = await (_db.select(
      _db.categoryTable,
    )..where((table) => table.id.isIn(uniqueCategoryIds))).get();
    if (existingCategories.length != uniqueCategoryIds.length) {
      final existingIds = existingCategories
          .map((category) => category.id)
          .toSet();
      final missingId = uniqueCategoryIds.firstWhere(
        (categoryId) => !existingIds.contains(categoryId),
      );
      throw CategoryNotFoundException(missingId);
    }
  }

  Future<void> _replaceCategoryLinks(
    int animeId,
    List<int> uniqueCategoryIds,
  ) async {
    await (_db.delete(
      _db.animeCategoryTable,
    )..where((table) => table.animeId.equals(animeId))).go();

    if (uniqueCategoryIds.isNotEmpty) {
      await _db.batch((batch) {
        batch.insertAll(_db.animeCategoryTable, [
          for (final categoryId in uniqueCategoryIds)
            AnimeCategoryTableCompanion.insert(
              animeId: animeId,
              categoryId: categoryId,
            ),
        ]);
      });
    }
  }

  void _validateEpisodeCount(int? value, String label) {
    if (value != null && value < 0) {
      throw ValidationException('$label cannot be negative.');
    }
  }

  String _validateTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Anime title cannot be empty.');
    }
    return trimmed;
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

  String? _validateThumbnailPath(String? thumbnailPath) {
    if (thumbnailPath == null) {
      return null;
    }
    final trimmed = thumbnailPath.trim();
    try {
      return StoragePaths.normalizeStoredThumbnailPath(trimmed);
    } on StorageException {
      throw const ValidationException(
        'Thumbnail path must be relative to userdata/ and inside the '
        'thumbnails folder.',
      );
    }
  }

  void _validateWatchStatus(String watchStatus) {
    if (!WatchStatusValues.all.contains(watchStatus)) {
      throw const ValidationException('Invalid watch status.');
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
}

final animeRepositoryProvider = Provider<AnimeRepository>((ref) {
  return AnimeRepository(ref.watch(databaseProvider));
});

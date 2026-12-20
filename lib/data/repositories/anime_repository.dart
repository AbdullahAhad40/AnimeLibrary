import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/storage_paths.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import '../db/tables.dart';
import 'repository_exceptions.dart';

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
      return inserted;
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

        if (uniqueIds.isNotEmpty) {
          final existingCategories = await (_db.select(
            _db.categoryTable,
          )..where((table) => table.id.isIn(uniqueIds))).get();
          if (existingCategories.length != uniqueIds.length) {
            final existingIds = existingCategories
                .map((category) => category.id)
                .toSet();
            final missingId = uniqueIds.firstWhere(
              (categoryId) => !existingIds.contains(categoryId),
            );
            throw CategoryNotFoundException(missingId);
          }
        }

        await (_db.delete(
          _db.animeCategoryTable,
        )..where((table) => table.animeId.equals(animeId))).go();

        if (uniqueIds.isNotEmpty) {
          await _db.batch((batch) {
            batch.insertAll(_db.animeCategoryTable, [
              for (final categoryId in uniqueIds)
                AnimeCategoryTableCompanion.insert(
                  animeId: animeId,
                  categoryId: categoryId,
                ),
            ]);
          });
        }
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

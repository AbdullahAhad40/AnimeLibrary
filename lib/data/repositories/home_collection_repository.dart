import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import '../db/database_provider.dart';
import 'repository_exceptions.dart';

/// Persistence for Home collections (`home_tab`) and their membership links
/// (`anime_home_tab`).
///
/// The built-in Default collection is marked with `is_default = 1`, so it can
/// be renamed without losing its identity and can never be deleted. Favourite
/// state stays in `anime.is_favorite`; membership of the Default collection is
/// kept in sync transactionally by [AnimeRepository].
class HomeCollectionRepository {
  HomeCollectionRepository(this._db);

  final AppDatabase _db;

  static const int maxNameLength = 40;

  /// Returns the Default collection, creating it when no row is marked yet.
  Future<HomeTab> ensureDefaultCollection() {
    return _guard(
      'Could not prepare the Default collection.',
      () => _db.transaction(_ensureDefaultTab),
    );
  }

  Stream<List<HomeTab>> watchCollections() async* {
    final query = _db.select(_db.homeTabTable)
      ..orderBy([
        (table) => OrderingTerm.desc(table.isDefault),
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.id),
      ]);
    try {
      yield* query.watch();
    } on RepositoryException {
      rethrow;
    } catch (error) {
      throw PersistenceException(
        'Could not load Home collections.',
        cause: error,
      );
    }
  }

  Future<List<HomeTab>> getCollections() {
    return _guard('Could not load Home collections.', () async {
      final query = _db.select(_db.homeTabTable)
        ..orderBy([
          (table) => OrderingTerm.desc(table.isDefault),
          (table) => OrderingTerm.asc(table.sortOrder),
          (table) => OrderingTerm.asc(table.id),
        ]);
      return query.get();
    });
  }

  /// Streams every collection membership grouped by anime id.
  Stream<Map<int, Set<int>>> watchMemberships() {
    final query = _db.select(_db.animeHomeTabTable)
      ..orderBy([
        (table) => OrderingTerm.asc(table.animeId),
        (table) => OrderingTerm.asc(table.homeTabId),
      ]);
    return _guardStream(query.watch().map(_groupMemberships));
  }

  /// One-shot version of [watchMemberships], used by services and tests.
  Future<Map<int, Set<int>>> getMemberships() {
    return _guard('Could not load Home collections.', () async {
      final rows = await _db.select(_db.animeHomeTabTable).get();
      return _groupMemberships(rows);
    });
  }

  Map<int, Set<int>> _groupMemberships(List<AnimeHomeTabLink> rows) {
    final grouped = <int, Set<int>>{};
    for (final row in rows) {
      grouped.putIfAbsent(row.animeId, () => <int>{}).add(row.homeTabId);
    }
    return {
      for (final entry in grouped.entries)
        entry.key: Set<int>.unmodifiable(entry.value),
    };
  }

  Future<HomeTab> createCollection(String name) async {
    final trimmedName = _validateName(name);
    return _guard('Could not create the collection.', () async {
      return _db.transaction(() async {
        final duplicate = await (_db.select(
          _db.homeTabTable,
        )..where((table) => table.name.equals(trimmedName))).getSingleOrNull();
        if (duplicate != null) {
          throw DuplicateHomeCollectionNameException(trimmedName);
        }
        final maxOrderRow = await _db
            .customSelect(
              'SELECT COALESCE(MAX(sort_order), 0) AS max_order FROM home_tab',
            )
            .getSingle();
        final nextSortOrder = maxOrderRow.read<int>('max_order') + 1;
        final id = await _db
            .into(_db.homeTabTable)
            .insert(
              HomeTabTableCompanion.insert(
                name: trimmedName,
                sortOrder: Value(nextSortOrder),
              ),
            );
        final inserted = await _findById(id);
        if (inserted == null) {
          throw const PersistenceException('Could not create the collection.');
        }
        return inserted;
      });
    });
  }

  /// Renames a collection. The Default collection may be renamed too; its
  /// identity is the `is_default` flag, not its name.
  Future<HomeTab> renameCollection(int collectionId, String newName) async {
    final trimmedName = _validateName(newName);
    return _guard('Could not rename the collection.', () async {
      return _db.transaction(() async {
        final existing = await _findById(collectionId);
        if (existing == null) {
          throw HomeCollectionNotFoundException(collectionId);
        }
        final duplicate =
            await (_db.select(_db.homeTabTable)..where(
                  (table) =>
                      table.name.equals(trimmedName) &
                      table.id.isNotValue(collectionId),
                ))
                .getSingleOrNull();
        if (duplicate != null) {
          throw DuplicateHomeCollectionNameException(trimmedName);
        }
        if (existing.name == trimmedName) {
          return existing;
        }
        await (_db.update(_db.homeTabTable)
              ..where((table) => table.id.equals(collectionId)))
            .write(HomeTabTableCompanion(name: Value(trimmedName)));
        final updated = await _findById(collectionId);
        if (updated == null) {
          throw HomeCollectionNotFoundException(collectionId);
        }
        return updated;
      });
    });
  }

  /// Deletes a custom collection and its membership links. Anime records and
  /// other collections are untouched. The Default collection cannot be deleted.
  Future<void> deleteCollection(int collectionId) {
    return _guard('Could not delete the collection.', () async {
      return _db.transaction(() async {
        final existing = await _findById(collectionId);
        if (existing == null) {
          throw HomeCollectionNotFoundException(collectionId);
        }
        if (existing.isDefault) {
          throw const ValidationException(
            'The Default collection cannot be deleted.',
          );
        }
        await (_db.delete(
          _db.homeTabTable,
        )..where((table) => table.id.equals(collectionId))).go();
      });
    });
  }

  /// Moves a custom collection one place left or right among custom
  /// collections. The Default collection always stays first and cannot move.
  Future<void> moveCollection(int collectionId, {required bool moveLeft}) {
    return _guard('Could not reorder collections.', () async {
      return _db.transaction(() async {
        final collections =
            await (_db.select(_db.homeTabTable)..orderBy([
                  (table) => OrderingTerm.desc(table.isDefault),
                  (table) => OrderingTerm.asc(table.sortOrder),
                  (table) => OrderingTerm.asc(table.id),
                ]))
                .get();
        final current = collections
            .where((c) => c.id == collectionId)
            .firstOrNull;
        if (current == null) {
          throw HomeCollectionNotFoundException(collectionId);
        }
        if (current.isDefault) {
          throw const ValidationException(
            'The Default collection always stays first.',
          );
        }
        final custom = collections.where((c) => !c.isDefault).toList();
        final index = custom.indexWhere((c) => c.id == collectionId);
        final targetIndex = moveLeft ? index - 1 : index + 1;
        if (index < 0 || targetIndex < 0 || targetIndex >= custom.length) {
          return;
        }
        final reordered = List<HomeTab>.of(custom);
        final moved = reordered.removeAt(index);
        reordered.insert(targetIndex, moved);
        await _db.batch((batch) {
          for (var i = 0; i < reordered.length; i++) {
            batch.update(
              _db.homeTabTable,
              HomeTabTableCompanion(sortOrder: Value(i + 1)),
              where: (table) => table.id.equals(reordered[i].id),
            );
          }
        });
      });
    });
  }

  /// Adds and/or removes memberships for [animeIds] in one transaction.
  ///
  /// Only custom collections are assignable; the Default collection follows
  /// the favourite flag. Inserting ignores duplicates, and unchecking a
  /// collection removes only that membership.
  Future<void> applyCollectionChanges({
    required Iterable<int> animeIds,
    Iterable<int> addCollectionIds = const <int>[],
    Iterable<int> removeCollectionIds = const <int>[],
  }) {
    final ids = animeIds.toSet().toList()..sort();
    final addIds = addCollectionIds.toSet().toList()..sort();
    final removeIds = removeCollectionIds.toSet().toList()..sort();
    return _guard('Could not update collections.', () async {
      if (ids.isEmpty) {
        return;
      }
      final overlap = addIds.toSet().intersection(removeIds.toSet());
      if (overlap.isNotEmpty) {
        throw const ValidationException(
          'A collection cannot be added and removed at the same time.',
        );
      }
      await _db.transaction(() async {
        await _validateAnimeExist(ids);
        final collectionIds = <int>{...addIds, ...removeIds}.toList()..sort();
        await _validateCustomCollectionsExist(collectionIds);

        if (removeIds.isNotEmpty) {
          await (_db.delete(_db.animeHomeTabTable)..where(
                (table) =>
                    table.animeId.isIn(ids) & table.homeTabId.isIn(removeIds),
              ))
              .go();
        }
        if (addIds.isNotEmpty) {
          await _db.batch((batch) {
            for (final animeId in ids) {
              for (final collectionId in addIds) {
                batch.insert(
                  _db.animeHomeTabTable,
                  AnimeHomeTabTableCompanion.insert(
                    animeId: animeId,
                    homeTabId: collectionId,
                  ),
                  mode: InsertMode.insertOrIgnore,
                );
              }
            }
          });
        }
      });
    });
  }

  /// Sets membership of one custom collection for [animeIds].
  Future<void> setCollectionMembership({
    required Iterable<int> animeIds,
    required int collectionId,
    required bool assigned,
  }) {
    return applyCollectionChanges(
      animeIds: animeIds,
      addCollectionIds: assigned ? [collectionId] : const <int>[],
      removeCollectionIds: assigned ? const <int>[] : [collectionId],
    );
  }

  /// Removes selected anime from Home without deleting their library records:
  /// clears the favourite flag and every collection membership (Default and
  /// custom) in one transaction. Posters, episodes, progress and files remain.
  Future<int> removeFromHomeMemberships(Iterable<int> animeIds) {
    final ids = animeIds.toSet().toList()..sort();
    return _guard('Could not remove anime from Home.', () async {
      if (ids.isEmpty) {
        return 0;
      }
      return _db.transaction(() async {
        final existingRows = await (_db.select(
          _db.animeTable,
        )..where((table) => table.id.isIn(ids))).get();
        if (existingRows.isEmpty) {
          return 0;
        }
        final existingIds = [for (final row in existingRows) row.id];
        final now = DateTime.now().toUtc();
        final updated =
            await (_db.update(
              _db.animeTable,
            )..where((table) => table.id.isIn(existingIds))).write(
              AnimeTableCompanion(
                isFavorite: const Value(false),
                updatedAt: Value(now),
              ),
            );
        await (_db.delete(
          _db.animeHomeTabTable,
        )..where((table) => table.animeId.isIn(existingIds))).go();
        return updated;
      });
    });
  }

  Future<HomeTab> _ensureDefaultTab() async {
    final marked =
        await (_db.select(_db.homeTabTable)
              ..where((table) => table.isDefault.equals(true))
              ..orderBy([(table) => OrderingTerm.asc(table.id)])
              ..limit(1))
            .getSingleOrNull();
    if (marked != null) {
      return marked;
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
    final inserted = await _findById(id);
    if (inserted == null) {
      throw const PersistenceException(
        'Could not prepare the Default collection.',
      );
    }
    return inserted;
  }

  Future<void> _validateCustomCollectionsExist(List<int> collectionIds) async {
    if (collectionIds.isEmpty) {
      return;
    }
    final rows = await (_db.select(
      _db.homeTabTable,
    )..where((table) => table.id.isIn(collectionIds))).get();
    if (rows.length != collectionIds.length) {
      final existingIds = {for (final row in rows) row.id};
      final missingId = collectionIds.firstWhere(
        (id) => !existingIds.contains(id),
      );
      throw HomeCollectionNotFoundException(missingId);
    }
    for (final row in rows) {
      if (row.isDefault) {
        throw const ValidationException(
          'The Default collection follows your favourites and cannot be '
          'assigned manually.',
        );
      }
    }
  }

  Future<void> _validateAnimeExist(List<int> animeIds) async {
    if (animeIds.isEmpty) {
      return;
    }
    final rows = await (_db.select(
      _db.animeTable,
    )..where((table) => table.id.isIn(animeIds))).get();
    if (rows.length != animeIds.length) {
      final existingIds = {for (final row in rows) row.id};
      final missingId = animeIds.firstWhere((id) => !existingIds.contains(id));
      throw AnimeNotFoundException(missingId);
    }
  }

  Future<HomeTab?> _findById(int collectionId) {
    return (_db.select(
      _db.homeTabTable,
    )..where((table) => table.id.equals(collectionId))).getSingleOrNull();
  }

  String _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Enter a collection name.');
    }
    if (trimmed.length > maxNameLength) {
      throw const ValidationException(
        'Collection names can be at most $maxNameLength characters.',
      );
    }
    return trimmed;
  }

  Stream<T> _guardStream<T>(Stream<T> source) {
    return source.transform(
      StreamTransformer<T, T>.fromHandlers(
        handleError: (error, stackTrace, sink) {
          if (error is RepositoryException) {
            sink.addError(error, stackTrace);
          } else {
            sink.addError(
              PersistenceException(
                'Could not load Home collections.',
                cause: error,
              ),
              stackTrace,
            );
          }
        },
      ),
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

final homeCollectionRepositoryProvider = Provider<HomeCollectionRepository>((
  ref,
) {
  return HomeCollectionRepository(ref.watch(databaseProvider));
});

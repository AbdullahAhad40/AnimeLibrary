import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../db/database.dart';
import '../db/database_provider.dart';
import 'repository_exceptions.dart';

class CategoryWithAnimeCount {
  const CategoryWithAnimeCount({
    required this.category,
    required this.animeCount,
  });

  final Category category;
  final int animeCount;
}

class CategoryRepository {
  CategoryRepository(this._db);

  final AppDatabase _db;

  Stream<List<Category>> watchCategories() async* {
    final query = _db.select(_db.categoryTable)
      ..orderBy([
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.id),
      ]);
    try {
      yield* query.watch();
    } on RepositoryException {
      rethrow;
    } catch (error) {
      throw PersistenceException('Could not load categories.', cause: error);
    }
  }

  Stream<List<CategoryWithAnimeCount>> watchCategoriesWithAnimeCounts() async* {
    final query = _db.customSelect(
      'SELECT c.id AS id, c.name AS name, c.sort_order AS sort_order, '
      'COUNT(ac.anime_id) AS anime_count '
      'FROM category c '
      'LEFT JOIN anime_category ac ON ac.category_id = c.id '
      'GROUP BY c.id, c.name, c.sort_order '
      'ORDER BY c.sort_order ASC, c.id ASC',
      readsFrom: {_db.categoryTable, _db.animeCategoryTable},
    );
    try {
      yield* query.watch().map(
        (rows) => [
          for (final row in rows)
            CategoryWithAnimeCount(
              category: Category(
                id: row.read<int>('id'),
                name: row.read<String>('name'),
                sortOrder: row.read<int>('sort_order'),
              ),
              animeCount: row.read<int>('anime_count'),
            ),
        ],
      );
    } on RepositoryException {
      rethrow;
    } catch (error) {
      throw PersistenceException('Could not load categories.', cause: error);
    }
  }

  Future<List<Category>> getCategories() {
    return _guard('Could not load categories.', _selectAllCategories);
  }

  Future<Category> createCategory(String name) async {
    final trimmedName = _validateName(name);
    return _guard(
      'Could not create the category.',
      () => _db.transaction(() async {
        final existing = await (_db.select(
          _db.categoryTable,
        )..where((table) => table.name.equals(trimmedName))).getSingleOrNull();
        if (existing != null) {
          throw DuplicateCategoryNameException(trimmedName);
        }

        final maxOrderRow = await _db
            .customSelect(
              'SELECT COALESCE(MAX(sort_order), -1) AS max_order FROM category',
            )
            .getSingle();
        final nextSortOrder = maxOrderRow.read<int>('max_order') + 1;

        final id = await _db
            .into(_db.categoryTable)
            .insert(
              CategoryTableCompanion.insert(
                name: trimmedName,
                sortOrder: Value(nextSortOrder),
              ),
            );
        final inserted = await _findById(id);
        if (inserted == null) {
          throw const PersistenceException('Could not create the category.');
        }
        return inserted;
      }),
      duplicateName: trimmedName,
    );
  }

  Future<Category> renameCategory(int categoryId, String newName) async {
    final trimmedName = _validateName(newName);
    return _guard(
      'Could not rename the category.',
      () => _db.transaction(() async {
        final category = await _findById(categoryId);
        if (category == null) {
          throw CategoryNotFoundException(categoryId);
        }

        final duplicate =
            await (_db.select(_db.categoryTable)..where(
                  (table) =>
                      table.name.equals(trimmedName) &
                      table.id.isNotValue(categoryId),
                ))
                .getSingleOrNull();
        if (duplicate != null) {
          throw DuplicateCategoryNameException(trimmedName);
        }

        if (category.name == trimmedName) {
          return category;
        }

        await (_db.update(_db.categoryTable)
              ..where((table) => table.id.equals(categoryId)))
            .write(CategoryTableCompanion(name: Value(trimmedName)));
        final updated = await _findById(categoryId);
        if (updated == null) {
          throw CategoryNotFoundException(categoryId);
        }
        return updated;
      }),
      duplicateName: trimmedName,
    );
  }

  Future<void> deleteCategory(int categoryId) {
    return _guard(
      'Could not delete the category.',
      () => _db.transaction(() async {
        final deleted = await (_db.delete(
          _db.categoryTable,
        )..where((table) => table.id.equals(categoryId))).go();
        if (deleted == 0) {
          throw CategoryNotFoundException(categoryId);
        }
      }),
    );
  }

  Future<int> countAnime(int categoryId) {
    return _guard('Could not count associated anime.', () async {
      final category = await _findById(categoryId);
      if (category == null) {
        throw CategoryNotFoundException(categoryId);
      }
      final row = await _db
          .customSelect(
            'SELECT COUNT(*) AS anime_count '
            'FROM anime_category WHERE category_id = ?',
            variables: [Variable<int>(categoryId)],
          )
          .getSingle();
      return row.read<int>('anime_count');
    });
  }

  Future<void> reorderCategories(List<int> orderedCategoryIds) async {
    final ids = List<int>.of(orderedCategoryIds);
    if (ids.toSet().length != ids.length) {
      throw const ValidationException(
        'Category order contains duplicate entries.',
      );
    }

    return _guard(
      'Could not reorder categories.',
      () => _db.transaction(() async {
        final existing = await _selectAllCategories();
        final existingIds = existing.map((category) => category.id).toSet();
        if (ids.length != existingIds.length ||
            !ids.every(existingIds.contains)) {
          throw const ValidationException(
            'Category order is out of date. Reload categories and try again.',
          );
        }

        for (var index = 0; index < ids.length; index++) {
          await (_db.update(_db.categoryTable)
                ..where((table) => table.id.equals(ids[index])))
              .write(CategoryTableCompanion(sortOrder: Value(index)));
        }
      }),
    );
  }

  Future<List<Category>> _selectAllCategories() {
    final query = _db.select(_db.categoryTable)
      ..orderBy([
        (table) => OrderingTerm.asc(table.sortOrder),
        (table) => OrderingTerm.asc(table.id),
      ]);
    return query.get();
  }

  Future<Category?> _findById(int categoryId) {
    return (_db.select(
      _db.categoryTable,
    )..where((table) => table.id.equals(categoryId))).getSingleOrNull();
  }

  String _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Category name cannot be empty.');
    }
    return trimmed;
  }

  Future<T> _guard<T>(
    String message,
    Future<T> Function() operation, {
    String? duplicateName,
  }) async {
    try {
      return await operation();
    } on RepositoryException {
      rethrow;
    } on SqliteException catch (error) {
      if (duplicateName != null && error.resultCode == 19) {
        throw DuplicateCategoryNameException(duplicateName);
      }
      throw PersistenceException(message, cause: error);
    } catch (error) {
      throw PersistenceException(message, cause: error);
    }
  }
}

final categoryRepositoryProvider = Provider<CategoryRepository>((ref) {
  return CategoryRepository(ref.watch(databaseProvider));
});

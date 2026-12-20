import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late CategoryRepository repository;
  late AnimeRepository animeRepository;

  setUp(() {
    db = createTestDatabase();
    repository = CategoryRepository(db);
    animeRepository = AnimeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  String animeFolder(String name) {
    return p.join(Directory.systemTemp.path, 'anime-library-tests', name);
  }

  test('lists categories in deterministic sort order', () async {
    final action = await repository.createCategory('Action');
    final drama = await repository.createCategory('Drama');
    final comedy = await repository.createCategory('Comedy');

    expect(action.sortOrder, 0);
    expect(drama.sortOrder, 1);
    expect(comedy.sortOrder, 2);

    final categories = await repository.getCategories();
    expect(categories.map((c) => c.name), ['Action', 'Drama', 'Comedy']);
    expect(categories.map((c) => c.id), [action.id, drama.id, comedy.id]);

    final watched = await repository.watchCategories().first;
    expect(watched.map((c) => c.name), ['Action', 'Drama', 'Comedy']);
  });

  test('trims created category names and validates empty names', () async {
    final created = await repository.createCategory('  Sci-Fi  ');
    expect(created.name, 'Sci-Fi');

    await expectLater(
      repository.createCategory(''),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.createCategory('   '),
      throwsA(isA<ValidationException>()),
    );

    expect(await repository.getCategories(), hasLength(1));
  });

  test('rejects duplicate category names case-insensitively', () async {
    final action = await repository.createCategory('Action');
    expect(action.name, 'Action');

    await expectLater(
      repository.createCategory('action'),
      throwsA(isA<DuplicateCategoryNameException>()),
    );
    await expectLater(
      repository.createCategory('  ACTION  '),
      throwsA(isA<DuplicateCategoryNameException>()),
    );

    final categories = await repository.getCategories();
    expect(categories, hasLength(1));
  });

  test('renames categories, trims names, and rejects duplicates', () async {
    final action = await repository.createCategory('Action');
    final drama = await repository.createCategory('Drama');

    final renamed = await repository.renameCategory(action.id, '  Adventure ');
    expect(renamed.name, 'Adventure');
    expect(renamed.id, action.id);
    expect(renamed.sortOrder, 0);

    await expectLater(
      repository.renameCategory(drama.id, 'adventure'),
      throwsA(isA<DuplicateCategoryNameException>()),
    );
    await expectLater(
      repository.renameCategory(drama.id, '   '),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.renameCategory(9999, 'Missing'),
      throwsA(isA<CategoryNotFoundException>()),
    );

    final categories = await repository.getCategories();
    expect(categories.map((c) => c.name), ['Adventure', 'Drama']);
  });

  test('allows changing only the letter case of a category name', () async {
    final category = await repository.createCategory('Action');

    final renamed = await repository.renameCategory(category.id, 'action');
    expect(renamed.name, 'action');
    expect(await repository.countAnime(category.id), 0);
  });

  test('counts associated anime and returns zero when unused', () async {
    final action = await repository.createCategory('Action');
    expect(await repository.countAnime(action.id), 0);

    final animeOne = await animeRepository.insertAnime(
      title: 'Anime One',
      folderPath: animeFolder('one'),
    );
    final animeTwo = await animeRepository.insertAnime(
      title: 'Anime Two',
      folderPath: animeFolder('two'),
    );
    final animeThree = await animeRepository.insertAnime(
      title: 'Anime Three',
      folderPath: animeFolder('three'),
    );
    await animeRepository.setCategoriesForAnime(animeOne.id, [action.id]);
    await animeRepository.setCategoriesForAnime(animeTwo.id, [action.id]);

    expect(await repository.countAnime(action.id), 2);

    final summaries = await repository.watchCategoriesWithAnimeCounts().first;
    expect(summaries, hasLength(1));
    expect(summaries.single.category.name, 'Action');
    expect(summaries.single.animeCount, 2);

    await animeRepository.setCategoriesForAnime(animeThree.id, [action.id]);
    expect(await repository.countAnime(action.id), 3);

    await expectLater(
      repository.countAnime(9999),
      throwsA(isA<CategoryNotFoundException>()),
    );
  });

  test(
    'deleting a category removes links but preserves anime records',
    () async {
      final action = await repository.createCategory('Action');
      final comedy = await repository.createCategory('Comedy');
      final anime = await animeRepository.insertAnime(
        title: 'Preserved Anime',
        folderPath: animeFolder('preserved'),
      );
      await animeRepository.setCategoriesForAnime(anime.id, [
        action.id,
        comedy.id,
      ]);

      await repository.deleteCategory(action.id);

      expect((await repository.getCategories()).map((c) => c.name), ['Comedy']);
      final preservedAnime = await animeRepository.getAnimeById(anime.id);
      expect(preservedAnime, isNotNull);
      expect(preservedAnime!.title, 'Preserved Anime');
      final remainingCategories = await animeRepository.getCategoriesForAnime(
        anime.id,
      );
      expect(remainingCategories.map((c) => c.id), [comedy.id]);

      await expectLater(
        repository.deleteCategory(action.id),
        throwsA(isA<CategoryNotFoundException>()),
      );
      await expectLater(
        repository.renameCategory(action.id, 'Gone'),
        throwsA(isA<CategoryNotFoundException>()),
      );
    },
  );

  test('reorders categories and validates the supplied order', () async {
    final action = await repository.createCategory('Action');
    final comedy = await repository.createCategory('Comedy');
    final drama = await repository.createCategory('Drama');

    await repository.reorderCategories([drama.id, action.id, comedy.id]);

    final reordered = await repository.getCategories();
    expect(reordered.map((c) => c.name), ['Drama', 'Action', 'Comedy']);
    expect(reordered.map((c) => c.sortOrder), [0, 1, 2]);

    await expectLater(
      repository.reorderCategories([drama.id, drama.id, comedy.id]),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.reorderCategories([drama.id, action.id]),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.reorderCategories([drama.id, action.id, 9999]),
      throwsA(isA<ValidationException>()),
    );

    final unchanged = await repository.getCategories();
    expect(unchanged.map((c) => c.name), ['Drama', 'Action', 'Comedy']);
  });

  test('reordering an empty category list is a no-op', () async {
    await repository.reorderCategories([]);
    expect(await repository.getCategories(), isEmpty);
  });

  test('wraps unexpected database failures in PersistenceException', () async {
    await db.customStatement('DROP TABLE anime_category');
    await db.customStatement('DROP TABLE category');

    await expectLater(
      repository.getCategories(),
      throwsA(isA<PersistenceException>()),
    );
  });
}

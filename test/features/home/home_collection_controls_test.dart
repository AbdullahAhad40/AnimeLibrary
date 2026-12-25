import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/features/home/home_page.dart';
import 'package:anime_library/features/home/home_providers.dart';
import 'package:anime_library/features/library/library_providers.dart';
import 'package:anime_library/shared/widgets/anime_poster_card.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

typedef HomeControlsHarness = ({
  AppDatabase db,
  TestStorageFixture fixture,
  AnimeRepository animeRepo,
  HomeCollectionRepository homeRepo,
});

Future<HomeControlsHarness> _pumpHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final fixture = TestStorageFixture.create(
    'anime_library_home_controls_test_',
  );
  addTearDown(fixture.dispose);
  final db = createTestDatabase();
  await pumpTestApp(
    tester,
    database: db,
    storagePaths: fixture.storagePaths,
  );
  return (
    db: db,
    fixture: fixture,
    animeRepo: AnimeRepository(db),
    homeRepo: HomeCollectionRepository(db),
  );
}

Future<AnimeRecord> _insertAnime(
  HomeControlsHarness harness,
  String title, {
  bool favorite = false,
  String watchStatus = WatchStatusValues.none,
  int? episodeTotal,
  List<int> categoryIds = const <int>[],
}) async {
  final folder = harness.fixture.createAnimeFolder(
    title.replaceAll(' ', '-'),
  );
  final anime = await harness.animeRepo.insertAnime(
    title: title,
    folderPath: folder.path,
    isFavorite: favorite,
    watchStatus: watchStatus,
    episodeTotal: episodeTotal,
  );
  if (categoryIds.isNotEmpty) {
    await harness.animeRepo.setCategoriesForAnime(anime.id, categoryIds);
  }
  return anime;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _selectSort(
  WidgetTester tester,
  LibrarySortOption option,
) async {
  await _tapKey(tester, const Key('home-sort-menu'));
  await tester.tap(find.byKey(ValueKey('home-sort-option-${option.name}')));
  await tester.pumpAndSettle();
}

Future<void> _selectTab(WidgetTester tester, Key tabKey) async {
  await _tapKey(tester, tabKey);
}

List<String> _cardTitles(WidgetTester tester) {
  return [
    for (final card in tester.widgetList<AnimePosterCard>(
      find.byType(AnimePosterCard),
    ))
      card.anime.title,
  ];
}

String _resultCount(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('home-result-count')))
      .data!;
}

ProviderContainer _containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(HomePage, skipOffstage: false)),
  );
}

Future<void> _openAnimePage(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Anime'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openHomePage(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Home'),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'toolbar appears for Default and every non-empty custom collection',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma Show');
      final delta = await _insertAnime(harness, 'Delta Show');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.createCollection('Empty');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      // Default/Favourites.
      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      final searchField = tester.widget<TextField>(
        find.byKey(const Key('home-search-field')),
      );
      expect(searchField.decoration?.hintText, 'Search in this collection');
      expect(_resultCount(tester), '2 of 2 anime');
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show']);
      expect(find.byKey(ValueKey('home-anime-card-${gamma.id}')), findsNothing);
      expect(find.byKey(ValueKey('home-anime-card-${delta.id}')), findsNothing);

      // Custom collection with a non-favourite member keeps all controls and
      // shows only its own memberships.
      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      expect(find.byKey(const Key('home-sort-menu')), findsOneWidget);
      expect(find.byKey(const Key('home-filters-button')), findsOneWidget);
      expect(_resultCount(tester), '2 of 2 anime');
      expect(_cardTitles(tester), ['Alpha Show', 'Gamma Show']);

      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      expect(_resultCount(tester), '1 of 1 anime');
      expect(_cardTitles(tester), ['Beta Show']);

      // Empty collections keep their existing empty state and hide the toolbar.
      final empty = (await harness.homeRepo.getCollections()).firstWhere(
        (collection) => collection.name == 'Empty',
      );
      await _selectTab(tester, ValueKey('home-collection-tab-${empty.id}'));
      expect(find.byKey(const Key('home-empty-collection')), findsOneWidget);
      expect(find.byKey(const Key('home-search-field')), findsNothing);
      expect(find.byKey(const Key('home-result-count')), findsNothing);
      expect(find.byKey(const Key('home-empty-go-default')), findsOneWidget);

      await _tapKey(tester, const Key('home-empty-go-default'));
      expect(find.byKey(const Key('home-empty-default')), findsNothing);
      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show']);
    },
  );

  testWidgets(
    'search filters only the active collection and clear actions restore it',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final bocchi = await _insertAnime(
        harness,
        'Bocchi the Rock',
        favorite: true,
      );
      final rockSeason = await _insertAnime(harness, 'Rock Season');
      final rockArchive = await _insertAnime(harness, 'Rock Archive');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, rockSeason.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [rockArchive.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        '  ROCK ',
      );
      await tester.pumpAndSettle();

      expect(_cardTitles(tester), ['Bocchi the Rock']);
      expect(_resultCount(tester), '1 of 2 anime');
      expect(find.byKey(const Key('home-search-clear')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-anime-card-${rockSeason.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('home-anime-card-${rockArchive.id}')),
        findsNothing,
      );

      await _tapKey(tester, const Key('home-search-clear'));
      expect(_cardTitles(tester), ['Alpha Show', 'Bocchi the Rock']);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        isEmpty,
      );

      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'no such title',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home-collection-no-results')),
        findsOneWidget,
      );
      expect(find.text('No anime match your search'), findsOneWidget);

      await _tapKey(tester, const Key('home-clear-search-and-filters'));
      expect(_cardTitles(tester), ['Alpha Show', 'Bocchi the Rock']);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        isEmpty,
      );
      expect(
        _containerOf(tester).read(homeCollectionFilterControllerProvider).query,
        isEmpty,
      );

      // The same search works on custom collections without leaking entries
      // from Default or other collections.
      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'rock',
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Rock Season']);
      expect(_resultCount(tester), '1 of 2 anime');
      expect(find.byKey(ValueKey('home-anime-card-${bocchi.id}')), findsNothing);

      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(_cardTitles(tester), ['Rock Archive']);

      await _tapKey(tester, const Key('home-search-clear'));
      await _selectTab(
        tester,
        const Key('home-collection-tab-default'),
      );
      expect(_cardTitles(tester), ['Alpha Show', 'Bocchi the Rock']);
    },
  );

  testWidgets(
    'sort options reorder the active collection without persisting or touching Library state',
    (tester) async {
      final fixture = TestStorageFixture.create(
        'anime_library_home_controls_test_',
      );
      addTearDown(fixture.dispose);
      final db = createTestDatabase();
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final animeRepo = AnimeRepository(db);
      final homeRepo = HomeCollectionRepository(db);
      final harness = (
        db: db,
        fixture: fixture,
        animeRepo: animeRepo,
        homeRepo: homeRepo,
      );
      final alpha = await _insertAnime(
        harness,
        'Alpha',
        favorite: true,
        episodeTotal: 12,
      );
      final beta = await _insertAnime(
        harness,
        'Beta',
        favorite: true,
        episodeTotal: 30,
      );
      final gamma = await _insertAnime(
        harness,
        'Gamma',
        favorite: true,
        episodeTotal: 5,
      );
      final delta = await _insertAnime(harness, 'Delta', episodeTotal: 1);
      Future<void> setTimes(
        int id,
        DateTime createdAt,
        DateTime updatedAt,
      ) async {
        await (db.update(db.animeTable)
              ..where((table) => table.id.equals(id)))
            .write(
              AnimeTableCompanion(
                createdAt: Value(createdAt),
                updatedAt: Value(updatedAt),
              ),
            );
      }

      await setTimes(alpha.id, DateTime.utc(2026, 1, 1), DateTime.utc(2026, 1, 3));
      await setTimes(beta.id, DateTime.utc(2026, 1, 3), DateTime.utc(2026, 1, 1));
      await setTimes(gamma.id, DateTime.utc(2026, 1, 2), DateTime.utc(2026, 1, 2));
      final seasonal = await homeRepo.createCollection('Seasonal');
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, gamma.id, delta.id],
        addCollectionIds: [seasonal.id],
      );

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
      );

      expect(_cardTitles(tester), ['Alpha', 'Beta', 'Gamma']);

      await _selectSort(tester, LibrarySortOption.titleDesc);
      expect(_cardTitles(tester), ['Gamma', 'Beta', 'Alpha']);

      await _selectSort(tester, LibrarySortOption.recentlyAdded);
      expect(_cardTitles(tester), ['Beta', 'Gamma', 'Alpha']);

      await _selectSort(tester, LibrarySortOption.recentlyEdited);
      expect(_cardTitles(tester), ['Alpha', 'Gamma', 'Beta']);

      await _selectSort(tester, LibrarySortOption.episodeCount);
      expect(_cardTitles(tester), ['Beta', 'Alpha', 'Gamma']);

      // Sort applies identically on a custom collection.
      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(_cardTitles(tester), ['Alpha', 'Gamma', 'Delta']);
      await _selectSort(tester, LibrarySortOption.titleDesc);
      expect(_cardTitles(tester), ['Gamma', 'Delta', 'Alpha']);

      // Home sorting never persists to settings or changes Library state.
      expect(
        await SettingsRepository(db).getLibrarySort(),
        LibrarySortOption.titleAsc,
      );
      final container = _containerOf(tester);
      expect(
        container.read(librarySortControllerProvider),
        LibrarySortOption.titleAsc,
      );
      final libraryFilters = container.read(libraryFilterControllerProvider);
      expect(libraryFilters.query, isEmpty);
      expect(libraryFilters.categoryIds, isEmpty);
      expect(libraryFilters.watchStatuses, isEmpty);
      expect(libraryFilters.favoritesOnly, isFalse);
      expect(
        container.read(homeCollectionSortControllerProvider),
        LibrarySortOption.titleDesc,
      );
    },
  );

  testWidgets(
    'filter dialog supports categories, any/all, statuses, chips, and clear semantics on every collection',
    (tester) async {
      final harness = await _pumpHome(tester);
      final categoryRepository = CategoryRepository(harness.db);
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      final alpha = await _insertAnime(
        harness,
        'Alpha',
        favorite: true,
        watchStatus: WatchStatusValues.watching,
        categoryIds: [action.id],
      );
      final beta = await _insertAnime(
        harness,
        'Beta',
        favorite: true,
        watchStatus: WatchStatusValues.completed,
        categoryIds: [drama.id],
      );
      final gamma = await _insertAnime(
        harness,
        'Gamma',
        favorite: true,
        watchStatus: WatchStatusValues.watching,
        categoryIds: [action.id, drama.id],
      );
      final delta = await _insertAnime(
        harness,
        'Delta',
        watchStatus: WatchStatusValues.watching,
        categoryIds: [drama.id],
      );
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id, delta.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      await _tapKey(tester, const Key('home-filters-button'));
      expect(
        find.byKey(const Key('home-collection-filter-dialog')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('filter-favorites-switch')), findsNothing);
      expect(find.byKey(const Key('filter-no-episodes-switch')), findsNothing);
      expect(
        find.byKey(const Key('filter-missing-folder-switch')),
        findsNothing,
      );
      expect(find.text('Quick filters'), findsNothing);
      expect(find.byKey(const Key('home-filter-dialog-close')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-filter-category-${action.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-filter-category-match-mode')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-filter-status-watching')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-filter-dialog-clear-all')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-filter-dialog-done')), findsOneWidget);

      await tester.tap(
        find.byKey(ValueKey('home-filter-category-${action.id}')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));

      expect(_cardTitles(tester), ['Alpha', 'Gamma']);
      expect(_resultCount(tester), '2 of 3 anime');
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${action.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-filters-active-dot')),
        findsOneWidget,
      );

      // Add Drama: Any shows all three; All narrows to Gamma.
      await _tapKey(tester, const Key('home-filters-button'));
      await tester.tap(
        find.byKey(ValueKey('home-filter-category-${drama.id}')),
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Alpha', 'Beta', 'Gamma']);
      await tester.tap(
        find.descendant(
          of: find.byKey(const Key('home-filter-category-match-mode')),
          matching: find.text('All'),
        ),
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Gamma']);
      expect(_resultCount(tester), '1 of 3 anime');
      await tester.tap(
        find.byKey(const ValueKey('home-filter-status-watching')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));

      expect(_cardTitles(tester), ['Gamma']);
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${action.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${drama.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('home-filter-chip-status-watching')),
        findsOneWidget,
      );

      // Clear all clears filters but keeps the query.
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'gam',
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Gamma']);
      await _tapKey(tester, const Key('home-clear-filters'));
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        'gam',
      );
      expect(_cardTitles(tester), ['Gamma']);
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${action.id}')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('home-filter-chip-status-watching')),
        findsNothing,
      );

      // Search + filter with no match offers clearing both together.
      await _tapKey(tester, const Key('home-filters-button'));
      await tester.tap(
        find.byKey(const ValueKey('home-filter-status-completed')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));
      expect(
        find.byKey(const Key('home-collection-no-results')),
        findsOneWidget,
      );
      expect(
        find.text('No anime match your search and filters'),
        findsOneWidget,
      );
      await _tapKey(tester, const Key('home-clear-search-and-filters'));
      expect(_cardTitles(tester), ['Alpha', 'Beta', 'Gamma']);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        isEmpty,
      );

      // Dialog Clear all applies immediately and keeps the query.
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filters-button'));
      await tester.tap(
        find.byKey(ValueKey('home-filter-category-${action.id}')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));
      expect(_cardTitles(tester), ['Alpha']);
      await _tapKey(tester, const Key('home-filters-button'));
      await _tapKey(tester, const Key('home-filter-dialog-clear-all'));
      await _tapKey(tester, const Key('home-filter-dialog-done'));
      expect(_cardTitles(tester), ['Alpha']);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        'alpha',
      );
      await _tapKey(tester, const Key('home-search-clear'));

      // The same dialog and chips work on a custom collection.
      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(_cardTitles(tester), ['Beta', 'Delta']);
      await _tapKey(tester, const Key('home-filters-button'));
      await tester.tap(
        find.byKey(ValueKey('home-filter-category-${drama.id}')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('home-filter-status-watching')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));
      expect(_cardTitles(tester), ['Delta']);
      expect(_resultCount(tester), '1 of 2 anime');
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${drama.id}')),
        findsOneWidget,
      );
      await _tapKey(tester, const Key('home-clear-filters'));
      expect(_cardTitles(tester), ['Beta', 'Delta']);
      // Entries outside the custom collection never appear.
      expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
      expect(find.byKey(ValueKey('home-anime-card-${gamma.id}')), findsNothing);
    },
  );

  testWidgets(
    'deleted categories are ignored by Home filters instead of hiding entries',
    (tester) async {
      final harness = await _pumpHome(tester);
      final categoryRepository = CategoryRepository(harness.db);
      final temporary = await categoryRepository.createCategory('Temporary');
      final alpha = await _insertAnime(
        harness,
        'Alpha',
        favorite: true,
        categoryIds: [temporary.id],
      );
      await _insertAnime(harness, 'Beta', favorite: true);
      await _settle(tester);

      _containerOf(
        tester,
      ).read(homeCollectionFilterControllerProvider.notifier).toggleCategory(
        temporary.id,
      );
      await _settle(tester);
      expect(_cardTitles(tester), ['Alpha']);
      expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsOneWidget);

      await categoryRepository.deleteCategory(temporary.id);
      await _settle(tester);

      expect(_cardTitles(tester), ['Alpha', 'Beta']);
      expect(
        find.byKey(ValueKey('home-filter-chip-category-${temporary.id}')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'switching tabs re-derives membership and Home controls stay independent from Library',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha', favorite: true);
      final beta = await _insertAnime(harness, 'Beta', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      await _selectSort(tester, LibrarySortOption.titleDesc);
      expect(_cardTitles(tester), ['Beta', 'Alpha']);

      // Sort state is retained when switching collections, but entries come
      // exclusively from the newly selected collection.
      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(_cardTitles(tester), ['Gamma', 'Alpha']);
      expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsNothing);

      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(_cardTitles(tester), ['Beta']);

      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home-collection-no-results')),
        findsOneWidget,
      );

      await _selectTab(
        tester,
        const Key('home-collection-tab-default'),
      );
      // The Home query is shared across Home collections only.
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        'alpha',
      );
      expect(_cardTitles(tester), ['Alpha']);

      // Library has its own search/sort/filter state.
      await _openAnimePage(tester);
      expect(find.byKey(const Key('library-search-field')), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('library-search-field')))
            .controller
            ?.text,
        isEmpty,
      );
      expect(_cardTitles(tester), ['Alpha', 'Beta', 'Gamma']);
      final container = _containerOf(tester);
      expect(
        container.read(librarySortControllerProvider),
        LibrarySortOption.titleAsc,
      );
      expect(container.read(libraryFilterControllerProvider).query, isEmpty);

      await tester.enterText(
        find.byKey(const Key('library-search-field')),
        'beta',
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Beta']);
      expect(container.read(homeCollectionFilterControllerProvider).query, 'alpha');
      expect(
        container.read(homeCollectionSortControllerProvider),
        LibrarySortOption.titleDesc,
      );

      await _openHomePage(tester);
      expect(_cardTitles(tester), ['Alpha']);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('home-search-field')))
            .controller
            ?.text,
        'alpha',
      );
      expect(container.read(libraryFilterControllerProvider).query, 'beta');
      expect(
        await SettingsRepository(harness.db).getLibrarySort(),
        LibrarySortOption.titleAsc,
      );
    },
  );

  testWidgets(
    'membership management updates the active custom view under retained controls',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha', favorite: true);
      final beta = await _insertAnime(harness, 'Beta', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(_cardTitles(tester), ['Alpha']);

      final before = await harness.homeRepo.getMemberships();
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      await _selectSort(tester, LibrarySortOption.titleDesc);
      await _tapKey(tester, const Key('home-filters-button'));
      await tester.tap(
        find.byKey(const ValueKey('home-filter-status-none')),
      );
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('home-filter-dialog-done'));
      expect(_cardTitles(tester), ['Alpha']);

      // Search, sort, and filters never mutate collection membership.
      final afterControls = await harness.homeRepo.getMemberships();
      expect(afterControls[alpha.id], before[alpha.id]);
      expect(afterControls[beta.id], before[beta.id]);

      await _tapKey(tester, const Key('home-clear-filters'));
      await _tapKey(tester, const Key('home-search-clear'));

      // Assigning Beta to Seasonal through Add to collections updates the
      // active custom view while the retained sort order stays applied.
      await _selectTab(tester, const Key('home-collection-tab-default'));
      await _tapKey(tester, const Key('home-select-button'));
      await _tapKey(tester, ValueKey('home-anime-card-${beta.id}'));
      await _tapKey(tester, const Key('home-add-to-collections-button'));
      await _tapKey(
        tester,
        ValueKey('assign-collection-checkbox-${seasonal.id}'),
      );
      await _tapKey(tester, const Key('assign-collections-confirm'));
      await _settle(tester);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);

      await _selectTab(
        tester,
        ValueKey('home-collection-tab-${seasonal.id}'),
      );
      expect(_cardTitles(tester), ['Beta', 'Alpha']);

      // Existing rename management keeps the active view and controls intact.
      await _tapKey(tester, const Key('home-collection-menu'));
      await _tapKey(tester, const Key('home-collection-rename'));
      await tester.enterText(
        find.byKey(const Key('collection-name-field')),
        'Season Two',
      );
      await _tapKey(tester, const Key('collection-name-save'));
      await _settle(tester);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
          matching: find.text('Season Two'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-search-field')), findsOneWidget);
      expect(_cardTitles(tester), ['Beta', 'Alpha']);
    },
  );
}

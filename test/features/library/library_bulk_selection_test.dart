import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_detail/anime_detail_page.dart';
import 'package:anime_library/shared/selection/anime_selection.dart';
import 'package:anime_library/shared/widgets/anime_poster_card.dart';
import 'package:anime_library/shared/widgets/anime_selection_bar.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

typedef LibraryBulkHarness = ({
  AppDatabase db,
  TestStorageFixture fixture,
  AnimeRepository animeRepo,
  HomeCollectionRepository homeRepo,
  CategoryRepository categoryRepo,
});

Future<LibraryBulkHarness> _pumpLibrary(
  WidgetTester tester, {
  AppDatabase? database,
  TestStorageFixture? fixture,
  List<Override> overrides = const [],
  Size viewSize = const Size(2200, 1100),
}) async {
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final storage =
      fixture ??
      TestStorageFixture.create('anime_library_bulk_selection_test_');
  if (fixture == null) {
    addTearDown(storage.dispose);
  }
  final db = database ?? createTestDatabase();
  await pumpTestApp(
    tester,
    database: db,
    storagePaths: storage.storagePaths,
    overrides: overrides,
  );
  await _openAnimePage(tester);
  return (
    db: db,
    fixture: storage,
    animeRepo: AnimeRepository(db),
    homeRepo: HomeCollectionRepository(db),
    categoryRepo: CategoryRepository(db),
  );
}

Future<void> _openAnimePage(WidgetTester tester) async {
  await _openRailDestination(tester, 'Anime');
}

Future<void> _openRailDestination(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text(label),
    ),
  );
  await tester.pumpAndSettle();
}

Future<AnimeRecord> _insertAnime(
  LibraryBulkHarness harness,
  String title, {
  bool favorite = false,
  String watchStatus = WatchStatusValues.none,
  int? episodeTotal,
  List<int> categoryIds = const <int>[],
}) async {
  final folder = harness.fixture.createAnimeFolder(
    title.replaceAll(' ', '-'),
    files: const ['episode01.mkv'],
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

Future<void> _startSelection(WidgetTester tester) {
  return _tapKey(tester, const Key('library-select-button'));
}

Future<void> _tapCard(WidgetTester tester, int animeId) {
  return _tapKey(tester, ValueKey('anime-card-$animeId'));
}

Future<void> _closeSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String _selectionCount(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('library-selection-count')))
      .data!;
}

bool _checkboxValue(WidgetTester tester, int animeId) {
  return tester
      .widget<Checkbox>(find.byKey(ValueKey('library-card-checkbox-$animeId')))
      .value!;
}

bool _selectButtonEnabled(WidgetTester tester) {
  return tester
          .widget<OutlinedButton>(
            find.byKey(const Key('library-select-button')),
          )
          .onPressed !=
      null;
}

List<String> _cardTitles(WidgetTester tester) {
  return [
    for (final card in tester.widgetList<AnimePosterCard>(
      find.byType(AnimePosterCard),
    ))
      card.anime.title,
  ];
}

ProviderContainer _containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(NavigationRail)));
}

Future<void> _openFiltersAndTap(WidgetTester tester, Finder target) async {
  await _tapKey(tester, const Key('library-filters-button'));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  await _tapKey(tester, const Key('filter-dialog-done'));
}

void main() {
  testWidgets(
    'selection mode entry, exit, card toggle behavior, and hidden menu/FAB',
    (tester) async {
      final harness = await _pumpLibrary(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show');
      final beta = await _insertAnime(harness, 'Beta Show');
      await _settle(tester);

      expect(find.byKey(const Key('library-select-button')), findsOneWidget);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
      expect(find.byKey(ValueKey('anime-menu-${alpha.id}')), findsOneWidget);

      final semantics = tester.ensureSemantics();
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      expect(_selectButtonEnabled(tester), isFalse);
      expect(find.byKey(const Key('add-anime-button')), findsNothing);
      expect(
        find.byKey(ValueKey('library-card-checkbox-${alpha.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      expect(find.byKey(ValueKey('anime-menu-${alpha.id}')), findsNothing);
      expect(_checkboxValue(tester, alpha.id), isFalse);
      final initialCard = tester.widget<AnimePosterCard>(
        find.byKey(ValueKey('anime-card-${alpha.id}')),
      );
      expect(initialCard.selectionMode, isTrue);
      expect(initialCard.selected, isFalse);
      expect(
        tester
            .getSemantics(find.byKey(ValueKey('anime-card-${alpha.id}')))
            .label,
        isNot(contains('Selected')),
      );

      // Tapping toggles selection instead of opening details or editing.
      await _tapCard(tester, alpha.id);
      expect(find.byType(AnimeDetailPage), findsNothing);
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isFalse);
      final selectedCard = tester.widget<AnimePosterCard>(
        find.byKey(ValueKey('anime-card-${alpha.id}')),
      );
      expect(selectedCard.selected, isTrue);
      expect(
        tester
            .getSemantics(find.byKey(ValueKey('anime-card-${alpha.id}')))
            .label,
        contains('Selected'),
      );
      expect(
        tester
            .getSemantics(
              find.byKey(ValueKey('library-card-checkbox-${alpha.id}')),
            )
            .label,
        'Deselect anime',
      );
      final cardMaterial = tester
          .widgetList<Material>(
            find.descendant(
              of: find.byKey(ValueKey('anime-card-${alpha.id}')),
              matching: find.byType(Material),
            ),
          )
          .first;
      expect((cardMaterial.shape! as RoundedRectangleBorder).side.width, 2);

      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isFalse);
      expect(_checkboxValue(tester, beta.id), isTrue);

      // Escape exits selection and restores normal card interactions.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
      expect(find.byKey(ValueKey('anime-menu-${alpha.id}')), findsOneWidget);
      expect(
        find.byKey(ValueKey('library-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      semantics.dispose();

      // Exiting clears selected IDs, so re-entering starts empty.
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      expect(_checkboxValue(tester, alpha.id), isFalse);
      expect(_checkboxValue(tester, beta.id), isFalse);
      await _tapKey(tester, const Key('library-selection-done'));
      expect(find.byKey(const Key('library-selection-count')), findsNothing);

      // Long press starts selection with that card selected.
      await tester.longPress(find.byKey(ValueKey('anime-card-${beta.id}')));
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(_checkboxValue(tester, alpha.id), isFalse);

      // Done exits selection.
      await _tapKey(tester, const Key('library-selection-done'));
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);

      // Normal mode tap still opens details.
      await _tapCard(tester, alpha.id);
      expect(find.byType(AnimeDetailPage), findsOneWidget);
      await _tapKey(tester, const Key('detail-back-button'));
    },
  );

  testWidgets(
    'Escape exits selection from focused controls, after desktop search blur, and respects dialogs and text fields',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final harness = await _pumpLibrary(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show');
      final beta = await _insertAnime(harness, 'Beta Show');
      await _settle(tester);

      // Normal mode: Escape leaves the focused search field and its query alone.
      await tester.enterText(
        find.byKey(const Key('library-search-field')),
        'Alpha',
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Alpha Show']);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('library-search-field')))
            .controller!
            .text,
        'Alpha',
      );
      expect(_cardTitles(tester), ['Alpha Show']);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);

      // Clicking Select while the search field is focused unfocuses the field
      // on desktop; focus falls back inside the Library page focus scope so
      // Escape still exits selection and clears the selection.
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(const Key('add-anime-button')), findsOneWidget);

      // Focus on a poster card: Escape exits and clears the selection.
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      final cardFocus = Focus.of(
        tester.element(
          find.descendant(
            of: find.byKey(ValueKey('anime-card-${alpha.id}')),
            matching: find.text('Alpha Show'),
          ),
        ),
      );
      cardFocus.requestFocus();
      await tester.pumpAndSettle();
      expect(cardFocus.hasFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);

      // Focus on the toolbar search field while selecting: Escape exits
      // selection without altering the search text.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await tester.tap(find.byKey(const Key('library-search-field')));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('library-search-field')))
            .controller!
            .text,
        'Alpha',
      );
      expect(_cardTitles(tester), ['Alpha Show']);

      // A dialog keeps its own Escape handling: the first Escape closes the
      // dialog without exiting selection, and the next Escape exits selection.
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('library-filters-button'));
      expect(find.byKey(const Key('filter-dialog-done')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('filter-dialog-done')), findsNothing);
      expect(_selectionCount(tester), '1 selected');
      expect(_selectButtonEnabled(tester), isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(ValueKey('anime-card-${beta.id}')), findsNothing);
    },
  );

  testWidgets(
    'Select All, Clear Selection, sorting, and filters prune hidden selections only',
    (tester) async {
      final harness = await _pumpLibrary(tester);
      final action = await harness.categoryRepo.createCategory('Action');
      final drama = await harness.categoryRepo.createCategory('Drama');
      final alpha = await _insertAnime(
        harness,
        'Alpha Show',
        favorite: true,
        watchStatus: WatchStatusValues.watching,
        categoryIds: [action.id],
      );
      final beta = await _insertAnime(
        harness,
        'Beta Show',
        favorite: true,
        watchStatus: WatchStatusValues.completed,
        categoryIds: [drama.id],
      );
      final gamma = await _insertAnime(
        harness,
        'Gamma Show',
        favorite: true,
        watchStatus: WatchStatusValues.watching,
        categoryIds: [action.id, drama.id],
      );
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);

      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('library-clear-selection-button')),
            )
            .onPressed,
        isNull,
      );

      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(_checkboxValue(tester, gamma.id), isTrue);

      await _tapKey(tester, const Key('library-clear-selection-button'));
      expect(_selectionCount(tester), '0 selected');
      expect(find.byKey(const Key('library-selection-count')), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('library-clear-selection-button')),
            )
            .onPressed,
        isNull,
      );

      // Select All selects only currently visible filtered entries.
      await tester.enterText(
        find.byKey(const Key('library-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(_cardTitles(tester), ['Alpha Show']);
      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      await _tapKey(tester, const Key('library-search-clear'));
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isFalse);
      expect(_checkboxValue(tester, gamma.id), isFalse);

      // Sort preserves selection and reorders cards.
      await _tapKey(tester, const Key('library-sort-menu'));
      await _tapKey(tester, const ValueKey('library-sort-option-titleDesc'));
      expect(_cardTitles(tester), ['Gamma Show', 'Beta Show', 'Alpha Show']);
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      await _tapKey(tester, const Key('library-sort-menu'));
      await _tapKey(tester, const ValueKey('library-sort-option-titleAsc'));
      expect(_selectionCount(tester), '1 selected');

      // Category filter prunes beta, and hidden beta is not included in bulk
      // unfavourite (its favourite state and custom membership stay intact).
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');
      await _openFiltersAndTap(
        tester,
        find.byKey(ValueKey('filter-category-${action.id}')),
      );
      expect(_cardTitles(tester), ['Alpha Show', 'Gamma Show']);
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(find.byKey(ValueKey('anime-card-${beta.id}')), findsNothing);

      await _tapKey(tester, const Key('library-unfavourite-selected-button'));
      expect(find.text('1 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isFalse,
      );
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isTrue,
      );
      expect(
        (await harness.animeRepo.getAnimeById(gamma.id))!.isFavorite,
        isTrue,
      );
      var memberships = await harness.homeRepo.getMemberships();
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((collection) => collection.isDefault);
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(
        memberships[beta.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      await _closeSnackBar(tester);

      await _tapKey(tester, const Key('library-clear-filters'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);
      expect(
        find.byKey(ValueKey('favourite-indicator-${beta.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('favourite-indicator-${gamma.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('favourite-indicator-${alpha.id}')),
        findsNothing,
      );

      // Quick filter hides alpha (not a favourite) and prunes its selection.
      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      final favouritesSwitch = find.byKey(const Key('filter-favorites-switch'));
      await _tapKey(tester, const Key('library-filters-button'));
      await tester.ensureVisible(favouritesSwitch);
      await tester.pumpAndSettle();
      await tester.tap(favouritesSwitch);
      await tester.pumpAndSettle();
      await _tapKey(tester, const Key('filter-dialog-done'));
      expect(_cardTitles(tester), ['Beta Show', 'Gamma Show']);
      expect(_selectionCount(tester), '2 selected');
      expect(find.byKey(ValueKey('anime-card-${alpha.id}')), findsNothing);
      await _tapKey(tester, const Key('library-favourite-selected-button'));
      expect(
        find.text('Selected anime were already favourites.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isFalse,
      );
      await _closeSnackBar(tester);
      await _tapKey(tester, const Key('library-clear-filters'));

      // Status filter also prunes hidden selected IDs; clearing filters does
      // not restore them.
      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      await _openFiltersAndTap(
        tester,
        find.byKey(const ValueKey('filter-status-watching')),
      );
      expect(_cardTitles(tester), ['Alpha Show', 'Gamma Show']);
      expect(_selectionCount(tester), '2 selected');
      expect(find.byKey(ValueKey('anime-card-${beta.id}')), findsNothing);
      await _tapKey(tester, const Key('library-clear-filters'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);
      expect(_selectionCount(tester), '2 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isFalse);
      expect(_checkboxValue(tester, gamma.id), isTrue);
      await _tapKey(tester, const Key('library-selection-done'));
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
    },
  );

  testWidgets(
    'favourite and unfavourite are explicit, idempotent, preserve custom membership, and keep selection on failure',
    (tester) async {
      final harness = await _pumpLibrary(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show');
      final beta = await _insertAnime(harness, 'Beta Show');
      final gamma = await _insertAnime(harness, 'Gamma Show', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((collection) => collection.isDefault);

      // Mixed selection favourited: only non-favourites change (2 changed).
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapCard(tester, gamma.id);
      expect(_selectionCount(tester), '3 selected');
      await _tapKey(tester, const Key('library-favourite-selected-button'));
      expect(find.text('2 anime added to favourites.'), findsOneWidget);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      for (final anime in [alpha, beta, gamma]) {
        expect(
          (await harness.animeRepo.getAnimeById(anime.id))!.isFavorite,
          isTrue,
        );
      }
      var memberships = await harness.homeRepo.getMemberships();
      for (final anime in [alpha, beta, gamma]) {
        expect(memberships[anime.id], contains(defaultCollection.id));
      }
      expect(
        memberships[beta.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      expect(
        memberships[gamma.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      await _closeSnackBar(tester);

      // Repeating favourite is idempotent.
      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      await _tapKey(tester, const Key('library-favourite-selected-button'));
      expect(
        find.text('Selected anime were already favourites.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      // Mixed selection unfavourited: 2 changed; custom memberships survive.
      await harness.animeRepo.setAnimeFavorite(
        animeId: alpha.id,
        isFavorite: false,
      );
      await _settle(tester);
      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      await _tapKey(tester, const Key('library-unfavourite-selected-button'));
      expect(find.text('2 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      for (final anime in [alpha, beta, gamma]) {
        expect(
          (await harness.animeRepo.getAnimeById(anime.id))!.isFavorite,
          isFalse,
        );
      }
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(memberships[beta.id], {seasonal.id});
      expect(memberships[gamma.id], {seasonal.id});
      await _closeSnackBar(tester);

      // Repeating unfavourite is idempotent.
      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      await _tapKey(tester, const Key('library-unfavourite-selected-button'));
      expect(find.text('Selected anime were not favourites.'), findsOneWidget);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[beta.id], {seasonal.id});
      expect(memberships[gamma.id], {seasonal.id});
      await _closeSnackBar(tester);

      // Persistence failure keeps selection and leaves flags/memberships as-is.
      await harness.db.customStatement(
        "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
        "WHEN OLD.is_favorite <> NEW.is_favorite "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, gamma.id);
      expect(_selectionCount(tester), '2 selected');
      await _tapKey(tester, const Key('library-favourite-selected-button'));
      expect(
        find.text('Could not update the selected anime. Please try again.'),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '2 selected');
      expect(find.byKey(const Key('library-select-button')), findsWidgets);
      expect(_selectButtonEnabled(tester), isFalse);
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, gamma.id), isTrue);
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isFalse,
      );
      expect(
        (await harness.animeRepo.getAnimeById(gamma.id))!.isFavorite,
        isFalse,
      );
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(memberships[gamma.id], {seasonal.id});
      await harness.db.customStatement(
        'DROP TRIGGER IF EXISTS block_anime_update',
      );
    },
  );

  testWidgets(
    'bulk delete confirms safely, cleans managed main and season posters, and leaves files untouched',
    (tester) async {
      final fixture = TestStorageFixture.create(
        'anime_library_bulk_delete_test_',
      );
      addTearDown(fixture.dispose);
      final db = createTestDatabase();
      final thumbnails = SyncThumbnailStorage(fixture.storagePaths);
      final animeRepo = AnimeRepository(db);
      final episodeRepo = EpisodeRepository(db);
      final homeRepo = HomeCollectionRepository(db);
      final categoryRepo = CategoryRepository(db);
      final service = AnimeManagementService(
        repository: animeRepo,
        thumbnailStorage: thumbnails,
        episodeRepository: episodeRepo,
      );
      final category = await categoryRepo.createCategory('Action');

      final alphaFolder = fixture.createAnimeFolder(
        'Alpha Show',
        files: const ['episode01.mkv'],
      );
      final betaFolder = fixture.createAnimeFolder(
        'Beta Show',
        files: const ['episode01.mkv'],
      );
      final alphaFolderSnapshot = fixture.snapshotDirectory(alphaFolder);
      final betaFolderSnapshot = fixture.snapshotDirectory(betaFolder);
      final alphaMainSource = fixture.writeTinyPng('sources/alpha-main.png');
      final alphaSeasonSource = fixture.writeTinyPng(
        'sources/alpha-season.png',
      );
      final betaMainSource = fixture.writeTinyPng('sources/beta-main.png');
      final betaSeasonSource = fixture.writeTinyPng('sources/beta-season.png');
      final sourceSnapshots = <String, List<int>>{
        for (final file in [
          alphaMainSource,
          alphaSeasonSource,
          betaMainSource,
          betaSeasonSource,
        ])
          file.path: file.readAsBytesSync(),
      };

      final alpha = await service.createAnime(
        AnimeSaveInput(
          title: 'Alpha Show',
          folderPath: alphaFolder.path,
          isFavorite: true,
          categoryIds: [category.id],
          newPosterSourcePath: alphaMainSource.path,
          seasonPosterChanges: [
            SeasonPosterChange(
              groupKey: 'S1',
              newSourcePath: alphaSeasonSource.path,
            ),
          ],
        ),
      );
      final beta = await service.createAnime(
        AnimeSaveInput(
          title: 'Beta Show',
          folderPath: betaFolder.path,
          isFavorite: true,
          categoryIds: [category.id],
          newPosterSourcePath: betaMainSource.path,
          seasonPosterChanges: [
            SeasonPosterChange(
              groupKey: 'S1',
              newSourcePath: betaSeasonSource.path,
            ),
          ],
        ),
      );
      final alphaMainStored = alpha.thumbnailPath!;
      final alphaSeasonStored = (await episodeRepo.getGroupThumbnails(
        alpha.id,
      ))['S1']!;
      final betaMainStored = beta.thumbnailPath!;
      final betaSeasonStored = (await episodeRepo.getGroupThumbnails(
        beta.id,
      ))['S1']!;
      final alphaMainFile = File(
        fixture.storagePaths.thumbnailFilePath(alphaMainStored),
      );
      final alphaSeasonFile = File(
        fixture.storagePaths.thumbnailFilePath(alphaSeasonStored),
      );
      final betaMainFile = File(
        fixture.storagePaths.thumbnailFilePath(betaMainStored),
      );
      final betaSeasonFile = File(
        fixture.storagePaths.thumbnailFilePath(betaSeasonStored),
      );
      for (final file in [
        alphaMainFile,
        alphaSeasonFile,
        betaMainFile,
        betaSeasonFile,
      ]) {
        expect(file.existsSync(), isTrue);
      }

      final seasonal = await homeRepo.createCollection('Seasonal');
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id],
        addCollectionIds: [seasonal.id],
      );

      await _pumpLibrary(
        tester,
        database: db,
        fixture: fixture,
        overrides: [
          thumbnailStorageServiceProvider.overrideWithValue(thumbnails),
        ],
      );
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show']);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('library-delete-selected-button'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsOneWidget);
      expect(find.text('Delete selected anime?'), findsOneWidget);
      expect(
        find.textContaining('Remove 1 selected anime from your library?'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Only library entries and managed thumbnails are removed',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('season poster thumbnails'), findsOneWidget);
      expect(
        find.textContaining(
          'original anime folders and video files are never deleted, moved, renamed, or modified',
        ),
        findsOneWidget,
      );

      // Cancel changes nothing and keeps selection active.
      await _tapKey(tester, const Key('bulk-delete-cancel'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsNothing);
      expect(await animeRepo.getAnimeById(alpha.id), isNotNull);
      expect(alphaMainFile.existsSync(), isTrue);
      expect(alphaSeasonFile.existsSync(), isTrue);
      expect(thumbnails.deletedPaths, isEmpty);
      expect(fixture.snapshotDirectory(alphaFolder), alphaFolderSnapshot);
      expect(_selectionCount(tester), '1 selected');

      await _tapKey(tester, const Key('library-delete-selected-button'));
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      await _settle(tester);

      expect(find.text('1 anime deleted from the library.'), findsOneWidget);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
      expect(await animeRepo.getAnimeById(alpha.id), isNull);
      expect(await animeRepo.getAnimeById(beta.id), isNotNull);

      expect(alphaMainFile.existsSync(), isFalse);
      expect(alphaSeasonFile.existsSync(), isFalse);
      expect(
        thumbnails.deletedPaths,
        containsAll([alphaMainStored, alphaSeasonStored]),
      );
      expect(betaMainFile.existsSync(), isTrue);
      expect(betaSeasonFile.existsSync(), isTrue);
      expect(fixture.snapshotDirectory(alphaFolder), alphaFolderSnapshot);
      expect(fixture.snapshotDirectory(betaFolder), betaFolderSnapshot);
      for (final entry in sourceSnapshots.entries) {
        expect(File(entry.key).readAsBytesSync(), entry.value);
      }

      final categoryLinks = await db
          .customSelect('SELECT COUNT(*) AS count FROM anime_category')
          .getSingle();
      expect(categoryLinks.read<int>('count'), 1);
      final homeLinks = await db
          .customSelect('SELECT COUNT(*) AS count FROM anime_home_tab')
          .getSingle();
      expect(homeLinks.read<int>('count'), 2);
      final memberships = await homeRepo.getMemberships();
      expect(memberships.containsKey(alpha.id), isFalse);
      expect(memberships[beta.id], contains(seasonal.id));
      expect(find.byKey(ValueKey('anime-card-${alpha.id}')), findsNothing);
      expect(find.byKey(ValueKey('anime-card-${beta.id}')), findsOneWidget);
    },
  );

  testWidgets(
    'bulk delete skips missing records from the confirmation set and keeps selection on failure',
    (tester) async {
      final harness = await _pumpLibrary(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      await _settle(tester);

      await _startSelection(tester);
      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '2 selected');
      await _tapKey(tester, const Key('library-delete-selected-button'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsOneWidget);

      // The record disappears externally before confirmation.
      await harness.animeRepo.deleteAnime(alpha.id);
      await _settle(tester);
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsOneWidget);
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      await _settle(tester);

      expect(
        find.text(
          '1 anime deleted from the library. 1 selected anime were no longer available.',
        ),
        findsOneWidget,
      );
      expect(await harness.animeRepo.getAnimeById(alpha.id), isNull);
      expect(await harness.animeRepo.getAnimeById(beta.id), isNull);
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      // Persistence failure keeps record, files, and selection.
      final gamma = await _insertAnime(harness, 'Gamma Show', favorite: true);
      await _settle(tester);
      final gammaFolder = Directory(gamma.folderPath);
      final gammaSnapshot = harness.fixture.snapshotDirectory(gammaFolder);
      await harness.db.customStatement(
        "CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await _startSelection(tester);
      await _tapCard(tester, gamma.id);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('library-delete-selected-button'));
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      expect(
        find.text('Could not delete the selected anime. Please try again.'),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '1 selected');
      expect(_selectButtonEnabled(tester), isFalse);
      expect(await harness.animeRepo.getAnimeById(gamma.id), isNotNull);
      expect(harness.fixture.snapshotDirectory(gammaFolder), gammaSnapshot);
      await harness.db.customStatement(
        'DROP TRIGGER IF EXISTS block_anime_delete',
      );
    },
  );

  testWidgets(
    'switching sidebar destination clears Library selection and returns in normal mode',
    (tester) async {
      final harness = await _pumpLibrary(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      await _settle(tester);
      final container = _containerOf(tester);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');

      await _openRailDestination(tester, 'Home');
      expect(container.read(librarySelectionProvider).selectionMode, isFalse);
      expect(container.read(librarySelectionProvider).selectedIds, isEmpty);

      await _openRailDestination(tester, 'Anime');
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(_selectButtonEnabled(tester), isTrue);
      expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
      expect(
        find.byKey(ValueKey('library-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      expect(
        tester
            .widget<AnimePosterCard>(
              find.byKey(ValueKey('anime-card-${alpha.id}')),
            )
            .selected,
        isFalse,
      );
      expect(find.byKey(ValueKey('anime-card-${beta.id}')), findsOneWidget);
    },
  );

  testWidgets(
    'compact window uses icon buttons with tooltips and keeps Library actions',
    (tester) async {
      final harness = await _pumpLibrary(
        tester,
        viewSize: const Size(700, 1000),
      );
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      await _insertAnime(harness, 'Beta Show');
      await _settle(tester);

      await _startSelection(tester);
      expect(tester.takeException(), isNull);
      final bar = find.byType(AnimeSelectionBar);
      expect(bar, findsOneWidget);
      expect(
        find.descendant(
          of: bar,
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      expect(_selectionCount(tester), '0 selected');

      const expected = <String, String>{
        'library-select-all-button': 'Select All',
        'library-clear-selection-button': 'Clear Selection',
        'library-favourite-selected-button': 'Favourite selected',
        'library-unfavourite-selected-button': 'Unfavourite selected',
        'library-delete-selected-button': 'Delete selected',
        'library-selection-done': 'Done',
      };
      for (final entry in expected.entries) {
        final finder = find.byKey(Key(entry.key));
        expect(finder, findsOneWidget, reason: 'missing ${entry.key}');
        final button = tester.widget<IconButton>(finder);
        expect(button.tooltip, entry.value);
        expect(
          find.descendant(of: bar, matching: find.text(entry.value)),
          findsNothing,
        );
        final rect = tester.getRect(finder);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(700));
        expect(rect.bottom, lessThanOrEqualTo(1000));
        expect(rect.width, greaterThanOrEqualTo(40));
        expect(rect.height, greaterThanOrEqualTo(40));
      }

      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('library-clear-selection-button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('library-delete-selected-button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('library-select-all-button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('library-selection-done')))
            .onPressed,
        isNotNull,
      );

      await _tapKey(tester, const Key('library-select-all-button'));
      expect(_selectionCount(tester), '2 selected');
      final deleteSelected = find.byKey(
        const Key('library-delete-selected-button'),
      );
      expect(tester.widget<IconButton>(deleteSelected).onPressed, isNotNull);
      expect(
        tester.widget<IconButton>(deleteSelected).color,
        Theme.of(tester.element(deleteSelected)).colorScheme.error,
      );
      await _tapKey(tester, const Key('library-clear-selection-button'));
      expect(_selectionCount(tester), '0 selected');

      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('library-selection-count')), findsNothing);
      expect(find.byKey(const Key('library-select-button')), findsOneWidget);
    },
  );
}

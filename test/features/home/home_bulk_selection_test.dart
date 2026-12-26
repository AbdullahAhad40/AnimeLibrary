import 'dart:io';

import 'package:anime_library/data/db/database.dart';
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
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

typedef HomeBulkHarness = ({
  AppDatabase db,
  TestStorageFixture fixture,
  AnimeRepository animeRepo,
  HomeCollectionRepository homeRepo,
});

Future<HomeBulkHarness> _pumpHome(
  WidgetTester tester, {
  AppDatabase? database,
  TestStorageFixture? fixture,
  List<Override> overrides = const [],
  Size viewSize = const Size(2600, 1000),
}) async {
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final storage =
      fixture ?? TestStorageFixture.create('anime_library_home_bulk_test_');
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
  return (
    db: db,
    fixture: storage,
    animeRepo: AnimeRepository(db),
    homeRepo: HomeCollectionRepository(db),
  );
}

Future<AnimeRecord> _insertAnime(
  HomeBulkHarness harness,
  String title, {
  bool favorite = false,
}) {
  final folder = harness.fixture.createAnimeFolder(
    title.replaceAll(' ', '-'),
    files: const ['episode01.mkv'],
  );
  return harness.animeRepo.insertAnime(
    title: title,
    folderPath: folder.path,
    isFavorite: favorite,
  );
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

Future<void> _selectTab(WidgetTester tester, Key tabKey) async {
  await _tapKey(tester, tabKey);
}

Future<void> _startSelection(WidgetTester tester) {
  return _tapKey(tester, const Key('home-select-button'));
}

Future<void> _tapCard(WidgetTester tester, int animeId) {
  return _tapKey(tester, ValueKey('home-anime-card-$animeId'));
}

Future<void> _closeSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

String _selectionCount(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('home-selection-count')))
      .data!;
}

bool _checkboxValue(WidgetTester tester, int animeId) {
  return tester
      .widget<Checkbox>(find.byKey(ValueKey('home-card-checkbox-$animeId')))
      .value!;
}

ProviderContainer _containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(NavigationRail)));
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

List<String> _cardTitles(WidgetTester tester) {
  return [
    for (final card in tester.widgetList<AnimePosterCard>(
      find.byType(AnimePosterCard),
    ))
      card.anime.title,
  ];
}

void main() {
  testWidgets(
    'custom collections expose selection controls and context-aware bulk actions',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma Show');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [gamma.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );

      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      final normalCard = tester.widget<AnimePosterCard>(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
      );
      expect(normalCard.selectionMode, isFalse);
      expect(normalCard.onLongPress, isNotNull);

      await _startSelection(tester);
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(_selectionCount(tester), '0 selected');
      const commonKeys = <Key>[
        Key('home-selection-count'),
        Key('home-select-all-button'),
        Key('home-clear-selection-button'),
        Key('home-favourite-selected-button'),
        Key('home-unfavourite-selected-button'),
        Key('home-delete-selected-button'),
        Key('home-add-to-collections-button'),
        Key('home-selection-clear'),
      ];
      for (final key in commonKeys) {
        expect(
          find.byKey(key),
          findsOneWidget,
          reason: 'custom tab shows $key',
        );
      }
      expect(
        find.byKey(const Key('home-remove-from-collection-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-remove-from-home-button')),
        findsNothing,
      );
      expect(find.text('Remove from this collection'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('home-delete-selected-button')),
          matching: find.text('Delete from Library'),
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('home-remove-from-collection-button')),
            )
            .onPressed,
        isNull,
      );

      // Tapping a card toggles selection and never opens details.
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      expect(find.byType(AnimeDetailPage), findsNothing);
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('home-remove-from-collection-button')),
            )
            .onPressed,
        isNotNull,
      );
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '0 selected');

      // Done exits; long press enters selection with that card selected.
      await _tapKey(tester, const Key('home-selection-clear'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      await tester.longPress(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
      );
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(find.byType(AnimeDetailPage), findsNothing);

      // Escape exits selection on custom collections too.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);

      // Default uses Remove from Home instead of Remove from this collection.
      await _selectTab(tester, const Key('home-collection-tab-default'));
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _startSelection(tester);
      expect(
        find.byKey(const Key('home-remove-from-home-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-remove-from-collection-button')),
        findsNothing,
      );
      expect(find.text('Remove from this collection'), findsNothing);
      await _tapKey(tester, const Key('home-selection-clear'));

      // Another custom collection behaves the same and normal tap opens detail.
      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      await _tapCard(tester, alpha.id);
      expect(find.byType(AnimeDetailPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('detail-title'))).data,
        'Alpha Show',
      );
      await _tapKey(tester, const Key('detail-back-button'));
    },
  );

  testWidgets(
    'Select All, Clear Selection, pruning, and tab switches follow visible items',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma Show', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('home-select-all-button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('home-clear-selection-button')),
            )
            .onPressed,
        isNull,
      );

      await _tapKey(tester, const Key('home-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(_checkboxValue(tester, gamma.id), isTrue);

      await _tapKey(tester, const Key('home-clear-selection-button'));
      expect(_selectionCount(tester), '0 selected');
      expect(find.byKey(const Key('home-selection-count')), findsOneWidget);
      expect(_checkboxValue(tester, alpha.id), isFalse);

      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');

      // Search prunes hidden selected IDs.
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsNothing);

      // Clearing the search does not restore hidden selections.
      await _tapKey(tester, const Key('home-search-clear'));
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isFalse);
      expect(_checkboxValue(tester, gamma.id), isFalse);

      // Filtering to zero keeps selection mode active with zero selected.
      await tester.enterText(find.byKey(const Key('home-search-field')), 'zzz');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('home-collection-no-results')),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '0 selected');
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('home-select-all-button')),
            )
            .onPressed,
        isNull,
      );

      await _tapKey(tester, const Key('home-selection-clear'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      await _tapKey(tester, const Key('home-clear-search-and-filters'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);

      // Tab switch exits selection immediately; the newly active custom tab
      // starts in normal mode with Select available; going back to Default
      // starts in normal mode with nothing selected.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );

      await _selectTab(tester, const Key('home-collection-tab-default'));
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'favourite and unfavourite update flags and memberships, respect hidden selections, and keep selection on failure',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma Show');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      // Already favourites is an explicit idempotent outcome.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapKey(tester, const Key('home-favourite-selected-button'));
      expect(
        find.text('Selected anime were already favourites.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      // Unfavouriting removes Default membership but keeps custom membership.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(find.text('2 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      var storedAlpha = (await harness.animeRepo.getAnimeById(alpha.id))!;
      var storedBeta = (await harness.animeRepo.getAnimeById(beta.id))!;
      expect(storedAlpha.isFavorite, isFalse);
      expect(storedBeta.isFavorite, isFalse);
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((collection) => collection.isDefault);
      var memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], {seasonal.id});
      expect(memberships[beta.id], {seasonal.id});
      expect(memberships[gamma.id], {seasonal.id});
      expect(find.byKey(const Key('home-empty-default')), findsOneWidget);

      // Non-favourite custom members remain visible in their collection.
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);
      await _selectTab(tester, const Key('home-collection-tab-default'));

      // Hidden selected items are never included in bulk unfavourite.
      await harness.animeRepo.setAnimeFavorite(
        animeId: alpha.id,
        isFavorite: true,
      );
      await harness.animeRepo.setAnimeFavorite(
        animeId: beta.id,
        isFavorite: true,
      );
      await _settle(tester);
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(find.text('1 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      storedAlpha = (await harness.animeRepo.getAnimeById(alpha.id))!;
      storedBeta = (await harness.animeRepo.getAnimeById(beta.id))!;
      expect(storedAlpha.isFavorite, isFalse);
      expect(storedBeta.isFavorite, isTrue);
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(memberships[alpha.id], contains(seasonal.id));
      expect(
        memberships[beta.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      await _tapKey(tester, const Key('home-clear-search-and-filters'));
      expect(
        find.byKey(ValueKey('home-anime-card-${beta.id}')),
        findsOneWidget,
      );

      // Persistence failure keeps selection and leaves records unchanged.
      await harness.db.customStatement(
        "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
        "WHEN OLD.is_favorite <> NEW.is_favorite "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await _startSelection(tester);
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(
        find.text('Could not update the selected anime. Please try again.'),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '1 selected');
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isTrue,
      );
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[beta.id], contains(defaultCollection.id));
      expect(memberships[beta.id], contains(seasonal.id));
      await harness.db.customStatement(
        'DROP TRIGGER IF EXISTS block_anime_update',
      );
    },
  );

  testWidgets(
    'bulk delete confirms safely, removes records and managed posters, and keeps files and other anime',
    (tester) async {
      final fixture = TestStorageFixture.create(
        'anime_library_home_delete_test_',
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

      await _pumpHome(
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
      await _tapKey(tester, const Key('home-delete-selected-button'));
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
      expect(find.textContaining('This cannot be undone.'), findsOneWidget);

      // Cancel changes nothing and keeps the selection.
      await _tapKey(tester, const Key('bulk-delete-cancel'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsNothing);
      expect(await animeRepo.getAnimeById(alpha.id), isNotNull);
      expect(alphaMainFile.existsSync(), isTrue);
      expect(alphaSeasonFile.existsSync(), isTrue);
      expect(thumbnails.deletedPaths, isEmpty);
      expect(fixture.snapshotDirectory(alphaFolder), alphaFolderSnapshot);
      expect(_selectionCount(tester), '1 selected');

      await _tapKey(tester, const Key('home-delete-selected-button'));
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      await _settle(tester);

      expect(find.text('1 anime deleted from the library.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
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
      expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
      expect(
        find.byKey(ValueKey('home-anime-card-${beta.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'bulk delete skips records removed while confirmation is open and keeps selection on failure',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      await _settle(tester);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');
      await _tapKey(tester, const Key('home-delete-selected-button'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsOneWidget);

      // The record disappears externally before the user confirms.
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
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      // Persistence failure keeps the record, files, and selection.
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
      await _tapKey(tester, const Key('home-delete-selected-button'));
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      expect(
        find.text('Could not delete the selected anime. Please try again.'),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '1 selected');
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(await harness.animeRepo.getAnimeById(gamma.id), isNotNull);
      expect(harness.fixture.snapshotDirectory(gammaFolder), gammaSnapshot);
      await harness.db.customStatement(
        'DROP TRIGGER IF EXISTS block_anime_delete',
      );
    },
  );

  testWidgets(
    'switching sidebar destination clears Home selection and preserves active tab',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);
      final container = _containerOf(tester);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');

      await _openRailDestination(tester, 'Anime');
      expect(container.read(homeSelectionProvider).selectionMode, isFalse);
      expect(container.read(homeSelectionProvider).selectedIds, isEmpty);

      await _openRailDestination(tester, 'Home');
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      expect(
        tester
            .widget<AnimePosterCard>(
              find.byKey(ValueKey('home-anime-card-${alpha.id}')),
            )
            .selected,
        isFalse,
      );

      // A custom collection stays active after returning, with Select available
      // in normal mode.
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      await _openRailDestination(tester, 'Anime');
      await _openRailDestination(tester, 'Home');
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
    },
  );

  testWidgets(
    'custom collection Select All, Clear Selection, pruning, and tab switches stay scoped to visible items',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final gamma = await _insertAnime(harness, 'Gamma Show');
      final delta = await _insertAnime(harness, 'Delta Show');
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [delta.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);
      await _startSelection(tester);
      expect(_selectionCount(tester), '0 selected');

      await _tapKey(tester, const Key('home-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      expect(_checkboxValue(tester, alpha.id), isTrue);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(_checkboxValue(tester, gamma.id), isTrue);
      expect(find.byKey(ValueKey('home-anime-card-${delta.id}')), findsNothing);

      await _tapKey(tester, const Key('home-clear-selection-button'));
      expect(_selectionCount(tester), '0 selected');
      expect(find.byKey(const Key('home-selection-count')), findsOneWidget);
      expect(_checkboxValue(tester, alpha.id), isFalse);

      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      expect(_selectionCount(tester), '2 selected');

      // Search prunes hidden selected IDs within the active custom collection.
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'beta',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, beta.id), isTrue);

      // Select All selects only currently visible filtered entries.
      await _tapKey(tester, const Key('home-select-all-button'));
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, beta.id), isTrue);

      // Clearing the search does not restore hidden selections.
      await _tapKey(tester, const Key('home-search-clear'));
      expect(_selectionCount(tester), '1 selected');
      expect(_checkboxValue(tester, alpha.id), isFalse);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(_checkboxValue(tester, gamma.id), isFalse);

      // Switching to another custom collection exits selection and starts normal.
      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${delta.id}')),
        findsNothing,
      );
      await _startSelection(tester);
      await _tapCard(tester, delta.id);
      expect(_selectionCount(tester), '1 selected');

      // Switching custom -> custom clears selection and active membership scope.
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      expect(
        find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
        findsNothing,
      );
      expect(
        tester
            .widget<AnimePosterCard>(
              find.byKey(ValueKey('home-anime-card-${alpha.id}')),
            )
            .selected,
        isFalse,
      );
      expect(find.byKey(ValueKey('home-anime-card-${delta.id}')), findsNothing);
      expect(
        find.byKey(ValueKey('home-anime-card-${beta.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'custom Remove from this collection removes only active membership and preserves library data, other collections, and files',
    (tester) async {
      final fixture = TestStorageFixture.create(
        'anime_library_home_custom_remove_test_',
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
      final gammaFolder = fixture.createAnimeFolder(
        'Gamma Show',
        files: const ['episode01.mkv'],
      );
      final alphaFolderSnapshot = fixture.snapshotDirectory(alphaFolder);
      final betaFolderSnapshot = fixture.snapshotDirectory(betaFolder);
      final gammaFolderSnapshot = fixture.snapshotDirectory(gammaFolder);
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
          isFavorite: false,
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
      final gamma = await animeRepo.insertAnime(
        title: 'Gamma Show',
        folderPath: gammaFolder.path,
        isFavorite: true,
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

      final seasonal = await homeRepo.createCollection('Seasonal');
      final archive = await homeRepo.createCollection('Archive');
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id],
        addCollectionIds: [archive.id],
      );
      final defaultCollection = (await homeRepo.getCollections()).firstWhere(
        (collection) => collection.isDefault,
      );

      final beforeAlpha = (await animeRepo.getAnimeById(alpha.id))!;
      final beforeBeta = (await animeRepo.getAnimeById(beta.id))!;
      final beforeGamma = (await animeRepo.getAnimeById(gamma.id))!;
      final categoryCountBefore =
          (await db
                  .customSelect('SELECT COUNT(*) AS count FROM anime_category')
                  .getSingle())
              .read<int>('count');
      final episodeGroupCountBefore =
          (await db
                  .customSelect('SELECT COUNT(*) AS count FROM episode_group')
                  .getSingle())
              .read<int>('count');

      await _pumpHome(
        tester,
        database: db,
        fixture: fixture,
        overrides: [
          thumbnailStorageServiceProvider.overrideWithValue(thumbnails),
        ],
      );
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);

      // Select all three, then hide Beta and Gamma with search: only Alpha is effective.
      await _startSelection(tester);
      await _tapKey(tester, const Key('home-select-all-button'));
      expect(_selectionCount(tester), '3 selected');
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');

      await _tapKey(tester, const Key('home-remove-from-collection-button'));
      await _settle(tester);
      expect(find.text('1 anime removed from Seasonal.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      await _closeSnackBar(tester);
      await _tapKey(tester, const Key('home-clear-search-and-filters'));

      // Only Alpha's Seasonal membership was removed; other collections stay.
      var memberships = await homeRepo.getMemberships();
      expect(memberships[alpha.id], isNot(contains(seasonal.id)));
      expect(
        memberships[alpha.id],
        containsAll([defaultCollection.id, archive.id]),
      );
      expect(memberships[beta.id], containsAll([seasonal.id, archive.id]));
      expect(memberships[beta.id], isNot(contains(defaultCollection.id)));
      expect(
        memberships[gamma.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      expect(_cardTitles(tester), ['Beta Show', 'Gamma Show']);

      // Library records, favourite status, updatedAt, categories, episodes,
      // posters, files, and source snapshots are untouched.
      final afterAlpha = (await animeRepo.getAnimeById(alpha.id))!;
      final afterBeta = (await animeRepo.getAnimeById(beta.id))!;
      final afterGamma = (await animeRepo.getAnimeById(gamma.id))!;
      expect(afterAlpha.isFavorite, isTrue);
      expect(afterAlpha.updatedAt, beforeAlpha.updatedAt);
      expect(afterBeta.isFavorite, isFalse);
      expect(afterBeta.updatedAt, beforeBeta.updatedAt);
      expect(afterGamma.isFavorite, isTrue);
      expect(afterGamma.updatedAt, beforeGamma.updatedAt);
      expect(
        (await db
                .customSelect('SELECT COUNT(*) AS count FROM anime_category')
                .getSingle())
            .read<int>('count'),
        categoryCountBefore,
      );
      expect(
        (await db
                .customSelect('SELECT COUNT(*) AS count FROM episode_group')
                .getSingle())
            .read<int>('count'),
        episodeGroupCountBefore,
      );
      expect(thumbnails.deletedPaths, isEmpty);
      for (final file in [
        alphaMainFile,
        alphaSeasonFile,
        betaMainFile,
        betaSeasonFile,
      ]) {
        expect(file.existsSync(), isTrue);
      }
      expect(fixture.snapshotDirectory(alphaFolder), alphaFolderSnapshot);
      expect(fixture.snapshotDirectory(betaFolder), betaFolderSnapshot);
      expect(fixture.snapshotDirectory(gammaFolder), gammaFolderSnapshot);
      for (final entry in sourceSnapshots.entries) {
        expect(File(entry.key).readAsBytesSync(), entry.value);
      }

      // Failure keeps selection and membership.
      await db.customStatement(
        "CREATE TRIGGER block_home_membership_delete BEFORE DELETE ON anime_home_tab "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await _startSelection(tester);
      await _tapCard(tester, gamma.id);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('home-remove-from-collection-button'));
      expect(find.text('Could not update collections.'), findsOneWidget);
      expect(_selectionCount(tester), '1 selected');
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(_checkboxValue(tester, gamma.id), isTrue);
      memberships = await homeRepo.getMemberships();
      expect(
        memberships[gamma.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );
      expect(thumbnails.deletedPaths, isEmpty);
      expect(fixture.snapshotDirectory(gammaFolder), gammaFolderSnapshot);
      await db.customStatement(
        'DROP TRIGGER IF EXISTS block_home_membership_delete',
      );
    },
  );

  testWidgets(
    'custom Add to collections reuses the assignments dialog and preserves active membership',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [beta.id],
        addCollectionIds: [archive.id],
      );
      await _settle(tester);

      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapKey(tester, const Key('home-add-to-collections-button'));
      expect(
        find.byKey(const Key('assign-collections-dialog')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('assign-collections-count')))
            .data,
        '1 anime selected',
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('assign-collections-dialog')),
          matching: find.text('Default'),
        ),
        findsNothing,
      );
      final seasonalTile = find.byKey(
        ValueKey('assign-collection-checkbox-${seasonal.id}'),
      );
      final archiveTile = find.byKey(
        ValueKey('assign-collection-checkbox-${archive.id}'),
      );
      expect(tester.widget<CheckboxListTile>(seasonalTile).value, isTrue);
      expect(tester.widget<CheckboxListTile>(archiveTile).value, isFalse);

      // Cancel keeps membership and selection unchanged.
      await _tapKey(tester, const Key('assign-collections-cancel'));
      expect(find.byKey(const Key('assign-collections-dialog')), findsNothing);
      expect(_selectionCount(tester), '1 selected');
      var memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], contains(seasonal.id));
      expect(memberships[alpha.id], isNot(contains(archive.id)));

      // Add to Archive while keeping Seasonal membership.
      await _tapKey(tester, const Key('home-add-to-collections-button'));
      final archiveTileAgain = find.byKey(
        ValueKey('assign-collection-checkbox-${archive.id}'),
      );
      await tester.tap(archiveTileAgain);
      await tester.pumpAndSettle();
      expect(tester.widget<CheckboxListTile>(archiveTileAgain).value, isTrue);
      await _tapKey(tester, const Key('assign-collections-confirm'));
      await _settle(tester);
      expect(find.text('Collections updated.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], containsAll([seasonal.id, archive.id]));
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((collection) => collection.isDefault);
      expect(memberships[alpha.id], contains(defaultCollection.id));
      await _closeSnackBar(tester);

      // The active Seasonal view still shows Alpha; Archive also shows Alpha.
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
      await _selectTab(tester, ValueKey('home-collection-tab-${archive.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show']);
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'custom Favourite and Unfavourite update flags and Default membership while preserving custom memberships and respecting hidden selections',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: false);
      final gamma = await _insertAnime(harness, 'Gamma Show', favorite: false);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      final archive = await harness.homeRepo.createCollection('Archive');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id, gamma.id],
        addCollectionIds: [seasonal.id],
      );
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id],
        addCollectionIds: [archive.id],
      );
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((collection) => collection.isDefault);
      await _settle(tester);

      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);

      // Unfavourite from the custom collection: only Alpha changes.
      await _startSelection(tester);
      await _tapKey(tester, const Key('home-select-all-button'));
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(find.text('1 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);

      var memberships = await harness.homeRepo.getMemberships();
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isFalse,
      );
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isFalse,
      );
      expect(
        (await harness.animeRepo.getAnimeById(gamma.id))!.isFavorite,
        isFalse,
      );
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(memberships[alpha.id], containsAll([seasonal.id, archive.id]));
      expect(memberships[beta.id], containsAll([seasonal.id, archive.id]));
      expect(memberships[gamma.id], contains(seasonal.id));
      // All records remain visible in the active custom collection.
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show', 'Gamma Show']);

      // Favourite from custom adds Default membership and keeps custom ones.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapKey(tester, const Key('home-favourite-selected-button'));
      expect(find.text('2 anime added to favourites.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);
      memberships = await harness.homeRepo.getMemberships();
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isTrue,
      );
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isTrue,
      );
      expect(
        (await harness.animeRepo.getAnimeById(gamma.id))!.isFavorite,
        isFalse,
      );
      expect(
        memberships[alpha.id],
        containsAll([defaultCollection.id, seasonal.id, archive.id]),
      );
      expect(
        memberships[beta.id],
        containsAll([defaultCollection.id, seasonal.id, archive.id]),
      );
      expect(memberships[gamma.id], isNot(contains(defaultCollection.id)));

      // Hidden selected items are excluded from custom bulk unfavourite.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await tester.enterText(
        find.byKey(const Key('home-search-field')),
        'alpha',
      );
      await tester.pumpAndSettle();
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(find.text('1 anime removed from favourites.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      await _closeSnackBar(tester);
      memberships = await harness.homeRepo.getMemberships();
      expect(
        (await harness.animeRepo.getAnimeById(alpha.id))!.isFavorite,
        isFalse,
      );
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isTrue,
      );
      expect(memberships[alpha.id], isNot(contains(defaultCollection.id)));
      expect(memberships[alpha.id], containsAll([seasonal.id, archive.id]));
      expect(memberships[beta.id], contains(defaultCollection.id));
      await _tapKey(tester, const Key('home-search-clear'));

      // Persistence failure on a custom collection keeps selection and memberships.
      await harness.db.customStatement(
        "CREATE TRIGGER block_custom_anime_update BEFORE UPDATE ON anime "
        "WHEN OLD.is_favorite <> NEW.is_favorite "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await _startSelection(tester);
      await _tapCard(tester, beta.id);
      await _tapKey(tester, const Key('home-unfavourite-selected-button'));
      expect(
        find.text('Could not update the selected anime. Please try again.'),
        findsOneWidget,
      );
      expect(_selectionCount(tester), '1 selected');
      expect(find.byKey(const Key('home-select-button')), findsNothing);
      expect(_checkboxValue(tester, beta.id), isTrue);
      expect(
        (await harness.animeRepo.getAnimeById(beta.id))!.isFavorite,
        isTrue,
      );
      memberships = await harness.homeRepo.getMemberships();
      expect(
        memberships[beta.id],
        containsAll([defaultCollection.id, seasonal.id, archive.id]),
      );
      await harness.db.customStatement(
        'DROP TRIGGER IF EXISTS block_custom_anime_update',
      );
    },
  );

  testWidgets(
    'custom Delete from Library confirms safely, removes records and managed posters, and keeps files and other members',
    (tester) async {
      final fixture = TestStorageFixture.create(
        'anime_library_home_custom_delete_test_',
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

      final seasonal = await homeRepo.createCollection('Seasonal');
      final archive = await homeRepo.createCollection('Archive');
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id],
        addCollectionIds: [seasonal.id],
      );
      await homeRepo.applyCollectionChanges(
        animeIds: [alpha.id, beta.id],
        addCollectionIds: [archive.id],
      );

      await _pumpHome(
        tester,
        database: db,
        fixture: fixture,
        overrides: [
          thumbnailStorageServiceProvider.overrideWithValue(thumbnails),
        ],
      );
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      expect(_cardTitles(tester), ['Alpha Show', 'Beta Show']);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      expect(find.text('Delete from Library'), findsOneWidget);
      expect(find.text('Remove from this collection'), findsOneWidget);
      expect(_selectionCount(tester), '1 selected');
      await _tapKey(tester, const Key('home-delete-selected-button'));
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
      expect(find.textContaining('This cannot be undone.'), findsOneWidget);

      // Cancel changes nothing and keeps the selection.
      await _tapKey(tester, const Key('bulk-delete-cancel'));
      expect(find.byKey(const Key('bulk-delete-anime-dialog')), findsNothing);
      expect(await animeRepo.getAnimeById(alpha.id), isNotNull);
      expect(alphaMainFile.existsSync(), isTrue);
      expect(alphaSeasonFile.existsSync(), isTrue);
      expect(thumbnails.deletedPaths, isEmpty);
      expect(fixture.snapshotDirectory(alphaFolder), alphaFolderSnapshot);
      expect(_selectionCount(tester), '1 selected');

      await _tapKey(tester, const Key('home-delete-selected-button'));
      await _tapKey(tester, const Key('bulk-delete-confirm'));
      await _settle(tester);

      expect(find.text('1 anime deleted from the library.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
      expect(find.byKey(const Key('home-select-button')), findsOneWidget);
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
      expect(homeLinks.read<int>('count'), 3);
      final memberships = await homeRepo.getMemberships();
      expect(memberships.containsKey(alpha.id), isFalse);
      expect(memberships[beta.id], containsAll([seasonal.id, archive.id]));
      expect(_cardTitles(tester), ['Beta Show']);
    },
  );

  testWidgets(
    'compact window uses icon buttons with tooltips and preserves Home actions',
    (tester) async {
      final harness = await _pumpHome(
        tester,
        viewSize: const Size(700, 1000),
      );
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      await _insertAnime(harness, 'Gamma Show', favorite: true);
      final seasonal = await harness.homeRepo.createCollection('Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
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
        'home-add-to-collections-button': 'Add to collections',
        'home-remove-from-home-button': 'Remove from Home',
        'home-selection-clear': 'Done',
        'home-select-all-button': 'Select All',
        'home-clear-selection-button': 'Clear Selection',
        'home-favourite-selected-button': 'Favourite selected',
        'home-unfavourite-selected-button': 'Unfavourite selected',
        'home-delete-selected-button': 'Delete from Library',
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

      // Disabled states are preserved in the compact bar.
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('home-remove-from-home-button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('home-clear-selection-button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('home-select-all-button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('home-selection-clear')))
            .onPressed,
        isNotNull,
      );

      // Compact callbacks still drive selection.
      await _tapKey(tester, const Key('home-select-all-button'));
      expect(_selectionCount(tester), '2 selected');
      final removeHome = find.byKey(const Key('home-remove-from-home-button'));
      expect(tester.widget<IconButton>(removeHome).onPressed, isNotNull);
      expect(
        tester.widget<IconButton>(removeHome).color,
        Theme.of(tester.element(removeHome)).colorScheme.error,
      );
      await _tapKey(tester, const Key('home-clear-selection-button'));
      expect(_selectionCount(tester), '0 selected');
      await _tapKey(tester, const Key('home-selection-clear'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);

      // Custom collections keep their distinct remove action in compact mode.
      await _selectTab(tester, ValueKey('home-collection-tab-${seasonal.id}'));
      await _startSelection(tester);
      expect(
        find.byKey(const Key('home-remove-from-collection-button')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('home-remove-from-home-button')),
        findsNothing,
      );
      final removeCollection = find.byKey(
        const Key('home-remove-from-collection-button'),
      );
      expect(
        tester.widget<IconButton>(removeCollection).tooltip,
        'Remove from this collection',
      );
      expect(tester.widget<IconButton>(removeCollection).onPressed, isNull);

      await _tapCard(tester, alpha.id);
      expect(_selectionCount(tester), '1 selected');
      expect(
        tester.widget<IconButton>(removeCollection).onPressed,
        isNotNull,
      );
      expect(tester.widget<IconButton>(removeCollection).color, isNull);
      await _tapKey(tester, const Key('home-selection-clear'));
      expect(find.byKey(const Key('home-selection-count')), findsNothing);
    },
  );
}

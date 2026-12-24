import 'dart:async';

import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/core/storage/storage_paths_provider.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_detail/anime_detail_page.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:anime_library/features/library/library_providers.dart';
import 'package:anime_library/shared/widgets/anime_poster_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> openAnimePage(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Anime'),
    ),
  );
  await tester.pumpAndSettle();
}

List<String> cardTitles(WidgetTester tester) {
  return [
    for (final card in tester.widgetList<AnimePosterCard>(
      find.byType(AnimePosterCard),
    ))
      card.anime.title,
  ];
}

ProviderContainer containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(tester.element(find.byType(LibraryPage)));
}

Future<AnimeRecord> insertAnime(
  AppDatabase db,
  TestStorageFixture fixture, {
  required String title,
  String? folderPath,
  String? thumbnailPath,
  String watchStatus = WatchStatusValues.none,
  bool isFavorite = false,
  int? videoCount,
  int? episodeCurrent,
  int? episodeTotal,
}) {
  final folder =
      folderPath ?? fixture.createAnimeFolder(title.replaceAll(' ', '-')).path;
  return AnimeRepository(db).insertAnime(
    title: title,
    folderPath: folder,
    thumbnailPath: thumbnailPath,
    watchStatus: watchStatus,
    isFavorite: isFavorite,
    videoCount: videoCount,
    episodeCurrent: episodeCurrent,
    episodeTotal: episodeTotal,
  );
}

class _FailingSortSettingsRepository extends SettingsRepository {
  _FailingSortSettingsRepository(super.db);

  @override
  Future<void> setLibrarySort(LibrarySortOption option) async {
    throw const PersistenceException('Could not save the setting.');
  }
}

void main() {
  late TestStorageFixture fixture;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_page_test_');
  });

  tearDown(() {
    fixture.dispose();
  });

  testWidgets('shows the empty state and opens the Add anime form', (
    tester,
  ) async {
    await setLargeView(tester);
    await pumpTestApp(
      tester,
      database: createTestDatabase(),
      storagePaths: fixture.storagePaths,
    );
    await openAnimePage(tester);

    expect(find.text('Your library is empty'), findsOneWidget);
    expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
    expect(find.byKey(const Key('empty-add-anime-button')), findsOneWidget);
    expect(find.byKey(const Key('library-grid')), findsNothing);

    await tester.tap(find.byKey(const Key('add-anime-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeFormPage), findsOneWidget);
    expect(find.text('Add anime'), findsOneWidget);
  });

  testWidgets('renders the poster grid with indicators and result counts', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final favourite = await insertAnime(
      db,
      fixture,
      title: 'Frieren',
      watchStatus: WatchStatusValues.watching,
      isFavorite: true,
      episodeCurrent: 3,
      episodeTotal: 12,
    );
    final noEpisodes = await insertAnime(
      db,
      fixture,
      title: 'Bocchi the Rock',
      watchStatus: WatchStatusValues.completed,
      videoCount: 0,
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(find.byKey(const Key('library-grid')), findsOneWidget);
    expect(cardTitles(tester), ['Bocchi the Rock', 'Frieren']);
    expect(find.byKey(const Key('library-result-count')), findsOneWidget);
    expect(find.text('2 of 2 anime'), findsOneWidget);

    expect(find.byKey(ValueKey('anime-card-${favourite.id}')), findsOneWidget);
    expect(
      find.byKey(ValueKey('favourite-indicator-${favourite.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('watch-status-indicator-${favourite.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('poster-placeholder-${favourite.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('no-episodes-chip-${noEpisodes.id}')),
      findsOneWidget,
    );
    expect(find.text('Watching \u00B7 3 / 12 episodes'), findsOneWidget);
    expect(find.byKey(const Key('library-refresh-folders')), findsOneWidget);
  });

  testWidgets('tapping a card opens the detail page and back keeps state', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final alpha = await insertAnime(db, fixture, title: 'Alpha');
    await insertAnime(db, fixture, title: 'Beta');

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'Alpha',
    );
    await tester.pumpAndSettle();
    expect(cardTitles(tester), ['Alpha']);

    await tester.tap(find.byKey(ValueKey('anime-card-${alpha.id}')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeDetailPage), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('detail-title'))).data,
      'Alpha',
    );

    await tester.tap(find.byKey(const Key('detail-back-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeDetailPage), findsNothing);
    expect(cardTitles(tester), ['Alpha']);
    final field = tester.widget<TextField>(
      find.byKey(const Key('library-search-field')),
    );
    expect(field.controller!.text, 'Alpha');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('suppresses the no-episodes chip only for missing folders', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final existsFolder = fixture.createAnimeFolder('Exists Zero');
    final missingFolder = fixture.createAnimeFolder('Missing Zero');
    final unknownFolder = fixture.createAnimeFolder('Unknown Zero');
    final exists = await insertAnime(
      db,
      fixture,
      title: 'Exists Zero',
      folderPath: existsFolder.path,
      videoCount: 0,
    );
    final missing = await insertAnime(
      db,
      fixture,
      title: 'Missing Zero',
      folderPath: missingFolder.path,
      videoCount: 0,
    );
    final unknown = await insertAnime(
      db,
      fixture,
      title: 'Unknown Zero',
      folderPath: unknownFolder.path,
      videoCount: 0,
    );
    final statuses = StaticFolderStatusService(
      statusByPath: {
        normalizeFolderStatusPath(existsFolder.path): FolderAvailability.exists,
        normalizeFolderStatusPath(missingFolder.path):
            FolderAvailability.missing,
        normalizeFolderStatusPath(unknownFolder.path):
            FolderAvailability.unknown,
      },
    );

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: statuses,
    );
    await openAnimePage(tester);

    expect(
      find.byKey(ValueKey('missing-folder-chip-${missing.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('no-episodes-chip-${missing.id}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('no-episodes-chip-${exists.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('missing-folder-chip-${exists.id}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('no-episodes-chip-${unknown.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('missing-folder-chip-${unknown.id}')),
      findsNothing,
    );
  });

  testWidgets('wires stored posters into the grid without placeholders', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final poster = fixture.writeTinyPng(
      p.join('userdata', 'thumbnails', '1_poster.png'),
    );
    final anime = await insertAnime(
      db,
      fixture,
      title: 'With Poster',
      thumbnailPath: 'thumbnails/1_poster.png',
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    final card = tester.widget<AnimePosterCard>(
      find.byKey(ValueKey('anime-card-${anime.id}')),
    );
    expect(card.posterPath, poster.path);
    expect(
      find.descendant(
        of: find.byKey(ValueKey('anime-card-${anime.id}')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('poster-placeholder-${anime.id}')),
      findsNothing,
    );
  });

  testWidgets('search narrows results and the no-results state clears it', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await insertAnime(db, fixture, title: 'Frieren');
    await insertAnime(db, fixture, title: 'Bocchi the Rock');

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      '  ROCK ',
    );
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Bocchi the Rock']);
    expect(find.text('1 of 2 anime'), findsOneWidget);
    expect(find.byKey(const Key('library-search-clear')), findsOneWidget);

    await tester.tap(find.byKey(const Key('library-search-clear')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Bocchi the Rock', 'Frieren']);
    expect(find.text('2 of 2 anime'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'no such title',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('library-grid')), findsNothing);
    expect(find.text('No anime match your search'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clear-search-and-filters-button')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Bocchi the Rock', 'Frieren']);
    final field = tester.widget<TextField>(
      find.byKey(const Key('library-search-field')),
    );
    expect(field.controller!.text, isEmpty);
  });

  testWidgets('category filters apply from the dialog and clear from chips', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final categoryRepository = CategoryRepository(db);
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    final alpha = await insertAnime(db, fixture, title: 'Alpha');
    final zeta = await insertAnime(db, fixture, title: 'Zeta');
    await AnimeRepository(db).setCategoriesForAnime(alpha.id, [action.id]);
    await AnimeRepository(db).setCategoriesForAnime(zeta.id, [drama.id]);

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.tap(find.byKey(const Key('library-filters-button')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Only anime with a completed scan that found no video files can match.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('filter-no-episodes-switch')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('filter-category-${action.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('filter-dialog-done')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Alpha']);
    expect(find.text('1 of 2 anime'), findsOneWidget);
    expect(
      find.byKey(ValueKey('filter-chip-category-${action.id}')),
      findsOneWidget,
    );
    expect(find.text('Filters (1)'), findsOneWidget);
    expect(find.byKey(const Key('library-filters-active-dot')), findsOneWidget);

    await tester.tap(find.byKey(const Key('library-clear-filters')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Alpha', 'Zeta']);
    expect(
      find.byKey(ValueKey('filter-chip-category-${action.id}')),
      findsNothing,
    );
    expect(find.text('Filters'), findsOneWidget);
  });

  testWidgets('combines search with status and favourite filters', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await insertAnime(
      db,
      fixture,
      title: 'Alpha',
      watchStatus: WatchStatusValues.watching,
      isFavorite: true,
    );
    await insertAnime(
      db,
      fixture,
      title: 'Beta',
      watchStatus: WatchStatusValues.watching,
    );
    await insertAnime(
      db,
      fixture,
      title: 'Gamma',
      watchStatus: WatchStatusValues.completed,
      isFavorite: true,
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.tap(find.byKey(const Key('library-filters-button')));
    await tester.pumpAndSettle();

    final statusChip = find.byKey(const ValueKey('filter-status-watching'));
    await tester.ensureVisible(statusChip);
    await tester.pumpAndSettle();
    await tester.tap(statusChip);
    await tester.pumpAndSettle();

    final favouritesSwitch = find.byKey(const Key('filter-favorites-switch'));
    await tester.ensureVisible(favouritesSwitch);
    await tester.pumpAndSettle();
    await tester.tap(favouritesSwitch);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('filter-dialog-done')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Alpha']);
    expect(find.text('1 of 3 anime'), findsOneWidget);
    expect(find.text('Filters (2)'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('filter-chip-status-watching')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('filter-chip-favorites')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'ALP',
    );
    await tester.pumpAndSettle();
    expect(cardTitles(tester), ['Alpha']);

    await tester.enterText(
      find.byKey(const Key('library-search-field')),
      'zeta',
    );
    await tester.pumpAndSettle();
    expect(find.text('No anime match your search'), findsOneWidget);

    await tester.tap(find.byKey(const Key('clear-search-and-filters-button')));
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Alpha', 'Beta', 'Gamma']);
    expect(find.text('3 of 3 anime'), findsOneWidget);
  });

  testWidgets('sorts from the menu and persists the preference', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await insertAnime(db, fixture, title: 'Alpha');
    await insertAnime(db, fixture, title: 'Zeta');

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(cardTitles(tester), ['Alpha', 'Zeta']);

    await tester.tap(find.byKey(const Key('library-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('library-sort-option-titleDesc')),
    );
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Zeta', 'Alpha']);
    expect(
      await SettingsRepository(db).getLibrarySort(),
      LibrarySortOption.titleDesc,
    );
  });

  testWidgets('loads the persisted sort preference on startup', (tester) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await SettingsRepository(db).setLibrarySort(LibrarySortOption.titleDesc);
    await insertAnime(db, fixture, title: 'Alpha');
    await insertAnime(db, fixture, title: 'Zeta');

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(cardTitles(tester), ['Zeta', 'Alpha']);
    expect(find.text('Title Z\u2013A'), findsOneWidget);
  });

  testWidgets('reverts the sort and reports a persistence failure', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await insertAnime(db, fixture, title: 'Alpha');
    await insertAnime(db, fixture, title: 'Zeta');

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [
        settingsRepositoryProvider.overrideWithValue(
          _FailingSortSettingsRepository(db),
        ),
      ],
    );
    await openAnimePage(tester);

    await tester.tap(find.byKey(const Key('library-sort-menu')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('library-sort-option-titleDesc')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Could not save the setting.'), findsOneWidget);
    expect(cardTitles(tester), ['Alpha', 'Zeta']);
    expect(find.text('Title A\u2013Z'), findsOneWidget);
  });

  testWidgets('renders all three folder states and filters missing folders', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final existsFolder = fixture.createAnimeFolder('Exists');
    final missingFolder = fixture.createAnimeFolder('Missing');
    final unknownFolder = fixture.createAnimeFolder('Unknown');
    final exists = await insertAnime(
      db,
      fixture,
      title: 'Exists',
      folderPath: existsFolder.path,
    );
    final missing = await insertAnime(
      db,
      fixture,
      title: 'Missing',
      folderPath: missingFolder.path,
    );
    final unknown = await insertAnime(
      db,
      fixture,
      title: 'Unknown',
      folderPath: unknownFolder.path,
    );
    final statuses = StaticFolderStatusService(
      statusByPath: {
        normalizeFolderStatusPath(existsFolder.path): FolderAvailability.exists,
        normalizeFolderStatusPath(missingFolder.path):
            FolderAvailability.missing,
        normalizeFolderStatusPath(unknownFolder.path):
            FolderAvailability.unknown,
      },
    );

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: statuses,
    );
    await openAnimePage(tester);

    expect(
      find.byKey(ValueKey('missing-folder-chip-${missing.id}')),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('missing-folder-chip-${exists.id}')),
      findsNothing,
    );
    expect(
      find.byKey(ValueKey('missing-folder-chip-${unknown.id}')),
      findsNothing,
    );
    expect(find.text('1 folder(s) could not be checked.'), findsOneWidget);

    containerOf(tester)
        .read(libraryFilterControllerProvider.notifier)
        .setMissingFolderOnly(true);
    await tester.pumpAndSettle();

    expect(cardTitles(tester), ['Missing']);
    expect(find.byKey(const Key('filter-chip-missing-folder')), findsOneWidget);
    expect(find.text('1 of 3 anime'), findsOneWidget);
  });

  testWidgets('grid stays usable while a bounded folder check runs', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    await insertAnime(db, fixture, title: 'Frieren');
    final controlled = ControlledFolderStatusService();

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: controlled,
    );
    await openAnimePage(tester);

    expect(cardTitles(tester), ['Frieren']);
    expect(controlled.callCount, 1);
    expect(controlled.maxConcurrentChecks, 1);
    expect(controlled.hasPendingCheck, isTrue);

    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('library-refresh-folders')))
          .onPressed,
      isNull,
    );

    await tester.tap(find.byKey(const Key('library-filters-button')));
    await tester.pumpAndSettle();

    final missingSwitch = tester.widget<SwitchListTile>(
      find.byKey(const Key('filter-missing-folder-switch')),
    );
    expect(missingSwitch.onChanged, isNull);
    expect(find.text('Checking folders\u2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-dialog-close')));
    await tester.pumpAndSettle();

    controlled.completeAll();
    await tester.pumpAndSettle();

    expect(
      containerOf(tester).read(folderAvailabilityProvider).hasCompletedCheck,
      isTrue,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('library-refresh-folders')))
          .onPressed,
      isNotNull,
    );

    await tester.tap(find.byKey(const Key('library-refresh-folders')));
    await tester.pumpAndSettle();

    expect(controlled.callCount, 2);
    expect(controlled.maxConcurrentChecks, 1);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('library-refresh-folders')))
          .onPressed,
      isNull,
    );

    controlled.completeAll();
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('library-refresh-folders')))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('opens Edit from the card overflow menu', (tester) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Frieren',
      watchStatus: WatchStatusValues.watching,
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.tap(find.byKey(ValueKey('anime-menu-${anime.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('anime-menu-edit-${anime.id}')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeFormPage), findsOneWidget);
    expect(find.text('Edit anime'), findsOneWidget);
    final titleField = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(const Key('anime-title-field')),
        matching: find.byType(EditableText),
      ),
    );
    expect(titleField.controller.text, 'Frieren');
  });

  testWidgets(
    'delete confirmation preserves files on cancel and cleans up on confirm',
    (tester) async {
      await setLargeView(tester);
      final db = createTestDatabase();
      final animeRepository = AnimeRepository(db);
      final category = await CategoryRepository(db).createCategory('Action');
      final folder = fixture.createAnimeFolder(
        'DeleteMe',
        files: ['episode01.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      final posterFile = fixture.writeTinyPng(
        p.join('userdata', 'thumbnails', '1_poster.png'),
      );
      final thumbnails = SyncThumbnailStorage(fixture.storagePaths);
      final anime = await animeRepository.insertAnime(
        title: 'Delete Me',
        folderPath: folder.path,
        thumbnailPath: 'thumbnails/1_poster.png',
      );
      await animeRepository.setCategoriesForAnime(anime.id, [category.id]);

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        overrides: [
          thumbnailStorageServiceProvider.overrideWithValue(thumbnails),
        ],
      );
      await openAnimePage(tester);

      await tester.tap(find.byKey(ValueKey('anime-menu-${anime.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('anime-menu-delete-${anime.id}')));
      await tester.pumpAndSettle();

      expect(find.text('Delete anime?'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.textContaining('Delete Me'),
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'Only removes it from the library. Your files are not deleted.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('copied poster'), findsOneWidget);
      expect(
        find.textContaining(
          'original anime folder and its files remain untouched',
        ),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();

      expect(await animeRepository.getAnimeById(anime.id), isNotNull);
      expect(posterFile.existsSync(), isTrue);
      expect(find.text('Delete Me'), findsOneWidget);
      expect(thumbnails.deletedPaths, isEmpty);

      await tester.tap(find.byKey(ValueKey('anime-menu-${anime.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('anime-menu-delete-${anime.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
      await tester.pumpAndSettle();

      expect(thumbnails.deletedPaths, ['thumbnails/1_poster.png']);
      expect(await animeRepository.getAnimeById(anime.id), isNull);
      final linkCount = await db
          .customSelect('SELECT COUNT(*) AS count FROM anime_category')
          .getSingle();
      expect(linkCount.read<int>('count'), 0);
      expect(posterFile.existsSync(), isFalse);
      expect(fixture.snapshotDirectory(folder), folderSnapshot);
      expect(find.text('Your library is empty'), findsOneWidget);
      expect(find.text('Anime removed from library.'), findsOneWidget);
    },
  );

  testWidgets('delete failure keeps the record and poster', (tester) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final animeRepository = AnimeRepository(db);
    final folder = fixture.createAnimeFolder('Protected');
    final posterFile = fixture.writeTinyPng(
      p.join('userdata', 'thumbnails', 'safe_poster.png'),
    );
    final anime = await animeRepository.insertAnime(
      title: 'Protected Show',
      folderPath: folder.path,
      thumbnailPath: 'thumbnails/safe_poster.png',
    );
    await db.customStatement(
      "CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    await tester.tap(find.byKey(ValueKey('anime-menu-${anime.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('anime-menu-delete-${anime.id}')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
    await tester.pumpAndSettle();

    expect(find.text('Could not delete the anime record.'), findsOneWidget);
    expect(await animeRepository.getAnimeById(anime.id), isNotNull);
    expect(posterFile.existsSync(), isTrue);
    expect(find.text('Protected Show'), findsOneWidget);
  });

  testWidgets('shows a stream error with a working retry action', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    var shouldFail = true;
    var attempts = 0;
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [
        libraryEntriesProvider.overrideWith((ref) {
          attempts++;
          if (shouldFail) {
            return Stream<List<AnimeLibraryEntry>>.error(
              const PersistenceException('Could not load anime records.'),
            );
          }
          return Stream<List<AnimeLibraryEntry>>.value(const []);
        }),
      ],
    );
    await openAnimePage(tester);

    expect(find.text('Could not load anime records.'), findsOneWidget);
    final attemptsBeforeRetry = attempts;
    shouldFail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();

    expect(attempts, greaterThan(attemptsBeforeRetry));
    expect(find.text('Could not load anime records.'), findsNothing);
    expect(find.text('Your library is empty'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows the watched/total progress chip from episode rows', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Frieren',
      videoCount: 3,
    );
    final episodes = EpisodeRepository(db);
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: [
        for (final name in ['episode01.mp4', 'episode02.mp4', 'episode03.mp4'])
          ScannedEpisodeFile(
            relPath: name,
            fileName: name,
            fileSize: 100,
            groupKey: '',
          ),
      ],
      scannedAt: DateTime.utc(2026, 1, 2),
    );
    final rows = await episodes.getOrderedEpisodes(anime.id);
    await episodes.setEpisodeWatched(
      animeId: anime.id,
      episodeId: rows.first.id,
      watched: true,
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(
      find.byKey(ValueKey('episode-progress-chip-${anime.id}')),
      findsOneWidget,
    );
    expect(find.text('1/3'), findsOneWidget);
    expect(
      find.byKey(ValueKey('episode-progress-bar-${anime.id}')),
      findsOneWidget,
    );
  });

  testWidgets('shows the static loading grid while the stream is pending', (
    tester,
  ) async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final controller = StreamController<List<AnimeLibraryEntry>>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          storagePathsProvider.overrideWithValue(fixture.storagePaths),
          folderStatusServiceProvider.overrideWithValue(
            defaultTestFolderStatusService,
          ),
          libraryEntriesProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MaterialApp(home: LibraryPage()),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('library-loading-grid')), findsOneWidget);
    expect(find.byKey(const Key('library-grid')), findsNothing);
    expect(
      tester
          .widget<TextField>(find.byKey(const Key('library-search-field')))
          .enabled,
      isFalse,
    );

    controller.add(const []);
    await tester.pumpAndSettle();

    expect(find.text('Your library is empty'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

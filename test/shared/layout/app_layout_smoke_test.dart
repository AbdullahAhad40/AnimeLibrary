import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/features/anime_detail/anime_detail_page.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/home/home_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:anime_library/features/more/about_page.dart';
import 'package:anime_library/features/more/backup_page.dart';
import 'package:anime_library/features/more/categories_page.dart';
import 'package:anime_library/features/more/more_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:anime_library/features/stats/statistics_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

typedef _RouteCheck = ({String route, Type page, String? markerKey});

Future<AnimeRecord> _seedLibrary(
  AppDatabase db,
  TestStorageFixture fixture,
) async {
  final animeRepository = AnimeRepository(db);
  final episodeRepository = EpisodeRepository(db);
  final categories = CategoryRepository(db);
  final action = await categories.createCategory('Action');
  final drama = await categories.createCategory('Drama');

  final favouriteFolder = fixture.createAnimeFolder(
    'Favourite Show',
    files: const ['episode01.mp4', 'episode02.mp4'],
  );
  final favourite = await animeRepository.insertAnime(
    title: 'Favourite Show',
    folderPath: favouriteFolder.path,
    description:
        'A longer description used to exercise wrapping inside the detail '
        'pane across narrow, medium and wide window sizes.',
    watchStatus: WatchStatusValues.watching,
    isFavorite: true,
    episodeCurrent: 1,
    episodeTotal: 2,
    videoCount: 2,
    lastScannedAt: DateTime.utc(2026, 6, 1),
  );
  await animeRepository.setCategoriesForAnime(favourite.id, [
    action.id,
    drama.id,
  ]);
  await episodeRepository.applyScanResult(
    animeId: favourite.id,
    expectedFolderPath: favourite.folderPath,
    files: const [
      ScannedEpisodeFile(
        relPath: 'episode01.mp4',
        fileName: 'episode01.mp4',
        fileSize: 4,
        groupKey: '',
      ),
      ScannedEpisodeFile(
        relPath: 'episode02.mp4',
        fileName: 'episode02.mp4',
        fileSize: 4,
        groupKey: '',
      ),
    ],
    scannedAt: DateTime.utc(2026, 6, 1),
  );
  final episodes = await episodeRepository.getOrderedEpisodes(favourite.id);
  await episodeRepository.saveProgress(
    episodeId: episodes.first.id,
    positionMs: 30000,
    durationMs: 120000,
    thresholdPercent: 90,
  );

  final secondFolder = fixture.createAnimeFolder(
    'Second Show',
    files: const ['episode01.mp4'],
  );
  final second = await animeRepository.insertAnime(
    title: 'Second Show With A Rather Long Title For Wrapping',
    folderPath: secondFolder.path,
    watchStatus: WatchStatusValues.completed,
    episodeCurrent: 1,
    episodeTotal: 1,
    videoCount: 1,
    lastScannedAt: DateTime.utc(2026, 6, 2),
  );
  await episodeRepository.applyScanResult(
    animeId: second.id,
    expectedFolderPath: second.folderPath,
    files: const [
      ScannedEpisodeFile(
        relPath: 'episode01.mp4',
        fileName: 'episode01.mp4',
        fileSize: 4,
        groupKey: '',
      ),
    ],
    scannedAt: DateTime.utc(2026, 6, 2),
  );
  return favourite;
}

List<_RouteCheck> _routeChecks(AnimeRecord anime) {
  return [
    (route: AppRoutes.home, page: HomePage, markerKey: 'home-collection-tabs'),
    (route: AppRoutes.anime, page: LibraryPage, markerKey: null),
    (route: AppRoutes.animeNew, page: AnimeFormPage, markerKey: null),
    (
      route: AppRoutes.animeEdit(anime.id),
      page: AnimeFormPage,
      markerKey: null,
    ),
    (
      route: AppRoutes.animeDetail(anime.id),
      page: AnimeDetailPage,
      markerKey: 'detail-title',
    ),
    (route: AppRoutes.more, page: MorePage, markerKey: 'more-row-settings'),
    (
      route: AppRoutes.moreCategories,
      page: CategoriesPage,
      markerKey: 'categories-helper',
    ),
    (route: AppRoutes.moreStats, page: StatisticsPage, markerKey: null),
    (route: AppRoutes.moreBackup, page: BackupPage, markerKey: null),
    (route: AppRoutes.moreSettings, page: SettingsPage, markerKey: null),
    (route: AppRoutes.moreAbout, page: AboutPage, markerKey: 'about-version'),
  ];
}

void main() {
  const sizes = <String, Size>{
    'narrow 600px': Size(600, 800),
    'medium 900px': Size(900, 900),
    'wide 1400px': Size(1400, 1000),
  };

  for (final entry in sizes.entries) {
    testWidgets('shared pages render without overflow at ${entry.key}', (
      tester,
    ) async {
      tester.view.physicalSize = entry.value;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final fixture = TestStorageFixture.create('anime_library_layout_test_');
      addTearDown(fixture.dispose);
      final db = createTestDatabase();
      final anime = await _seedLibrary(db, fixture);
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
      );
      expect(tester.takeException(), isNull);

      final router = ProviderScope.containerOf(
        tester.element(find.byType(AnimeLibraryApp)),
      ).read(routerProvider);

      for (final check in _routeChecks(anime)) {
        router.go(check.route);
        await tester.pumpAndSettle();
        final exception = tester.takeException();
        expect(
          exception,
          isNull,
          reason: '${check.route} at ${entry.key} threw $exception',
        );
        expect(
          find.byType(check.page),
          findsOneWidget,
          reason: '${check.route} should show ${check.page}',
        );
        if (check.markerKey != null) {
          expect(
            find.byKey(Key(check.markerKey!)),
            findsOneWidget,
            reason: '${check.route} should show ${check.markerKey}',
          );
        }
      }
      expect(tester.takeException(), isNull);
    });
  }
}

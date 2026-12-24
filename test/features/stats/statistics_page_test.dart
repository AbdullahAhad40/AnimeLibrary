import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/features/stats/statistics_page.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> insertEpisode(
  AppDatabase db, {
  required int animeId,
  required String fileName,
  required double number,
  int? durationMs,
  int positionMs = 0,
  bool isWatched = false,
}) {
  return db
      .into(db.episodeTable)
      .insert(
        EpisodeTableCompanion.insert(
          animeId: animeId,
          relPath: fileName,
          fileName: fileName,
          episodeNumber: Value(number),
          durationMs: Value(durationMs),
          positionMs: Value(positionMs),
          isWatched: Value(isWatched),
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
}

String statValue(WidgetTester tester, String key) {
  return tester
      .widgetList<Text>(
        find.descendant(of: find.byKey(Key(key)), matching: find.byType(Text)),
      )
      .first
      .data!;
}

Future<void> openStatistics(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('More'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('more-row-stats')));
  await tester.pumpAndSettle();
  expect(find.byType(StatisticsPage), findsOneWidget);
}

void main() {
  testWidgets('Statistics shows library, episode, time, and list sections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fixture = TestStorageFixture.create('anime_library_stats_page_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    final animeRepository = AnimeRepository(db);
    final categoryRepository = CategoryRepository(db);

    final frierenFolder = fixture.createAnimeFolder('Frieren');
    final bebopFolder = fixture.createAnimeFolder('Bebop');
    final frieren = await animeRepository.insertAnime(
      title: 'Frieren',
      folderPath: frierenFolder.path,
      isFavorite: true,
      watchStatus: WatchStatusValues.watching,
      videoCount: 3,
    );
    final bebop = await animeRepository.insertAnime(
      title: 'Cowboy Bebop',
      folderPath: bebopFolder.path,
      watchStatus: WatchStatusValues.completed,
      videoCount: 2,
    );

    await insertEpisode(
      db,
      animeId: frieren.id,
      fileName: 'E01.mp4',
      number: 1,
      durationMs: 3600000,
      isWatched: true,
    );
    await insertEpisode(
      db,
      animeId: frieren.id,
      fileName: 'E02.mp4',
      number: 2,
      durationMs: 3600000,
      positionMs: 1800000,
    );
    await insertEpisode(
      db,
      animeId: frieren.id,
      fileName: 'E03.mp4',
      number: 3,
      durationMs: 3600000,
      isWatched: true,
    );
    await insertEpisode(
      db,
      animeId: bebop.id,
      fileName: 'E01.mp4',
      number: 1,
      durationMs: 3600000,
      isWatched: true,
    );
    await insertEpisode(
      db,
      animeId: bebop.id,
      fileName: 'E02.mp4',
      number: 2,
      durationMs: 3600000,
    );

    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    await animeRepository.setCategoriesForAnime(frieren.id, [
      action.id,
      drama.id,
    ]);
    await animeRepository.setCategoriesForAnime(bebop.id, [action.id]);
    await db
        .into(db.homeTabTable)
        .insert(HomeTabTableCompanion.insert(name: 'Favourites'));

    File(fixture.databaseFilePath).writeAsBytesSync(List.filled(2048, 0));
    File(p.join(fixture.thumbnailsDirectory, 'a.png'))
        .writeAsBytesSync(List.filled(2048, 0));
    File(p.join(fixture.thumbnailsDirectory, 'b.png'))
        .writeAsBytesSync(List.filled(1024, 0));

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(
        statusByPath: {
          normalizeFolderStatusPath(bebopFolder.path):
              FolderAvailability.missing,
        },
      ),
    );
    await openStatistics(tester);

    expect(statValue(tester, 'stat-total-anime'), '2');
    expect(statValue(tester, 'stat-favourites'), '1');
    expect(statValue(tester, 'stat-watching'), '1');
    expect(statValue(tester, 'stat-completed'), '1');
    expect(statValue(tester, 'stat-dropped'), '0');
    expect(statValue(tester, 'stat-no-status'), '0');
    expect(statValue(tester, 'stat-folders-missing'), '1');
    expect(statValue(tester, 'stat-anime-no-episodes'), '0');

    expect(statValue(tester, 'stat-total-episodes'), '5');
    expect(statValue(tester, 'stat-watched-episodes'), '3');
    expect(statValue(tester, 'stat-in-progress-episodes'), '1');
    expect(statValue(tester, 'stat-unwatched-episodes'), '1');
    expect(statValue(tester, 'stat-percent-watched'), '60%');

    expect(statValue(tester, 'stat-time-watched'), '3h 30m');
    expect(statValue(tester, 'stat-runtime-played'), '5h');

    expect(statValue(tester, 'stat-categories'), '2');
    expect(statValue(tester, 'stat-home-tabs'), '2');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stat-category-Action')),
        matching: find.text('2'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('stat-category-Drama')),
        matching: find.text('1'),
      ),
      findsOneWidget,
    );

    expect(find.text('1. Frieren'), findsOneWidget);
    expect(find.text('2. Cowboy Bebop'), findsOneWidget);

    expect(statValue(tester, 'stat-database-size'), '2 KB');
    expect(statValue(tester, 'stat-thumbnails'), '2 · 3 KB');

    // Refreshing recomputes after the library changed.
    await animeRepository.insertAnime(
      title: 'New Show',
      folderPath: fixture.createAnimeFolder('New Show').path,
    );
    await tester.tap(find.byKey(const Key('stats-refresh-button')));
    await tester.pumpAndSettle();
    expect(statValue(tester, 'stat-total-anime'), '3');
  });

  testWidgets('Statistics skips the missing-folder count when checks are off', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fixture = TestStorageFixture.create('anime_library_stats_gate_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    await SettingsRepository(db).setCheckFoldersAtStartup(false);
    final folder = fixture.createAnimeFolder('Offline');
    await AnimeRepository(db)
        .insertAnime(title: 'Offline', folderPath: folder.path);

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(
        statusByPath: {
          normalizeFolderStatusPath(folder.path): FolderAvailability.missing,
        },
      ),
    );
    await openStatistics(tester);

    expect(statValue(tester, 'stat-folders-missing'), '0');
    expect(statValue(tester, 'stat-total-anime'), '1');
  });
}

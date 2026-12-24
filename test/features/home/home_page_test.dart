import 'dart:io';

import 'package:anime_library/core/services/file_open_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/features/player/player_engine.dart';
import 'package:anime_library/features/player/player_page.dart';
import 'package:anime_library/features/player/player_window_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_file_open_service.dart';
import '../../helpers/fake_player_engine.dart';
import '../../helpers/fake_player_window_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

ScannedEpisodeFile _scanned(String relPath, {int size = 4}) {
  final normalized = relPath.replaceAll('\\', '/');
  final parts = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: parts.last,
    fileSize: size,
    groupKey: parts.length > 1 ? parts.first : '',
  );
}

typedef HomeScene = ({
  AppDatabase db,
  AnimeRecord anime,
  List<EpisodeRecord> episodes,
  Directory folder,
  FakePlayerEngine engine,
});

/// Seeds one anime with real tiny episode files, applies [setup], then pumps
/// the full app on the Home route with a fake player engine.
Future<HomeScene> _pumpHomeScene(
  WidgetTester tester, {
  List<String> files = const <String>['episode01.mp4', 'episode02.mp4'],
  Future<void> Function(
    AppDatabase db,
    AnimeRecord anime,
    List<EpisodeRecord> episodes,
  )?
  setup,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final fixture = TestStorageFixture.create('anime_library_home_test_');
  addTearDown(fixture.dispose);

  final db = createTestDatabase();
  final folder = fixture.createAnimeFolder('Continue Show', files: files);
  final anime = await AnimeRepository(db)
      .insertAnime(title: 'Player Show', folderPath: folder.path);
  final repository = EpisodeRepository(db);
  await repository.applyScanResult(
    animeId: anime.id,
    expectedFolderPath: anime.folderPath,
    files: [for (final relPath in files) _scanned(relPath)],
    scannedAt: DateTime.utc(2026, 6, 1),
  );
  final episodes = await repository.getOrderedEpisodes(anime.id);
  if (setup != null) {
    await setup(db, anime, episodes);
  }

  final engine = FakePlayerEngine();
  await pumpTestApp(
    tester,
    database: db,
    storagePaths: fixture.storagePaths,
    overrides: [
      playerEngineFactoryProvider.overrideWithValue(() => engine),
      playerWindowServiceProvider.overrideWithValue(FakePlayerWindowService()),
      fileOpenServiceProvider.overrideWithValue(FakeFileOpenService()),
    ],
  );

  return (
    db: db,
    anime: anime,
    episodes: episodes,
    folder: folder,
    engine: engine,
  );
}

Future<void> _disposePlayer(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('hides the Continue Watching row when nothing was played', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final fixture = TestStorageFixture.create('anime_library_home_test_');
    addTearDown(fixture.dispose);

    await pumpTestApp(
      tester,
      database: createTestDatabase(),
      storagePaths: fixture.storagePaths,
    );

    expect(find.byKey(const Key('continue-watching-row')), findsNothing);
    expect(find.text('Continue Watching'), findsNothing);
    expect(find.text('No favourites yet'), findsOneWidget);
  });

  testWidgets('shows an in-progress anime and resumes it in the player', (
    tester,
  ) async {
    final scene = await _pumpHomeScene(
      tester,
      setup: (db, anime, episodes) async {
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 30000,
          durationMs: 120000,
          thresholdPercent: 90,
        );
      },
    );

    expect(find.byKey(const Key('continue-watching-row')), findsOneWidget);
    expect(find.text('Continue Watching'), findsOneWidget);
    expect(find.text('Player Show'), findsOneWidget);
    expect(find.text('Main \u00B7 Episode 1'), findsOneWidget);
    final progress = tester.widget<LinearProgressIndicator>(
      find.byKey(
        ValueKey('continue-watching-progress-${scene.episodes[0].id}'),
      ),
    );
    expect(progress.value, closeTo(0.25, 0.0001));

    await tester.tap(
      find.byKey(ValueKey('continue-watching-card-${scene.anime.id}')),
    );
    await tester.pumpAndSettle();

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(scene.engine.openedPaths, [
      p.join(scene.folder.path, 'episode01.mp4'),
    ]);
    expect(scene.engine.openStarts.single, const Duration(seconds: 30));
    await _disposePlayer(tester);
  });

  testWidgets('updates the row live when playback finishes an episode', (
    tester,
  ) async {
    final scene = await _pumpHomeScene(
      tester,
      setup: (db, anime, episodes) async {
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 30000,
          durationMs: 100000,
          thresholdPercent: 90,
        );
      },
    );

    expect(find.text('Main \u00B7 Episode 1'), findsOneWidget);
    expect(find.text('Main \u00B7 Episode 2'), findsNothing);

    // Crossing the watched threshold flips the row to the next episode.
    await EpisodeRepository(scene.db).saveProgress(
      episodeId: scene.episodes[0].id,
      positionMs: 95000,
      durationMs: 100000,
      thresholdPercent: 90,
    );
    await tester.pumpAndSettle();

    expect(find.text('Main \u00B7 Episode 1'), findsNothing);
    expect(find.text('Main \u00B7 Episode 2'), findsOneWidget);
  });
}

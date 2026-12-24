import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> _setView(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

ProviderContainer _containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(AnimeLibraryApp)),
  );
}

Future<void> _openDetail(WidgetTester tester, int animeId) async {
  _containerOf(tester).read(routerProvider).go(AppRoutes.animeDetail(animeId));
  await tester.pumpAndSettle();
}

Future<AnimeRecord> _seedAnime(
  AppDatabase db,
  TestStorageFixture fixture, {
  int episodeCount = 30,
}) async {
  final files = [
    for (var i = 1; i <= episodeCount; i++)
      'episode${i.toString().padLeft(2, '0')}.mp4',
  ];
  final folder = fixture.createAnimeFolder('Detail Show', files: files);
  final anime = await AnimeRepository(db).insertAnime(
    title: 'Detail Show',
    folderPath: folder.path,
    description: 'A show used for layout checks.',
    watchStatus: WatchStatusValues.watching,
    isFavorite: true,
    episodeCurrent: 1,
    episodeTotal: episodeCount,
    videoCount: episodeCount,
    lastScannedAt: DateTime.utc(2026, 6, 1),
  );
  await EpisodeRepository(db).applyScanResult(
    animeId: anime.id,
    expectedFolderPath: anime.folderPath,
    files: [
      for (final file in files)
        ScannedEpisodeFile(
          relPath: file,
          fileName: file,
          fileSize: 4,
          groupKey: '',
        ),
    ],
    scannedAt: DateTime.utc(2026, 6, 1),
  );
  return anime;
}

ScrollableState _scrollableInside(WidgetTester tester, Key key) {
  return tester.state<ScrollableState>(
    find
        .descendant(of: find.byKey(key), matching: find.byType(Scrollable))
        .first,
  );
}

void main() {
  late TestStorageFixture fixture;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_detail_layout_test_');
  });

  tearDown(() {
    fixture.dispose();
  });

  Future<AnimeRecord> pumpDetail(
    WidgetTester tester, {
    required Size size,
  }) async {
    await _setView(tester, size);
    final db = createTestDatabase();
    final anime = await _seedAnime(db, fixture);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(),
    );
    await _openDetail(tester, anime.id);
    return anime;
  }

  for (final width in [1280.0, 1920.0]) {
    testWidgets(
      'wide detail at ${width.toInt()}px shows two panes capped at 1600px',
      (tester) async {
        await pumpDetail(tester, size: Size(width, 900));
        expect(tester.takeException(), isNull);

        expect(find.byKey(const Key('detail-info-pane')), findsOneWidget);
        expect(find.byKey(const Key('detail-episodes-pane')), findsOneWidget);
        expect(find.byKey(const Key('detail-narrow-scroll')), findsNothing);
        expect(find.byKey(const Key('detail-title')), findsOneWidget);
        expect(find.byKey(const Key('detail-poster')), findsOneWidget);
        expect(find.byKey(const Key('episode-counts')), findsOneWidget);

        final infoRect = tester.getRect(
          find.byKey(const Key('detail-info-pane')),
        );
        final episodesRect = tester.getRect(
          find.byKey(const Key('detail-episodes-pane')),
        );
        expect(infoRect.width, closeTo(408, 0.01));
        expect(infoRect.right, lessThanOrEqualTo(episodesRect.left));
        expect(infoRect.top, closeTo(episodesRect.top, 0.01));
        expect(episodesRect.bottom, closeTo(infoRect.bottom, 0.01));
        final combinedWidth = episodesRect.right - infoRect.left;
        expect(combinedWidth, lessThanOrEqualTo(1600.01));
        // The two panes together always fill the available content width
        // (up to the 1600px cap) instead of leaving a narrow column.
        expect(combinedWidth, greaterThan(width < 1700 ? 1000 : 1599));

        // Each pane scrolls independently.
        final infoScroll = _scrollableInside(
          tester,
          const Key('detail-info-pane'),
        );
        final episodesScroll = _scrollableInside(
          tester,
          const Key('detail-episodes-pane'),
        );
        expect(infoScroll.position.pixels, 0);
        expect(episodesScroll.position.maxScrollExtent, greaterThan(0));

        final titleTopBefore = tester
            .getTopLeft(find.byKey(const Key('detail-title')))
            .dy;
        await tester.drag(
          find.byKey(const Key('detail-episodes-pane')),
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        expect(episodesScroll.position.pixels, greaterThan(0));
        expect(infoScroll.position.pixels, 0);
        expect(
          tester.getTopLeft(find.byKey(const Key('detail-title'))).dy,
          closeTo(titleTopBefore, 0.01),
        );

        // Scrolling the info pane leaves the episode list position untouched.
        final episodesOffset = episodesScroll.position.pixels;
        await tester.drag(
          find.byKey(const Key('detail-info-pane')),
          const Offset(0, -200),
        );
        await tester.pumpAndSettle();
        expect(infoScroll.position.pixels, greaterThan(0));
        expect(episodesScroll.position.pixels, closeTo(episodesOffset, 0.01));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('narrow detail at 900px stacks info and episodes in one scroll', (
    tester,
  ) async {
    await pumpDetail(tester, size: const Size(900, 900));
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('detail-narrow-scroll')), findsOneWidget);
    expect(find.byKey(const Key('detail-info-pane')), findsNothing);
    expect(find.byKey(const Key('detail-episodes-pane')), findsNothing);
    expect(find.byKey(const Key('detail-title')), findsOneWidget);
    expect(find.byKey(const Key('detail-poster')), findsOneWidget);
    expect(find.byKey(const Key('detail-episode-progress')), findsOneWidget);

    final narrowScroll = _scrollableInside(
      tester,
      const Key('detail-narrow-scroll'),
    );
    expect(narrowScroll.position.maxScrollExtent, greaterThan(0));

    // The episode section is reachable by scrolling the single page.
    await tester.scrollUntilVisible(
      find.byKey(const Key('episode-counts')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('detail-narrow-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('episode-counts')), findsOneWidget);
    expect(narrowScroll.position.pixels, greaterThan(0));
    expect(tester.takeException(), isNull);
  });

  testWidgets('wide detail keeps favourite status inside the info pane', (
    tester,
  ) async {
    // Regression: long favourite labels must not overflow the 408px pane.
    await pumpDetail(tester, size: const Size(1280, 900));
    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byKey(const Key('detail-info-pane')),
        matching: find.byKey(const Key('detail-favourite-status')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('detail-favourite-toggle')), findsOneWidget);
  });

  testWidgets('boundary just below 1000px halves the panes to one column', (
    tester,
  ) async {
    // Window width 1000 leaves less than 1000px inside the shell, so the
    // detail page uses the stacked narrow layout.
    await pumpDetail(tester, size: const Size(1000, 900));
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('detail-narrow-scroll')), findsOneWidget);
    expect(find.byKey(const Key('detail-info-pane')), findsNothing);
  });
}

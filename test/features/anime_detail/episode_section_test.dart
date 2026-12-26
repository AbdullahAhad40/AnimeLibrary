import 'dart:io';

import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/core/services/file_open_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_file_open_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

Future<void> setView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

ProviderContainer containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(AnimeLibraryApp)),
  );
}

Future<void> openDetail(WidgetTester tester, int animeId) async {
  containerOf(tester).read(routerProvider).go(AppRoutes.animeDetail(animeId));
  await tester.pumpAndSettle();
}

ScannedEpisodeFile file(String relPath, {int size = 1000}) {
  final normalized = relPath.replaceAll('\\', '/');
  final parts = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: parts.last,
    fileSize: size,
    groupKey: parts.length > 1 ? parts.first : '',
  );
}

Future<AnimeRecord> seedAnime(
  AppDatabase db,
  List<ScannedEpisodeFile> files, {
  String name = 'show',
}) async {
  final folder = p.join(Directory.systemTemp.path, 'anime-library-ep-ui', name);
  final anime = await AnimeRepository(db)
      .insertAnime(title: 'Episode Show', folderPath: folder);
  await EpisodeRepository(db).applyScanResult(
    animeId: anime.id,
    expectedFolderPath: anime.folderPath,
    files: files,
    scannedAt: DateTime.utc(2026, 5, 1),
  );
  return anime;
}

Future<void> tapKey(
  WidgetTester tester,
  Key key, {
  int buttons = kPrimaryButton,
}) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder, buttons: buttons);
  await tester.pumpAndSettle();
}

Future<void> longPressKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.longPress(finder);
  await tester.pumpAndSettle();
}

Future<List<EpisodeRecord>> orderedEpisodes(AppDatabase db, int animeId) async {
  return EpisodeRepository(db).getOrderedEpisodes(animeId);
}

void main() {
  testWidgets(
    'shows counts, primary action, natural order, resume and missing without badges',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await seedAnime(db, [
        file('episode10.mp4', size: 3000),
        file('episode2.mp4', size: 2000),
        file('episode01.mp4', size: 1000),
        file('Bonus/NCOP1.mp4', size: 500),
      ]);
      final repository = EpisodeRepository(db);
      final rows = await repository.getOrderedEpisodes(anime.id);
      await repository.bulkSetWatched(
        animeId: anime.id,
        episodeIds: [rows[0].id],
        watched: true,
      );
      await repository.saveProgress(
        episodeId: rows[1].id,
        positionMs: 65000,
        durationMs: 300000,
        thresholdPercent: 90,
      );

      await pumpTestApp(tester, database: db);
      await openDetail(tester, anime.id);

      expect(
        tester.widget<Text>(find.byKey(const Key('episode-counts'))).data,
        'Watched 1 / 3',
      );
      // The last played episode is in progress, so Continue points at it.
      expect(
        tester
            .widget<Text>(
              find.descendant(
                of: find.byKey(const Key('episode-primary-action')),
                matching: find.byType(Text),
              ),
            )
            .data,
        'Continue · Main · Episode 2',
      );
      expect(find.byKey(Key('episode-row-${rows[0].id}')), findsOneWidget);
      for (final row in rows) {
        expect(find.byKey(Key('episode-badge-${row.id}')), findsNothing);
      }
      expect(find.text('E01'), findsNothing);
      expect(find.text('E02'), findsNothing);
      expect(find.text('E10'), findsNothing);

      // Filenames render correctly and start at the card border and padding
      // without a reserved leading badge slot.
      final firstRow = find.byKey(Key('episode-row-${rows[0].id}'));
      final firstTitle = find.descendant(
        of: firstRow,
        matching: find.text('episode01'),
      );
      expect(firstTitle, findsOneWidget);
      expect(
        tester.getTopLeft(firstTitle).dx - tester.getTopLeft(firstRow).dx,
        closeTo(11, 0.5),
      );
      expect(find.byKey(Key('episode-progress-${rows[1].id}')), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(Key('episode-resume-${rows[1].id}')))
            .data,
        '01:05',
      );
      // Two groups exist (root files and the Bonus subfolder).
      expect(find.byKey(const Key('episode-group-all')), findsOneWidget);
      expect(find.byKey(const Key('episode-group-chip-Bonus')), findsOneWidget);

      // Episode numbers follow natural order: 1, 2, 10.
      expect(
        rows
            .where((row) => row.groupKey.isEmpty)
            .map((row) => row.episodeNumber),
        [1, 2, 10],
      );
      final firstY = tester
          .getTopLeft(find.byKey(Key('episode-row-${rows[0].id}')))
          .dy;
      final secondY = tester
          .getTopLeft(find.byKey(Key('episode-row-${rows[1].id}')))
          .dy;
      final thirdY = tester
          .getTopLeft(find.byKey(Key('episode-row-${rows[2].id}')))
          .dy;
      expect(firstY, lessThan(secondY));
      expect(secondY, lessThan(thirdY));
    },
  );

  testWidgets('renders resolution-like filenames without any badge', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    const baseName = 'AnimePahe_Aldnoah_Zero_-_01_BD_1080p_FFF';
    final anime = await seedAnime(db, [file('$baseName.mp4')]);
    final rows = await orderedEpisodes(db, anime.id);

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);

    final rowFinder = find.byKey(Key('episode-row-${rows.single.id}'));
    expect(rowFinder, findsOneWidget);
    expect(find.byKey(Key('episode-badge-${rows.single.id}')), findsNothing);
    expect(find.text('1080'), findsNothing);
    expect(find.text('1080p'), findsNothing);

    final rowTexts = tester
        .widgetList<Text>(
          find.descendant(of: rowFinder, matching: find.byType(Text)),
        )
        .map((text) => text.data)
        .whereType<String>()
        .toList();
    expect(rowTexts, contains(baseName));
    expect(rowTexts, isNot(contains('1080')));
    expect(rowTexts, isNot(contains('1080p')));
    expect(rowTexts, isNot(contains('01')));

    final titleFinder = find.descendant(
      of: rowFinder,
      matching: find.text(baseName),
    );
    expect(
      tester.getTopLeft(titleFinder).dx - tester.getTopLeft(rowFinder).dx,
      closeTo(11, 0.5),
    );
  });

  testWidgets('toggles a single episode watched from the row', (tester) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [
      file('episode01.mp4'),
      file('episode02.mp4'),
    ]);
    final rows = await orderedEpisodes(db, anime.id);

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);

    await tapKey(tester, Key('episode-toggle-${rows[0].id}'));
    var after = await orderedEpisodes(db, anime.id);
    expect(after[0].isWatched, isTrue);
    expect(
      tester.widget<Text>(find.byKey(const Key('episode-counts'))).data,
      'Watched 1 / 2',
    );

    await tapKey(tester, Key('episode-toggle-${rows[0].id}'));
    after = await orderedEpisodes(db, anime.id);
    expect(after[0].isWatched, isFalse);
  });

  testWidgets(
    'long-press multi-select, select all, bulk mark watched, and undo',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await seedAnime(db, [
        file('episode01.mp4', size: 100),
        file('episode02.mp4', size: 200),
        file('episode03.mp4', size: 300),
        file('episode04.mp4', size: 400),
      ]);
      // Remove episode04 so its row becomes missing and cannot be selected.
      await EpisodeRepository(db).applyScanResult(
        animeId: anime.id,
        expectedFolderPath: anime.folderPath,
        files: [
          file('episode01.mp4', size: 100),
          file('episode02.mp4', size: 200),
          file('episode03.mp4', size: 300),
          file('episode04.mp4', size: 400),
          file('episode05.mp4', size: 500),
        ],
        scannedAt: DateTime.utc(2026, 5, 2),
      );
      await EpisodeRepository(db).applyScanResult(
        animeId: anime.id,
        expectedFolderPath: anime.folderPath,
        files: [
          file('episode01.mp4', size: 100),
          file('episode02.mp4', size: 200),
          file('episode03.mp4', size: 300),
          file('episode05.mp4', size: 500),
        ],
        scannedAt: DateTime.utc(2026, 5, 3),
      );
      final rows = await orderedEpisodes(db, anime.id);
      final missing = rows.firstWhere((row) => row.isMissing);
      expect(find.byKey(Key('episode-missing-${missing.id}')), findsNothing);

      await pumpTestApp(tester, database: db);
      await openDetail(tester, anime.id);
      expect(find.byKey(Key('episode-missing-${missing.id}')), findsOneWidget);

      await longPressKey(tester, Key('episode-row-${rows[0].id}'));
      expect(find.byKey(const Key('episode-selection-count')), findsOneWidget);
      expect(find.byKey(Key('episode-badge-${rows[0].id}')), findsNothing);
      expect(find.byIcon(Icons.check_box_rounded), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('episode-selection-count')))
            .data,
        '1 selected',
      );
      expect(find.byKey(const Key('episode-mark-watched')), findsOneWidget);

      // In selection mode, tapping a row toggles it instead of playing.
      await tapKey(tester, Key('episode-row-${rows[1].id}'));
      expect(
        tester
            .widget<Text>(find.byKey(const Key('episode-selection-count')))
            .data,
        '2 selected',
      );

      // Select all selects every non-missing visible row (4 rows).
      await tapKey(tester, const Key('episode-select-all'));
      expect(
        tester
            .widget<Text>(find.byKey(const Key('episode-selection-count')))
            .data,
        '4 selected',
      );

      // Invert leaves nothing selected, which exits selection mode.
      await tapKey(tester, const Key('episode-invert-selection'));
      expect(find.byKey(const Key('episode-selection-count')), findsNothing);

      // Select two rows again and mark them watched.
      await longPressKey(tester, Key('episode-row-${rows[0].id}'));
      await tapKey(tester, Key('episode-row-${rows[1].id}'));
      await tapKey(tester, const Key('episode-mark-watched'));

      var after = await orderedEpisodes(db, anime.id);
      expect(after[0].isWatched, isTrue);
      expect(after[1].isWatched, isTrue);
      expect(after[1].positionMs, 0);
      expect(find.text('2 episodes marked as watched'), findsOneWidget);
      // Selection mode exited after the bulk action.
      expect(find.byKey(const Key('episode-selection-count')), findsNothing);
      expect(
        tester.widget<Text>(find.byKey(const Key('episode-counts'))).data,
        'Watched 2 / 4',
      );

      // Undo restores the previous values.
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      after = await orderedEpisodes(db, anime.id);
      expect(after[0].isWatched, isFalse);
      expect(after[1].isWatched, isFalse);
      expect(
        tester.widget<Text>(find.byKey(const Key('episode-counts'))).data,
        'Watched 0 / 4',
      );
    },
  );

  testWidgets('right-click starts selection and mark unwatched updates rows', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [
      file('episode01.mp4'),
      file('episode02.mp4'),
    ]);
    final repository = EpisodeRepository(db);
    final rows = await orderedEpisodes(db, anime.id);
    await repository.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [rows[0].id, rows[1].id],
      watched: true,
    );

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);
    expect(
      tester.widget<Text>(find.byKey(const Key('episode-counts'))).data,
      'Watched 2 / 2',
    );

    await tapKey(
      tester,
      Key('episode-row-${rows[0].id}'),
      buttons: kSecondaryButton,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('episode-selection-count')))
          .data,
      '1 selected',
    );
    await tapKey(tester, const Key('episode-mark-unwatched'));
    final after = await orderedEpisodes(db, anime.id);
    expect(after[0].isWatched, isFalse);
    expect(after[1].isWatched, isTrue);
    expect(find.text('1 episode marked as unwatched'), findsOneWidget);
  });

  testWidgets('group chips, filter, and sort change the visible rows', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [
      file('Season 1/episode01.mp4'),
      file('Season 1/episode02.mp4'),
      file('Season 2/episode01.mp4'),
    ]);
    final repository = EpisodeRepository(db);
    final rows = await orderedEpisodes(db, anime.id);
    final season1First = rows.firstWhere(
      (row) => row.relPath == 'Season 1/episode01.mp4',
    );
    final season1Second = rows.firstWhere(
      (row) => row.relPath == 'Season 1/episode02.mp4',
    );
    final season2First = rows.firstWhere(
      (row) => row.relPath == 'Season 2/episode01.mp4',
    );
    await repository.bulkSetWatched(
      animeId: anime.id,
      episodeIds: [season1First.id],
      watched: true,
    );

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);

    expect(find.byKey(const Key('episode-group-all')), findsOneWidget);
    expect(
      find.byKey(const Key('episode-group-chip-Season 1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('episode-group-chip-Season 2')),
      findsOneWidget,
    );
    // Default chip is the first group: only Season 1 rows are visible.
    expect(find.byKey(Key('episode-row-${season1First.id}')), findsOneWidget);
    expect(find.byKey(Key('episode-row-${season1Second.id}')), findsOneWidget);
    expect(find.byKey(Key('episode-row-${season2First.id}')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('episode-visible-count'))).data,
      '2 episodes',
    );

    // Sort toggle reverses the row order.
    final firstYBefore = tester
        .getTopLeft(find.byKey(Key('episode-row-${season1First.id}')))
        .dy;
    final secondYBefore = tester
        .getTopLeft(find.byKey(Key('episode-row-${season1Second.id}')))
        .dy;
    expect(firstYBefore, lessThan(secondYBefore));
    await tapKey(tester, const Key('episode-sort-toggle'));
    final firstYAfter = tester
        .getTopLeft(find.byKey(Key('episode-row-${season1First.id}')))
        .dy;
    final secondYAfter = tester
        .getTopLeft(find.byKey(Key('episode-row-${season1Second.id}')))
        .dy;
    expect(secondYAfter, lessThan(firstYAfter));
    await tapKey(tester, const Key('episode-sort-toggle'));

    // Filter to watched rows within Season 1.
    await tapKey(tester, const Key('episode-filter-menu'));
    await tapKey(tester, const Key('episode-filter-watched'));
    expect(find.byKey(Key('episode-row-${season1First.id}')), findsOneWidget);
    expect(find.byKey(Key('episode-row-${season1Second.id}')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('episode-visible-count'))).data,
      '1 episode',
    );

    // Back to All filter, then the All chip shows every group.
    await tapKey(tester, const Key('episode-filter-menu'));
    await tapKey(tester, const Key('episode-filter-all'));
    await tapKey(tester, const Key('episode-group-all'));
    expect(find.byKey(Key('episode-row-${season2First.id}')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('episode-visible-count'))).data,
      '3 episodes',
    );
  });

  testWidgets('selection clears when the filter or group changes', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [
      file('Season 1/episode01.mp4'),
      file('Season 1/episode02.mp4'),
      file('Season 2/episode01.mp4'),
    ]);
    final rows = await orderedEpisodes(db, anime.id);

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);

    await longPressKey(tester, Key('episode-row-${rows[0].id}'));
    expect(find.byKey(const Key('episode-selection-count')), findsOneWidget);

    await tapKey(tester, const Key('episode-filter-menu'));
    await tapKey(tester, const Key('episode-filter-unwatched'));
    expect(find.byKey(const Key('episode-selection-count')), findsNothing);

    await longPressKey(tester, Key('episode-row-${rows[0].id}'));
    expect(find.byKey(const Key('episode-selection-count')), findsOneWidget);
    await tapKey(tester, const Key('episode-group-chip-Season 2'));
    expect(find.byKey(const Key('episode-selection-count')), findsNothing);

    // Close button also exits selection mode.
    await longPressKey(tester, Key('episode-row-${rows[2].id}'));
    await tapKey(tester, const Key('episode-selection-close'));
    expect(find.byKey(const Key('episode-selection-count')), findsNothing);
  });

  testWidgets('mark previous as watched and reset progress from More menu', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [
      file('episode01.mp4'),
      file('episode02.mp4'),
      file('episode03.mp4'),
    ]);
    final repository = EpisodeRepository(db);
    final rows = await orderedEpisodes(db, anime.id);
    await repository.saveProgress(
      episodeId: rows[2].id,
      positionMs: 30000,
      durationMs: 100000,
      thresholdPercent: 90,
    );

    await pumpTestApp(tester, database: db);
    await openDetail(tester, anime.id);

    // Mark previous as watched requires exactly one selected row.
    await longPressKey(tester, Key('episode-row-${rows[2].id}'));
    await tapKey(tester, const Key('episode-selection-more'));
    await tapKey(tester, const Key('episode-mark-previous'));
    var after = await orderedEpisodes(db, anime.id);
    expect(after[0].isWatched, isTrue);
    expect(after[1].isWatched, isTrue);
    expect(after[2].isWatched, isFalse);
    expect(find.byKey(const Key('episode-selection-count')), findsNothing);

    // Dismiss the snackbar so it does not cover the bottom action bar.
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    // Reset progress clears only the resume position.
    await longPressKey(tester, Key('episode-row-${rows[2].id}'));
    await tapKey(tester, const Key('episode-selection-more'));
    await tapKey(tester, const Key('episode-reset-selected-progress'));
    after = await orderedEpisodes(db, anime.id);
    expect(after[2].positionMs, 0);
    expect(after[2].isWatched, isFalse);
    expect(find.text('Progress reset for 1 episode'), findsOneWidget);
  });

  testWidgets('row menu opens externally and shows the file in Explorer', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await seedAnime(db, [file('episode01.mp4')]);
    final rows = await orderedEpisodes(db, anime.id);
    final fileOpen = FakeFileOpenService();

    await pumpTestApp(
      tester,
      database: db,
      overrides: [fileOpenServiceProvider.overrideWithValue(fileOpen)],
    );
    await openDetail(tester, anime.id);

    await tapKey(tester, Key('episode-menu-${rows[0].id}'));
    await tapKey(tester, Key('episode-menu-external-${rows[0].id}'));
    expect(fileOpen.openedWithDefaultPlayer, [
      p.joinAll([anime.folderPath, 'episode01.mp4']),
    ]);

    await tapKey(tester, Key('episode-menu-${rows[0].id}'));
    await tapKey(tester, Key('episode-menu-explorer-${rows[0].id}'));
    expect(fileOpen.shownInExplorer, [
      p.joinAll([anime.folderPath, 'episode01.mp4']),
    ]);
  });
}

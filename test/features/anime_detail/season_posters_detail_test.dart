import 'dart:io';

import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/core/services/file_picker_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/shared/widgets/anime_poster_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_file_picker.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> setView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1000);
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

ScannedEpisodeFile file(String relPath) {
  final normalized = relPath.replaceAll('\\', '/');
  final parts = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: parts.last,
    fileSize: 1000,
    groupKey: parts.length > 1 ? parts.first : '',
  );
}

File writeStoredThumbnail(TestStorageFixture fixture, String storedPath) {
  final file = File(fixture.storagePaths.thumbnailFilePath(storedPath));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(TestStorageFixture.tinyPngBytes);
  return file;
}

Future<AnimeRecord> seedAnime(
  AppDatabase db,
  TestStorageFixture fixture,
  List<ScannedEpisodeFile> files, {
  required String name,
  String? mainThumbnailPath,
}) async {
  final folder = fixture.createAnimeFolder(name).path;
  final anime = await AnimeRepository(db).insertAnime(
    title: 'Season Show',
    folderPath: folder,
    thumbnailPath: mainThumbnailPath,
  );
  await EpisodeRepository(db).applyScanResult(
    animeId: anime.id,
    expectedFolderPath: anime.folderPath,
    files: files,
    scannedAt: DateTime.utc(2026, 5, 1),
  );
  return anime;
}

Future<void> markLastPlayed(
  AppDatabase db,
  int animeId,
  String groupKey,
) async {
  final repository = EpisodeRepository(db);
  final episodes = await repository.getOrderedEpisodes(animeId);
  final episode = episodes.firstWhere((row) => row.groupKey == groupKey);
  await repository.saveProgress(
    episodeId: episode.id,
    positionMs: 1000,
    durationMs: 100000,
    thresholdPercent: 90,
  );
}

Future<void> tapKey(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String? detailPosterPath(WidgetTester tester) {
  final image = tester.widget<AnimePosterImage>(
    find.descendant(
      of: find.byKey(const Key('detail-poster')),
      matching: find.byType(AnimePosterImage),
    ),
  );
  return image.posterPath;
}

void main() {
  late TestStorageFixture fixture;
  late FakeAnimeFilePicker picker;
  late SyncThumbnailStorage thumbs;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_season_detail_test_');
    picker = FakeAnimeFilePicker();
    thumbs = SyncThumbnailStorage(fixture.storagePaths);
  });

  tearDown(() {
    fixture.dispose();
  });

  Future<void> pumpApp(WidgetTester tester, AppDatabase db) {
    return pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [
        animeFilePickerProvider.overrideWithValue(picker),
        thumbnailStorageServiceProvider.overrideWithValue(thumbs),
      ],
    );
  }

  testWidgets(
    'detail poster follows the selected season chip and falls back to the main poster',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await seedAnime(
        db,
        fixture,
        [file('episode01.mp4'), file('S01/S01E01.mp4'), file('S02/S02E01.mp4')],
        name: 'follow-chips',
        mainThumbnailPath: 'thumbnails/main.png',
      );
      final mainFile = writeStoredThumbnail(fixture, 'thumbnails/main.png');
      final seasonStored = 'thumbnails/${anime.id}_s_s01.png';
      final seasonFile = writeStoredThumbnail(fixture, seasonStored);
      await EpisodeRepository(db).setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'S01',
        storedRelativePath: seasonStored,
      );
      await markLastPlayed(db, anime.id, 'S01');

      await pumpApp(tester, db);
      await openDetail(tester, anime.id);

      final switcher = tester.widget<AnimatedSwitcher>(
        find.descendant(
          of: find.byKey(const Key('detail-poster')),
          matching: find.byType(AnimatedSwitcher),
        ),
      );
      expect(switcher.duration, const Duration(milliseconds: 200));
      // Default chip is the last played episode's group.
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('episode-group-chip-S01')))
            .selected,
        isTrue,
      );
      expect(detailPosterPath(tester), seasonFile.path);

      await tapKey(tester, const Key('episode-group-all'));
      expect(detailPosterPath(tester), mainFile.path);

      await tapKey(tester, const Key('episode-group-chip-main'));
      expect(detailPosterPath(tester), mainFile.path);

      await tapKey(tester, const Key('episode-group-chip-S01'));
      expect(detailPosterPath(tester), seasonFile.path);

      // S02 has no season poster, so it falls back to the main poster.
      await tapKey(tester, const Key('episode-group-chip-S02'));
      expect(detailPosterPath(tester), mainFile.path);
      expect(
        find.byKey(ValueKey('poster-placeholder-${anime.id}')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'missing season poster file falls back to the main poster or placeholder',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final withMain = await seedAnime(
        db,
        fixture,
        [file('S01/S01E01.mp4'), file('S02/S02E01.mp4')],
        name: 'missing-file-main',
        mainThumbnailPath: 'thumbnails/main.png',
      );
      final mainFile = writeStoredThumbnail(fixture, 'thumbnails/main.png');
      await EpisodeRepository(db).setGroupThumbnail(
        animeId: withMain.id,
        groupKey: 'S01',
        storedRelativePath: 'thumbnails/already-deleted.png',
      );
      await markLastPlayed(db, withMain.id, 'S01');

      final withoutMain = await seedAnime(db, fixture, [
        file('S01/S01E01.mp4'),
        file('S02/S02E01.mp4'),
      ], name: 'missing-file-none');
      await EpisodeRepository(db).setGroupThumbnail(
        animeId: withoutMain.id,
        groupKey: 'S01',
        storedRelativePath: 'thumbnails/already-deleted-2.png',
      );
      await markLastPlayed(db, withoutMain.id, 'S01');

      await pumpApp(tester, db);
      await openDetail(tester, withMain.id);
      expect(detailPosterPath(tester), mainFile.path);

      await openDetail(tester, withoutMain.id);
      expect(detailPosterPath(tester), isNull);
      expect(
        find.byKey(ValueKey('poster-placeholder-${withoutMain.id}')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('detail-poster')),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
    },
  );

  testWidgets(
    'inline season poster control appears only for subfolder chips and saves',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await seedAnime(
        db,
        fixture,
        [file('episode01.mp4'), file('S01/S01E01.mp4'), file('S02/S02E01.mp4')],
        name: 'inline-save',
        mainThumbnailPath: 'thumbnails/main.png',
      );
      writeStoredThumbnail(fixture, 'thumbnails/main.png');
      final source = fixture.writeTinyPng('sources/inline-s02.png');

      await pumpApp(tester, db);
      await openDetail(tester, anime.id);

      const editKey = Key('detail-season-poster-edit');
      // Default chip is Main: no season poster control.
      expect(find.byKey(editKey), findsNothing);
      await tapKey(tester, const Key('episode-group-all'));
      expect(find.byKey(editKey), findsNothing);

      await tapKey(tester, const Key('episode-group-chip-S02'));
      expect(find.byKey(editKey), findsOneWidget);

      // Cancelling the picker changes nothing.
      await tapKey(tester, editKey);
      expect(picker.imageCallCount, 1);
      expect(await EpisodeRepository(db).getGroupThumbnails(anime.id), isEmpty);

      picker.imageResults.add(source.path);
      await tapKey(tester, editKey);

      final stored = (await EpisodeRepository(db)
          .getGroupThumbnails(anime.id))['S02']!;
      expect(
        stored,
        matches(RegExp('^thumbnails/${anime.id}_s_[a-z0-9]{6}\\.png\$')),
      );
      final copied = File(fixture.storagePaths.thumbnailFilePath(stored));
      expect(copied.existsSync(), isTrue);
      expect(copied.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
      expect(
        detailPosterPath(tester),
        fixture.storagePaths.thumbnailFilePath(stored),
      );
      expect(find.text('Season poster updated.'), findsOneWidget);
      expect(source.existsSync(), isTrue);
      expect(fixture.listThumbnails().map((entity) => entity.path).toSet(), {
        fixture.storagePaths.thumbnailFilePath('thumbnails/main.png'),
        copied.path,
      });

      await tapKey(tester, const Key('episode-group-all'));
      expect(find.byKey(editKey), findsNothing);
      await tapKey(tester, const Key('episode-group-chip-main'));
      expect(find.byKey(editKey), findsNothing);
    },
  );

  testWidgets(
    'inline poster replacement deletes the old file and failed saves keep it',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await seedAnime(
        db,
        fixture,
        [file('S01/S01E01.mp4'), file('S02/S02E01.mp4')],
        name: 'inline-replace',
        mainThumbnailPath: 'thumbnails/main.png',
      );
      writeStoredThumbnail(fixture, 'thumbnails/main.png');
      final oldStored = 'thumbnails/${anime.id}_s_old001.png';
      final oldFile = writeStoredThumbnail(fixture, oldStored);
      await EpisodeRepository(db).setGroupThumbnail(
        animeId: anime.id,
        groupKey: 'S01',
        storedRelativePath: oldStored,
      );
      await markLastPlayed(db, anime.id, 'S01');
      final newSource = fixture.writeTinyPng('sources/replacement.png');

      await pumpApp(tester, db);
      await openDetail(tester, anime.id);
      const editKey = Key('detail-season-poster-edit');
      expect(find.byKey(editKey), findsOneWidget);

      picker.imageResults.add(newSource.path);
      await tapKey(tester, editKey);

      final replacedStored = (await EpisodeRepository(db)
          .getGroupThumbnails(anime.id))['S01']!;
      expect(replacedStored, isNot(oldStored));
      final replacedFile = File(
        fixture.storagePaths.thumbnailFilePath(replacedStored),
      );
      expect(replacedFile.existsSync(), isTrue);
      expect(oldFile.existsSync(), isFalse);
      expect(detailPosterPath(tester), replacedFile.path);
      expect(fixture.listThumbnails().map((entity) => entity.path).toSet(), {
        fixture.storagePaths.thumbnailFilePath('thumbnails/main.png'),
        replacedFile.path,
      });

      // A failing database update removes the new copy and keeps the old one.
      final failingSource = fixture.writeTinyPng('sources/failing.png');
      await db.customStatement(
        "CREATE TRIGGER block_group_update BEFORE UPDATE ON episode_group "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      picker.imageResults.add(failingSource.path);
      await tapKey(tester, editKey);

      expect(find.text('Could not save the season poster.'), findsOneWidget);
      expect(await EpisodeRepository(db).getGroupThumbnails(anime.id), {
        'S01': replacedStored,
      });
      expect(replacedFile.existsSync(), isTrue);
      expect(detailPosterPath(tester), replacedFile.path);
      expect(fixture.listThumbnails().map((entity) => entity.path).toSet(), {
        fixture.storagePaths.thumbnailFilePath('thumbnails/main.png'),
        replacedFile.path,
      });
      expect(failingSource.existsSync(), isTrue);
    },
  );
}

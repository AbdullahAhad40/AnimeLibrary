import 'dart:async';

import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/core/services/explorer_service.dart';
import 'package:anime_library/core/services/file_picker_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_detail/anime_detail_page.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:anime_library/features/library/library_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_explorer_service.dart';
import '../../helpers/fake_file_picker.dart';
import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> setView(
  WidgetTester tester, {
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

ProviderContainer containerOf(WidgetTester tester) {
  return ProviderScope.containerOf(
    tester.element(find.byType(AnimeLibraryApp)),
  );
}

Future<void> pumpFrames(WidgetTester tester, {int frames = 8}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 25));
  }
}

Future<void> openDetail(
  WidgetTester tester,
  int animeId, {
  bool settle = true,
}) async {
  containerOf(tester).read(routerProvider).go(AppRoutes.animeDetail(animeId));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await pumpFrames(tester);
  }
}

Future<AnimeRecord> insertAnime(
  AppDatabase db,
  TestStorageFixture fixture, {
  required String title,
  String? folderPath,
  String? thumbnailPath,
  String? description,
  String watchStatus = WatchStatusValues.none,
  bool isFavorite = false,
  int? videoCount,
  DateTime? lastScannedAt,
  int? episodeCurrent,
  int? episodeTotal,
}) {
  final folder =
      folderPath ?? fixture.createAnimeFolder(title.replaceAll(' ', '-')).path;
  return AnimeRepository(db).insertAnime(
    title: title,
    folderPath: folder,
    thumbnailPath: thumbnailPath,
    description: description,
    watchStatus: watchStatus,
    isFavorite: isFavorite,
    videoCount: videoCount,
    lastScannedAt: lastScannedAt,
    episodeCurrent: episodeCurrent,
    episodeTotal: episodeTotal,
  );
}

String? textOf(WidgetTester tester, Key key) {
  return tester.widget<Text>(find.byKey(key)).data;
}

void main() {
  late TestStorageFixture fixture;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_detail_page_test_');
  });

  tearDown(() {
    fixture.dispose();
  });

  testWidgets('renders anime identity, metadata, poster, and folder path', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Details Show');
    final poster = fixture.writeTinyPng(
      p.join('userdata', 'thumbnails', '1_poster.png'),
    );
    final categoryRepository = CategoryRepository(db);
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    await categoryRepository.createCategory('Comedy');
    final animeRepository = AnimeRepository(db);
    final scannedAt = DateTime.utc(2025, 3, 4, 5, 6);
    final anime = await animeRepository.insertAnime(
      title: 'Details Show',
      folderPath: folder.path,
      thumbnailPath: 'thumbnails/1_poster.png',
      description: '  A detailed description.  ',
      episodeCurrent: 3,
      episodeTotal: 12,
      watchStatus: WatchStatusValues.watching,
      isFavorite: true,
      videoCount: 5,
      lastScannedAt: scannedAt,
    );
    await animeRepository.setCategoriesForAnime(anime.id, [
      drama.id,
      action.id,
    ]);
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.scanned(5),
    );
    final picker = FakeAnimeFilePicker();
    final thumbs = SyncThumbnailStorage(fixture.storagePaths);

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(),
      folderScanService: scanFake,
      explorerService: FakeExplorerService(),
      overrides: [
        animeFilePickerProvider.overrideWithValue(picker),
        thumbnailStorageServiceProvider.overrideWithValue(thumbs),
      ],
    );
    await openDetail(tester, anime.id);

    expect(find.byType(AnimeDetailPage), findsOneWidget);
    expect(textOf(tester, const Key('detail-title')), 'Details Show');
    expect(find.text('Anime details'), findsNothing);
    expect(textOf(tester, const Key('detail-watch-status')), 'Watching');
    expect(textOf(tester, const Key('detail-favourite-status')), 'Favourite');
    expect(
      find.byKey(const ValueKey('detail-category-Action')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('detail-category-Drama')), findsOneWidget);
    expect(find.byKey(const ValueKey('detail-category-Comedy')), findsNothing);
    expect(find.byKey(const Key('detail-no-categories')), findsNothing);
    expect(
      textOf(tester, const Key('detail-episode-progress')),
      'Episode 3 of 12',
    );
    expect(
      textOf(tester, const Key('detail-description')),
      'A detailed description.',
    );
    expect(find.byKey(const Key('detail-no-description')), findsNothing);
    final folderText = tester
        .widget<SelectableText>(find.byKey(const Key('detail-folder-path')))
        .data;
    expect(folderText, p.normalize(folder.path));
    expect(
      find.descendant(
        of: find.byKey(const Key('detail-poster')),
        matching: find.byType(Image),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(ValueKey('poster-placeholder-${anime.id}')),
      findsNothing,
    );
    expect(poster.existsSync(), isTrue);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('detail-favourite-toggle')))
          .tooltip,
      'Remove from favourites',
    );
    expect(scanFake.callCount, 1);
    expect(scanFake.scannedPaths, [p.normalize(folder.path)]);
    expect(textOf(tester, const Key('detail-episode-count')), '5 episodes');
    expect(find.byKey(const Key('detail-incomplete-note')), findsNothing);
    expect(find.byKey(const Key('detail-last-scanned')), findsOneWidget);
    expect(find.textContaining('Last scanned: '), findsOneWidget);
    expect(find.byKey(const Key('detail-missing-banner')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('renders placeholders for missing metadata and empty poster', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final anime = await insertAnime(db, fixture, title: 'Minimal Show');
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.unknown(),
    );
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
    );
    await openDetail(tester, anime.id);

    expect(textOf(tester, const Key('detail-watch-status')), 'None');
    expect(
      textOf(tester, const Key('detail-favourite-status')),
      'Not favourite',
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('detail-favourite-toggle')))
          .tooltip,
      'Add to favourites',
    );
    expect(find.byKey(const Key('detail-no-categories')), findsOneWidget);
    expect(
      textOf(tester, const Key('detail-episode-progress')),
      'Not tracked yet',
    );
    expect(find.byKey(const Key('detail-no-description')), findsOneWidget);
    expect(
      find.byKey(ValueKey('poster-placeholder-${anime.id}')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('detail-poster')),
        matching: find.byType(Image),
      ),
      findsNothing,
    );
    // The scan returned unknown, so no persisted count is shown or invented.
    expect(find.byKey(const Key('detail-scan-unknown')), findsOneWidget);
    expect(
      textOf(tester, const Key('detail-unknown-cached-count')),
      'Not scanned yet',
    );
    expect(find.byKey(const Key('detail-last-scanned')), findsNothing);
    expect(find.byKey(const Key('detail-missing-banner')), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'shows scan progress, cached count, singular results, and incomplete notes',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await insertAnime(db, fixture, title: 'Scanner Show');
      final scanFake = FakeFolderScanService();
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderStatusService: StaticFolderStatusService(),
        folderScanService: scanFake,
      );
      await openDetail(tester, anime.id, settle: false);

      expect(scanFake.callCount, 1);
      expect(find.byKey(const Key('detail-scan-progress')), findsOneWidget);
      expect(find.text('Scanning folder…'), findsOneWidget);
      expect(find.byKey(const Key('detail-last-known-count')), findsNothing);
      expect(find.byKey(const Key('detail-not-scanned')), findsNothing);
      expect(find.byKey(const Key('detail-episode-count')), findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('rescan-button')))
            .onPressed,
        isNull,
      );

      scanFake.completeNext(const FolderScanResult.scanned(1));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('detail-scan-progress')), findsNothing);
      expect(textOf(tester, const Key('detail-episode-count')), '1 episode');
      expect(find.byKey(const Key('detail-incomplete-note')), findsNothing);
      expect(find.byKey(const Key('detail-last-scanned')), findsOneWidget);
      final stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 1);
      expect(stored.lastScannedAt, isNotNull);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('rescan-button')))
            .onPressed,
        isNotNull,
      );

      await tester.ensureVisible(find.byKey(const Key('rescan-button')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('rescan-button')));
      await pumpFrames(tester, frames: 4);

      expect(scanFake.callCount, 2);
      expect(find.byKey(const Key('detail-scan-progress')), findsOneWidget);
      expect(
        textOf(tester, const Key('detail-last-known-count')),
        'Last scanned: 1 episode',
      );
      expect(find.byKey(const Key('detail-episode-count')), findsNothing);

      scanFake.completeNext(
        const FolderScanResult.scanned(4, incomplete: true),
      );
      await tester.pumpAndSettle();

      expect(textOf(tester, const Key('detail-episode-count')), '4 episodes');
      expect(
        textOf(tester, const Key('detail-incomplete-note')),
        "Some subfolders couldn't be read.",
      );
      final rescanned = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(rescanned.videoCount, 4);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('skips the opening scan when scan on open is disabled', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    await SettingsRepository(db).setScanOnOpen(false);
    final anime = await insertAnime(db, fixture, title: 'Manual Scan');
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.scanned(2),
    );
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(),
      folderScanService: scanFake,
    );
    await openDetail(tester, anime.id);

    expect(scanFake.callCount, 0);
    expect(find.byKey(const Key('detail-not-scanned')), findsOneWidget);

    // The manual Re-scan button still works.
    await tester.ensureVisible(find.byKey(const Key('rescan-button')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rescan-button')));
    await tester.pumpAndSettle();
    expect(scanFake.callCount, 1);
    expect(textOf(tester, const Key('detail-episode-count')), '2 episodes');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows the empty folder result for a completed zero-count scan', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final scannedAt = DateTime.utc(2025, 1, 2, 3, 4);
    final anime = await insertAnime(
      db,
      fixture,
      title: 'No Videos',
      videoCount: 0,
      lastScannedAt: scannedAt,
    );
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.scanned(0),
    );
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
    );
    await openDetail(tester, anime.id);

    expect(textOf(tester, const Key('detail-no-episodes')), 'No episodes');
    expect(
      textOf(tester, const Key('detail-no-episodes-caption')),
      'No video files were found in this folder or its subfolders.',
    );
    expect(find.byKey(const Key('detail-episode-count')), findsNothing);
    expect(find.byKey(const Key('detail-missing-banner')), findsNothing);
    expect(find.byKey(const Key('detail-scan-unknown')), findsNothing);
    expect(find.byKey(const Key('detail-last-scanned')), findsOneWidget);
    final stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
    expect(stored.videoCount, 0);
    expect(stored.lastScannedAt!.isAfter(scannedAt), isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'shows the missing-folder banner only for a definitive missing result',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final removedFolder = fixture.createAnimeFolder('Gone Folder');
      final folderPath = p.normalize(removedFolder.path);
      final scannedAt = DateTime.utc(2025, 2, 3, 4, 5);
      final anime = await insertAnime(
        db,
        fixture,
        title: 'Gone Show',
        folderPath: folderPath,
        videoCount: 0,
        lastScannedAt: scannedAt,
      );
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.missing(),
      );
      final explorerFake = FakeExplorerService();
      final status = StaticFolderStatusService(
        statusByPath: {
          normalizeFolderStatusPath(folderPath): FolderAvailability.missing,
        },
      );

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderStatusService: status,
        folderScanService: scanFake,
        explorerService: explorerFake,
      );
      await openDetail(tester, anime.id);

      expect(find.byKey(const Key('detail-missing-banner')), findsOneWidget);
      expect(
        textOf(tester, const Key('detail-missing-message')),
        "This folder can't be found. The drive may be disconnected or the "
        'folder moved.',
      );
      expect(find.byKey(const Key('detail-no-episodes')), findsNothing);
      expect(find.byKey(const Key('detail-episode-count')), findsNothing);
      expect(find.byKey(const Key('detail-scan-unknown')), findsNothing);
      expect(find.byKey(const Key('relink-folder-button')), findsOneWidget);
      expect(find.text('Re-link folder'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('open-in-explorer-button')),
            )
            .onPressed,
        isNull,
      );
      expect(
        find.byTooltip("The folder can't be found. Re-link it first."),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('rescan-button')))
            .onPressed,
        isNotNull,
      );
      expect(explorerFake.callCount, 0);
      expect(scanFake.callCount, 1);
      expect(find.byType(SnackBar), findsNothing);
      final stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 0);
      expect(stored.lastScannedAt, scannedAt);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'keeps unknown folder availability as unavailable rather than missing',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final unknownFolder = fixture.createAnimeFolder('Unknown Folder');
      final folderPath = p.normalize(unknownFolder.path);
      final scannedAt = DateTime.utc(2025, 4, 5, 6, 7);
      final anime = await insertAnime(
        db,
        fixture,
        title: 'Unknown Show',
        folderPath: folderPath,
        videoCount: 6,
        lastScannedAt: scannedAt,
      );
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(reason: 'unavailable'),
      );
      final status = StaticFolderStatusService(
        statusByPath: {
          normalizeFolderStatusPath(folderPath): FolderAvailability.unknown,
        },
      );

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderStatusService: status,
        folderScanService: scanFake,
      );
      await openDetail(tester, anime.id);

      expect(find.byKey(const Key('detail-missing-banner')), findsNothing);
      expect(find.byKey(const Key('detail-scan-unknown')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('detail-scan-unknown')),
          matching: find.text("Couldn't check this folder right now."),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('detail-scan-unknown')),
          matching: find.byKey(const Key('relink-folder-button')),
        ),
        findsOneWidget,
      );
      expect(
        textOf(tester, const Key('detail-unknown-cached-count')),
        'Last scanned: 6 episodes',
      );
      expect(find.byKey(const Key('detail-episode-count')), findsNothing);
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('open-in-explorer-button')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        find.byTooltip('Open the folder in Windows Explorer'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('rescan-button')))
            .onPressed,
        isNotNull,
      );
      final stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 6);
      expect(stored.lastScannedAt, scannedAt);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'toggles favourite and surfaces persistence failures without data loss',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final anime = await insertAnime(db, fixture, title: 'Favourite Show');
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(),
      );
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderScanService: scanFake,
      );
      await openDetail(tester, anime.id);

      await tester.tap(find.byKey(const Key('detail-favourite-toggle')));
      await tester.pumpAndSettle();

      var stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.isFavorite, isTrue);
      expect(textOf(tester, const Key('detail-favourite-status')), 'Favourite');
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('detail-favourite-toggle')),
            )
            .tooltip,
        'Remove from favourites',
      );
      expect(find.byType(SnackBar), findsNothing);

      await db.customStatement(
        'CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime '
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await tester.tap(find.byKey(const Key('detail-favourite-toggle')));
      await tester.pumpAndSettle();

      expect(find.text('Could not update the anime record.'), findsOneWidget);
      stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.isFavorite, isTrue);
      expect(textOf(tester, const Key('detail-favourite-status')), 'Favourite');
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('detail-favourite-toggle')),
            )
            .onPressed,
        isNotNull,
      );

      await db.customStatement('DROP TRIGGER block_anime_update');
      await tester.tap(find.byKey(const Key('detail-favourite-toggle')));
      await tester.pumpAndSettle();

      stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.isFavorite, isFalse);
      expect(
        textOf(tester, const Key('detail-favourite-status')),
        'Not favourite',
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('opens the edit form and reports the update on the detail page', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Editable Show');
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Editable Show',
      folderPath: folder.path,
    );
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.unknown(),
    );
    final picker = FakeAnimeFilePicker();
    final thumbs = SyncThumbnailStorage(fixture.storagePaths);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
      overrides: [
        animeFilePickerProvider.overrideWithValue(picker),
        thumbnailStorageServiceProvider.overrideWithValue(thumbs),
      ],
    );
    await openDetail(tester, anime.id);

    await tester.tap(find.byKey(const Key('detail-edit-button')));
    await tester.pumpAndSettle();
    expect(find.byType(AnimeFormPage), findsOneWidget);
    expect(find.text('Edit anime'), findsOneWidget);

    final titleField = find.byKey(const Key('anime-title-field'));
    await tester.ensureVisible(titleField);
    await tester.pump();
    await tester.enterText(titleField, 'Edited On Detail');
    await tester.pumpAndSettle();

    final saveButton = find.byKey(const Key('save-anime-button'));
    await tester.ensureVisible(saveButton);
    await tester.pump();
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(find.byType(AnimeFormPage), findsNothing);
    expect(find.byType(AnimeDetailPage), findsOneWidget);
    expect(find.text('Anime updated.'), findsOneWidget);
    expect(textOf(tester, const Key('detail-title')), 'Edited On Detail');
    expect(
      (await AnimeRepository(db).getAnimeById(anime.id))!.title,
      'Edited On Detail',
    );
    expect(scanFake.callCount, greaterThanOrEqualTo(2));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'keeps the cached count when scan persistence fails and retries cleanly',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final folder = fixture.createAnimeFolder('Failing Scan');
      final scannedAt = DateTime.utc(2025, 5, 6, 7, 8);
      final anime = await insertAnime(
        db,
        fixture,
        title: 'Failing Scan',
        folderPath: folder.path,
        videoCount: 7,
        lastScannedAt: scannedAt,
      );
      final originalUpdatedAt = anime.updatedAt;
      final scanFake = FakeFolderScanService(
        queuedResults: const [
          FolderScanResult.scanned(3),
          FolderScanResult.scanned(4),
          FolderScanResult.scanned(5),
        ],
      );
      await db.customStatement(
        'CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime '
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderScanService: scanFake,
      );
      await openDetail(tester, anime.id);

      expect(find.text('Could not save the scan result.'), findsOneWidget);
      expect(textOf(tester, const Key('detail-episode-count')), '7 episodes');
      expect(find.byKey(const Key('detail-incomplete-note')), findsNothing);
      var stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 7);
      expect(stored.lastScannedAt, scannedAt);

      // The SnackBar appears once per failure revision; dismissing it does not
      // replay the message.
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.text('Could not save the scan result.'), findsNothing);
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Could not save the scan result.'), findsNothing);

      Future<void> tapRescan() async {
        final finder = find.byKey(const Key('rescan-button'));
        await tester.ensureVisible(finder);
        await tester.pump();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await db.customStatement('DROP TRIGGER block_anime_update');
      await tapRescan();

      expect(scanFake.callCount, 2);
      expect(textOf(tester, const Key('detail-episode-count')), '4 episodes');
      stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 4);
      expect(stored.lastScannedAt!.isAfter(scannedAt), isTrue);
      expect(stored.updatedAt, originalUpdatedAt);

      await db.customStatement(
        'CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime '
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );
      await tapRescan();

      expect(scanFake.callCount, 3);
      expect(find.text('Could not save the scan result.'), findsOneWidget);
      expect(textOf(tester, const Key('detail-episode-count')), '4 episodes');
      stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
      expect(stored.videoCount, 4);
      expect(stored.lastScannedAt!.isAfter(scannedAt), isTrue);
      expect(stored.updatedAt, originalUpdatedAt);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('opens the folder in Explorer and reports every outcome', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Explorer Show');
    final folderPath = p.normalize(folder.path);
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Explorer Show',
      folderPath: folderPath,
    );
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.unknown(),
    );
    final explorerFake = FakeExplorerService();
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
      explorerService: explorerFake,
    );
    await openDetail(tester, anime.id);

    Future<void> tapOpen() async {
      final finder = find.byKey(const Key('open-in-explorer-button'));
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapOpen();
    expect(explorerFake.openedPaths, [folderPath]);
    expect(explorerFake.callCount, 1);
    expect(find.byType(SnackBar), findsNothing);

    explorerFake.result = OpenFolderResult.missing;
    await tapOpen();
    expect(
      find.text(
        "This folder can't be found. The drive may be disconnected or the "
        'folder moved.',
      ),
      findsOneWidget,
    );

    explorerFake.result = OpenFolderResult.unavailable;
    await tapOpen();
    expect(
      find.text(
        "This folder isn't available right now. The drive may be "
        'disconnected.',
      ),
      findsOneWidget,
    );

    explorerFake.result = OpenFolderResult.invalidPath;
    await tapOpen();
    expect(find.text('The folder path is not valid.'), findsOneWidget);

    explorerFake.result = OpenFolderResult.failed;
    await tapOpen();
    expect(
      find.text("Couldn't open Windows Explorer. Please try again."),
      findsOneWidget,
    );

    explorerFake.error = StateError('explorer failed');
    await tapOpen();
    expect(
      find.text("Couldn't open Windows Explorer. Please try again."),
      findsOneWidget,
    );
    expect(explorerFake.callCount, 6);
    expect(explorerFake.openedPaths, everyElement(folderPath));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('re-link handles picker errors, cancel, and invalid selections', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final missingFolder = fixture.createAnimeFolder('Missing Source');
    final folderPath = p.normalize(missingFolder.path);
    final scannedAt = DateTime.utc(2025, 6, 7, 8, 9);
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Relink Show',
      folderPath: folderPath,
      videoCount: 2,
      lastScannedAt: scannedAt,
    );
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.missing(),
    );
    final status = StaticFolderStatusService(
      statusByPath: {
        normalizeFolderStatusPath(folderPath): FolderAvailability.missing,
      },
    );
    final picker = FakeAnimeFilePicker();
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: status,
      folderScanService: scanFake,
      overrides: [animeFilePickerProvider.overrideWithValue(picker)],
    );
    await openDetail(tester, anime.id);
    expect(find.byKey(const Key('detail-missing-banner')), findsOneWidget);

    Future<void> tapRelink() async {
      final finder = find.byKey(const Key('relink-folder-button'));
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    // Picker failure.
    picker.directoryError = StateError('picker failed');
    await tapRelink();
    expect(
      find.text("Couldn't open the folder picker. Please try again."),
      findsOneWidget,
    );
    expect(picker.directoryCallCount, 1);
    expect(picker.lastDirectoryInitial, p.dirname(folderPath));
    picker.directoryError = null;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    // Cancelled picker and whitespace-only results change nothing.
    picker.directoryResults.addAll([null, '   ']);
    await tapRelink();
    await tapRelink();
    expect(picker.directoryCallCount, 3);
    expect(find.byType(SnackBar), findsNothing);
    expect(
      (await AnimeRepository(db).getAnimeById(anime.id))!.folderPath,
      folderPath,
    );

    // Relative path rejected.
    picker.directoryResults.add('relative/folder');
    await tapRelink();
    expect(find.text('Enter an absolute folder path.'), findsOneWidget);
    expect(
      (await AnimeRepository(db).getAnimeById(anime.id))!.folderPath,
      folderPath,
    );
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    // Non-existent absolute folder rejected.
    final missingTarget = p.join(fixture.rootDirectory.path, 'does-not-exist');
    picker.directoryResults.add(missingTarget);
    await tapRelink();
    expect(
      find.text('The selected anime folder does not exist.'),
      findsOneWidget,
    );
    final stored = (await AnimeRepository(db).getAnimeById(anime.id))!;
    expect(stored.folderPath, folderPath);
    expect(stored.videoCount, 2);
    expect(stored.lastScannedAt, scannedAt);
    expect(find.byKey(const Key('detail-missing-banner')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    're-link success updates the folder, clears scan metadata, and rescans',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final oldFolder = fixture.createAnimeFolder('Old Relink');
      final newFolder = fixture.createAnimeFolder(
        'New Relink',
        files: ['episode01.mkv', 'episode02.mkv'],
      );
      final newFolderSnapshot = fixture.snapshotDirectory(newFolder);
      final oldFolderPath = p.normalize(oldFolder.path);
      final newFolderPath = p.normalize(newFolder.path);
      final poster = fixture.writeTinyPng(
        p.join('userdata', 'thumbnails', '1_poster.png'),
      );
      final category = await CategoryRepository(db).createCategory('Action');
      final repository = AnimeRepository(db);
      final anime = await repository.insertAnime(
        title: 'Relink Show',
        folderPath: oldFolderPath,
        thumbnailPath: 'thumbnails/1_poster.png',
        description: 'Keep me',
        episodeCurrent: 2,
        episodeTotal: 10,
        watchStatus: WatchStatusValues.watching,
        isFavorite: true,
        videoCount: 2,
        lastScannedAt: DateTime.utc(2025, 7, 8, 9, 10),
      );
      await repository.setCategoriesForAnime(anime.id, [category.id]);
      final scanFake = FakeFolderScanService(
        queuedResults: const [
          FolderScanResult.missing(),
          FolderScanResult.scanned(3),
        ],
      );
      final status = StaticFolderStatusService(
        statusByPath: {
          normalizeFolderStatusPath(oldFolderPath): FolderAvailability.missing,
          normalizeFolderStatusPath(newFolderPath): FolderAvailability.exists,
        },
      );
      final picker = FakeAnimeFilePicker()
        ..directoryResults.add(newFolder.path);
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderStatusService: status,
        folderScanService: scanFake,
        overrides: [animeFilePickerProvider.overrideWithValue(picker)],
      );
      await openDetail(tester, anime.id);
      expect(find.byKey(const Key('detail-missing-banner')), findsOneWidget);
      expect(scanFake.scannedPaths, [oldFolderPath]);

      final relinkButton = find.byKey(const Key('relink-folder-button'));
      await tester.ensureVisible(relinkButton);
      await tester.pump();
      await tester.tap(relinkButton);
      await tester.pumpAndSettle();

      expect(find.text('Folder re-linked.'), findsOneWidget);
      final stored = (await repository.getAnimeById(anime.id))!;
      expect(stored.folderPath, newFolderPath);
      expect(stored.thumbnailPath, 'thumbnails/1_poster.png');
      expect(stored.description, 'Keep me');
      expect(stored.episodeCurrent, 2);
      expect(stored.episodeTotal, 10);
      expect(stored.watchStatus, WatchStatusValues.watching);
      expect(stored.isFavorite, isTrue);
      expect(stored.videoCount, 3);
      expect(stored.lastScannedAt, isNotNull);
      expect(stored.lastScannedAt, isNot(DateTime.utc(2025, 7, 8, 9, 10)));
      expect(
        (await repository.getCategoriesForAnime(anime.id)).map((c) => c.name),
        ['Action'],
      );
      expect(poster.existsSync(), isTrue);
      expect(fixture.snapshotDirectory(newFolder), newFolderSnapshot);
      expect(fixture.snapshotDirectory(oldFolder), isEmpty);
      expect(scanFake.scannedPaths, [oldFolderPath, newFolderPath]);
      expect(
        tester
            .widget<SelectableText>(find.byKey(const Key('detail-folder-path')))
            .data,
        newFolderPath,
      );
      expect(find.byKey(const Key('detail-missing-banner')), findsNothing);
      expect(textOf(tester, const Key('detail-episode-count')), '3 episodes');
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('re-link warns about duplicates and only links after confirm', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final oldFolder = fixture.createAnimeFolder('Old Duplicate');
    final sharedFolder = fixture.createAnimeFolder('Shared Folder');
    final oldPath = p.normalize(oldFolder.path);
    final sharedPath = p.normalize(sharedFolder.path);
    final repository = AnimeRepository(db);
    final first = await repository.insertAnime(
      title: 'First Show',
      folderPath: oldPath,
      videoCount: 1,
      lastScannedAt: DateTime.utc(2025, 1, 1),
    );
    final second = await repository.insertAnime(
      title: 'Second Show',
      folderPath: sharedPath,
    );
    final scanFake = FakeFolderScanService(
      queuedResults: const [
        FolderScanResult.missing(),
        FolderScanResult.scanned(2),
      ],
    );
    final status = StaticFolderStatusService(
      statusByPath: {
        normalizeFolderStatusPath(oldPath): FolderAvailability.missing,
        normalizeFolderStatusPath(sharedPath): FolderAvailability.exists,
      },
    );
    final picker = FakeAnimeFilePicker()
      ..directoryResults.addAll([sharedFolder.path, sharedFolder.path]);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: status,
      folderScanService: scanFake,
      overrides: [animeFilePickerProvider.overrideWithValue(picker)],
    );
    await openDetail(tester, first.id);
    expect(find.byKey(const Key('detail-missing-banner')), findsOneWidget);

    Future<void> tapRelink() async {
      final finder = find.byKey(const Key('relink-folder-button'));
      await tester.ensureVisible(finder);
      await tester.pump();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapRelink();
    expect(find.text('Folder already linked'), findsOneWidget);
    expect(
      find.text(
        'This folder is already linked to "Second Show". Link it anyway?',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Folder already linked'), findsNothing);
    expect(find.text('Folder re-linked.'), findsNothing);
    expect((await repository.getAnimeById(first.id))!.folderPath, oldPath);
    expect(scanFake.callCount, 1);

    await tapRelink();
    expect(find.text('Folder already linked'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm-relink-duplicate-button')));
    await tester.pumpAndSettle();

    expect(find.text('Folder re-linked.'), findsOneWidget);
    expect((await repository.getAnimeById(first.id))!.folderPath, sharedPath);
    expect((await repository.getAnimeById(second.id))!.folderPath, sharedPath);
    expect(scanFake.scannedPaths, [oldPath, sharedPath]);
    expect(textOf(tester, const Key('detail-episode-count')), '2 episodes');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'deletes from the detail menu only after confirmation and keeps files',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final repository = AnimeRepository(db);
      final category = await CategoryRepository(db).createCategory('Action');
      final folder = fixture.createAnimeFolder(
        'Delete Detail',
        files: ['episode01.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      final posterFile = fixture.writeTinyPng(
        p.join('userdata', 'thumbnails', '1_poster.png'),
      );
      final thumbs = SyncThumbnailStorage(fixture.storagePaths);
      final anime = await repository.insertAnime(
        title: 'Delete Detail',
        folderPath: folder.path,
        thumbnailPath: 'thumbnails/1_poster.png',
      );
      await repository.setCategoriesForAnime(anime.id, [category.id]);
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(),
      );
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderScanService: scanFake,
        overrides: [thumbnailStorageServiceProvider.overrideWithValue(thumbs)],
      );
      await openDetail(tester, anime.id);

      Future<void> openDeleteDialog() async {
        await tester.tap(find.byKey(const Key('detail-menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('detail-delete-button')));
        await tester.pumpAndSettle();
      }

      await openDeleteDialog();
      expect(find.text('Delete anime?'), findsOneWidget);
      expect(
        find.textContaining('Remove "Delete Detail" from your library?'),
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

      expect(await repository.getAnimeById(anime.id), isNotNull);
      expect(posterFile.existsSync(), isTrue);
      expect(find.byType(AnimeDetailPage), findsOneWidget);
      expect(find.text('Anime removed from library.'), findsNothing);
      expect(thumbs.deletedPaths, isEmpty);

      await openDeleteDialog();
      await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
      await tester.pumpAndSettle();

      expect(await repository.getAnimeById(anime.id), isNull);
      final links = await db
          .customSelect('SELECT COUNT(*) AS count FROM anime_category')
          .getSingle();
      expect(links.read<int>('count'), 0);
      expect(thumbs.deletedPaths, ['thumbnails/1_poster.png']);
      expect(posterFile.existsSync(), isFalse);
      expect(fixture.snapshotDirectory(folder), folderSnapshot);
      expect(find.byType(AnimeDetailPage), findsNothing);
      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.text('Anime removed from library.'), findsOneWidget);
      expect(find.text('Your library is empty'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'delete failure from detail keeps the record, poster, and controls',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final repository = AnimeRepository(db);
      final folder = fixture.createAnimeFolder('Protected Detail');
      final posterFile = fixture.writeTinyPng(
        p.join('userdata', 'thumbnails', 'safe_poster.png'),
      );
      final thumbs = SyncThumbnailStorage(fixture.storagePaths);
      final anime = await repository.insertAnime(
        title: 'Protected Detail',
        folderPath: folder.path,
        thumbnailPath: 'thumbnails/safe_poster.png',
      );
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(),
      );
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderScanService: scanFake,
        overrides: [thumbnailStorageServiceProvider.overrideWithValue(thumbs)],
      );
      await openDetail(tester, anime.id);
      await db.customStatement(
        'CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime '
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );

      await tester.tap(find.byKey(const Key('detail-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('detail-delete-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
      await tester.pumpAndSettle();

      expect(find.text('Could not delete the anime record.'), findsOneWidget);
      expect(await repository.getAnimeById(anime.id), isNotNull);
      expect(posterFile.existsSync(), isTrue);
      expect(thumbs.deletedPaths, isEmpty);
      expect(find.byType(AnimeDetailPage), findsOneWidget);
      expect(textOf(tester, const Key('detail-title')), 'Protected Detail');
      expect(
        tester
            .widget<PopupMenuButton<String>>(
              find.byKey(const Key('detail-menu')),
            )
            .enabled,
        isTrue,
      );
      expect(
        tester
            .widget<IconButton>(
              find.byKey(const Key('detail-favourite-toggle')),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('detail-edit-button')))
            .onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'shows not-found for missing ids, non-numeric routes, and removed records',
    (tester) async {
      await setView(tester);
      final db = createTestDatabase();
      final repository = AnimeRepository(db);
      final folder = fixture.createAnimeFolder('Vanishing Show');
      final anime = await repository.insertAnime(
        title: 'Vanishing Show',
        folderPath: folder.path,
      );
      final scanFake = FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(),
      );
      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        folderScanService: scanFake,
      );

      Future<void> expectNotFoundAndReturn() async {
        expect(find.byType(AnimeDetailPage), findsOneWidget);
        expect(find.text('Anime details'), findsOneWidget);
        expect(find.text('Anime not found'), findsOneWidget);
        expect(
          find.text('This anime may have been removed from your library.'),
          findsOneWidget,
        );
        final backButton = find.byKey(const Key('detail-back-to-library'));
        await tester.ensureVisible(backButton);
        await tester.pump();
        await tester.tap(backButton);
        await tester.pumpAndSettle();
        expect(find.byType(AnimeDetailPage), findsNothing);
        expect(find.byType(LibraryPage), findsOneWidget);
      }

      await openDetail(tester, 999);
      await expectNotFoundAndReturn();

      containerOf(tester).read(routerProvider).go('/anime/not-a-number');
      await tester.pumpAndSettle();
      await expectNotFoundAndReturn();

      await openDetail(tester, anime.id);
      expect(textOf(tester, const Key('detail-title')), 'Vanishing Show');
      await repository.deleteAnime(anime.id);
      await tester.pumpAndSettle();
      await expectNotFoundAndReturn();
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('shows a loading state while library entries are pending', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final controller = StreamController<List<AnimeLibraryEntry>>();
    addTearDown(controller.close);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [
        libraryEntriesProvider.overrideWith((ref) => controller.stream),
      ],
    );
    await openDetail(tester, 1, settle: false);

    expect(find.byKey(const Key('detail-loading')), findsOneWidget);
    expect(find.text('Anime details'), findsOneWidget);
    expect(find.byKey(const Key('detail-back-button')), findsOneWidget);

    controller.add(const []);
    await tester.pumpAndSettle();
    expect(find.text('Anime not found'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('shows load errors with retry and message mapping', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    var shouldFail = true;
    Object error = StateError('boom');
    var attempts = 0;
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [
        libraryEntriesProvider.overrideWith((ref) {
          attempts++;
          if (shouldFail) {
            return Stream<List<AnimeLibraryEntry>>.error(error);
          }
          return Stream<List<AnimeLibraryEntry>>.value(const []);
        }),
      ],
    );
    await openDetail(tester, 1);

    final detail = find.byType(AnimeDetailPage);
    expect(find.text("Couldn't load this anime."), findsOneWidget);
    expect(
      find.descendant(
        of: detail,
        matching: find.text('Could not load this anime. Please try again.'),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const Key('detail-retry-button')), findsOneWidget);
    final attemptsBeforeRetry = attempts;

    error = const PersistenceException('Could not load anime records.');
    await tester.tap(find.byKey(const Key('detail-retry-button')));
    await tester.pumpAndSettle();

    expect(attempts, greaterThan(attemptsBeforeRetry));
    expect(
      find.descendant(
        of: detail,
        matching: find.text('Could not load anime records.'),
      ),
      findsOneWidget,
    );
    expect(
      find.text('Could not load this anime. Please try again.'),
      findsNothing,
    );

    shouldFail = false;
    await tester.tap(find.byKey(const Key('detail-retry-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeDetailPage), findsOneWidget);
    expect(find.text('Anime not found'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('adapts between wide and narrow layouts without overflow', (
    tester,
  ) async {
    await setView(tester, size: const Size(1200, 900));
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Responsive Show');
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Responsive Show',
      folderPath: folder.path,
      description: 'A description that wraps nicely on narrow screens.',
      watchStatus: WatchStatusValues.completed,
      episodeCurrent: 12,
      episodeTotal: 12,
    );
    final scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.scanned(12),
    );
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
    );
    await openDetail(tester, anime.id);
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('detail-info-pane')), findsOneWidget);
    expect(find.byKey(const Key('detail-episodes-pane')), findsOneWidget);
    expect(find.byKey(const Key('detail-narrow-scroll')), findsNothing);
    final wideInfo = tester.getRect(find.byKey(const Key('detail-info-pane')));
    final wideEpisodes = tester.getRect(
      find.byKey(const Key('detail-episodes-pane')),
    );
    expect(wideInfo.right, lessThanOrEqualTo(wideEpisodes.left));
    final widePoster = tester.getRect(find.byKey(const Key('detail-poster')));
    final wideTitle = tester.getRect(find.byKey(const Key('detail-title')));
    expect(widePoster.width, 180);
    expect(wideTitle.left, greaterThanOrEqualTo(widePoster.right));

    tester.view.physicalSize = const Size(600, 1000);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    expect(find.byKey(const Key('detail-narrow-scroll')), findsOneWidget);
    expect(find.byKey(const Key('detail-info-pane')), findsNothing);
    expect(find.byKey(const Key('detail-episodes-pane')), findsNothing);
    final narrowPoster = tester.getRect(find.byKey(const Key('detail-poster')));
    final narrowTitle = tester.getRect(find.byKey(const Key('detail-title')));
    expect(narrowPoster.width, 180);
    expect(narrowTitle.left, greaterThanOrEqualTo(narrowPoster.right));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('updates the episode progress label live from episode rows', (
    tester,
  ) async {
    await setView(tester);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Tracked Show');
    final anime = await insertAnime(
      db,
      fixture,
      title: 'Tracked Show',
      folderPath: folder.path,
      episodeCurrent: 1,
      episodeTotal: 9,
    );
    final episodes = EpisodeRepository(db);
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: [
        for (final name in const ['ep01.mp4', 'ep02.mp4', 'ep03.mp4'])
          ScannedEpisodeFile(
            relPath: name,
            fileName: name,
            fileSize: 10,
            groupKey: '',
          ),
      ],
      scannedAt: DateTime.utc(2026, 6, 1),
    );
    final rows = await episodes.getOrderedEpisodes(anime.id);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderStatusService: StaticFolderStatusService(),
      folderScanService: FakeFolderScanService(
        defaultResult: const FolderScanResult.unknown(),
      ),
    );
    await openDetail(tester, anime.id);

    // Episode rows replace the legacy counters in the header label.
    expect(
      textOf(tester, const Key('detail-episode-progress')),
      '0 of 3 watched',
    );

    await episodes.setEpisodeWatched(
      animeId: anime.id,
      episodeId: rows.first.id,
      watched: true,
    );
    await tester.pumpAndSettle();

    expect(
      textOf(tester, const Key('detail-episode-progress')),
      '1 of 3 watched',
    );
    await tester.pumpWidget(const SizedBox());
  });
}

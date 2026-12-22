import 'dart:io';

import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/core/services/file_picker_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_file_picker.dart';
import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/sync_thumbnail_storage.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> openAnimeTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('Anime'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> tapFinder(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enterField(WidgetTester tester, String key, String text) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, String key) {
  return tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(EditableText),
        ),
      )
      .controller
      .text;
}

Future<void> openAddForm(WidgetTester tester) async {
  await openAnimeTab(tester);
  await tapFinder(tester, find.byKey(const Key('add-anime-button')));
  expect(find.byType(AnimeFormPage), findsOneWidget);
  expect(find.text('Add anime'), findsOneWidget);
}

Future<void> openEditForm(WidgetTester tester, int animeId) async {
  await openAnimeTab(tester);
  await tapFinder(tester, find.byKey(ValueKey('anime-menu-$animeId')));
  await tapFinder(tester, find.byKey(ValueKey('anime-menu-edit-$animeId')));
  expect(find.byType(AnimeFormPage), findsOneWidget);
  expect(find.text('Edit anime'), findsOneWidget);
}

void main() {
  late TestStorageFixture fixture;
  late AppDatabase db;
  late AnimeRepository animeRepository;
  late CategoryRepository categoryRepository;
  late SyncThumbnailStorage syncThumbnails;
  late FakeAnimeFilePicker fakePicker;
  late FakeFolderScanService scanFake;
  late AnimeManagementService service;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_form_page_test_');
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    categoryRepository = CategoryRepository(db);
    syncThumbnails = SyncThumbnailStorage(fixture.storagePaths);
    fakePicker = FakeAnimeFilePicker();
    scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.unknown(reason: 'test-default'),
    );
    service = AnimeManagementService(
      repository: animeRepository,
      thumbnailStorage: syncThumbnails,
    );
  });

  tearDown(() async {
    await db.close();
    fixture.dispose();
  });

  Future<void> pumpFormApp(WidgetTester tester) async {
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      folderScanService: scanFake,
      overrides: [
        animeFilePickerProvider.overrideWithValue(fakePicker),
        thumbnailStorageServiceProvider.overrideWithValue(syncThumbnails),
      ],
    );
  }

  testWidgets('validates required fields and episode counts without saving', (
    tester,
  ) async {
    await setLargeView(tester);
    await pumpFormApp(tester);
    await openAddForm(tester);

    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.text('Enter an anime title.'), findsOneWidget);
    expect(find.text('Choose an anime folder.'), findsOneWidget);

    await enterField(tester, 'anime-title-field', 'Show');
    await enterField(tester, 'anime-folder-field', 'relative/folder');
    await enterField(tester, 'episode-current-field', '-1');
    await enterField(tester, 'episode-total-field', 'abc');
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.text('Enter an absolute folder path.'), findsOneWidget);
    expect(find.text('Enter a whole number of 0 or more.'), findsNWidgets(2));

    final missing = p.join(fixture.rootDirectory.path, 'missing-folder');
    await enterField(tester, 'anime-folder-field', missing);
    await enterField(tester, 'episode-current-field', '');
    await enterField(tester, 'episode-total-field', '');
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(
      find.text('The selected anime folder does not exist.'),
      findsOneWidget,
    );
    expect(await animeRepository.getAllAnime(), isEmpty);
    expect(syncThumbnails.copiedSources, isEmpty);
    expect(find.byType(AnimeFormPage), findsOneWidget);
  });

  testWidgets(
    'folder and poster pickers handle cancel, errors, and validation',
    (tester) async {
      await setLargeView(tester);
      await pumpFormApp(tester);
      await openAddForm(tester);

      // Folder picker: cancel keeps the field empty.
      fakePicker.directoryResults.add(null);
      await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
      expect(fieldText(tester, 'anime-folder-field'), '');
      expect(fakePicker.directoryCallCount, 1);
      expect(fakePicker.lastDirectoryInitial, isNull);

      // Folder picker: valid selection fills the field and becomes the initial
      // directory for subsequent opens.
      final folder = fixture.createAnimeFolder('Picked Folder');
      fakePicker.directoryResults
        ..add(folder.path)
        ..add(null);
      await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
      expect(fieldText(tester, 'anime-folder-field'), folder.path);
      await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
      expect(fakePicker.lastDirectoryInitial, folder.path);

      // Folder picker error.
      fakePicker.directoryError = StateError('picker failed');
      await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
      expect(
        find.text('Could not open the folder picker. Please try again.'),
        findsOneWidget,
      );
      fakePicker.directoryError = null;

      // Poster: empty placeholder and no remove button initially.
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
      expect(find.text('No poster selected'), findsOneWidget);
      expect(find.byKey(const Key('remove-poster-button')), findsNothing);
      expect(find.text('Choose image'), findsOneWidget);

      // Poster cancel changes nothing.
      fakePicker.imageResults.add(null);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(fakePicker.imageCallCount, 1);
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
      expect(find.byKey(const Key('remove-poster-button')), findsNothing);

      // Unsupported extension is rejected before staging.
      final gif = fixture.writeFile('sources/bad.gif', [1, 2, 3]);
      fakePicker.imageResults.add(gif.path);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(
        find.text('Poster images must be JPG, JPEG, PNG, or WebP files.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);

      // Missing image is rejected.
      final missingPoster = p.join(fixture.rootDirectory.path, 'missing.png');
      fakePicker.imageResults.add(missingPoster);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(
        find.text('The selected poster image could not be found.'),
        findsOneWidget,
      );

      // Picker error.
      fakePicker.imageError = StateError('picker failed');
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(
        find.text('Could not open the image picker. Please try again.'),
        findsOneWidget,
      );
      fakePicker.imageError = null;

      // Valid poster selection shows a preview and remove action.
      final poster = fixture.writeTinyPng('sources/cover.png');
      fakePicker.imageResults.add(poster.path);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(find.byKey(const Key('poster-preview')), findsOneWidget);
      expect(find.text('Change image'), findsOneWidget);
      expect(find.byKey(const Key('remove-poster-button')), findsOneWidget);
      expect(
        find.text(
          'JPG, JPEG, PNG, or WebP. The image is copied into the library when '
          'you save; the original file is not changed.',
        ),
        findsOneWidget,
      );

      // Removing the staged poster returns to the placeholder and leaves the
      // source file untouched.
      await tapFinder(tester, find.byKey(const Key('remove-poster-button')));
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
      expect(find.text('Choose image'), findsOneWidget);
      expect(poster.existsSync(), isTrue);
    },
  );

  testWidgets('shows category hint and opens Settings when none exist', (
    tester,
  ) async {
    await setLargeView(tester);
    await pumpFormApp(tester);
    await openAddForm(tester);

    expect(
      find.text('No categories yet. Add some in Settings'),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('open-settings-categories-button')),
      findsOneWidget,
    );

    await tapFinder(
      tester,
      find.byKey(const Key('open-settings-categories-button')),
    );
    expect(find.byType(SettingsPage), findsOneWidget);
  });

  testWidgets('toggles category chips and saves selected categories', (
    tester,
  ) async {
    await setLargeView(tester);
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    final folder = fixture.createAnimeFolder('Categorised');
    await pumpFormApp(tester);
    await openAddForm(tester);

    final actionChip = find.byKey(ValueKey('category-chip-${action.id}'));
    final dramaChip = find.byKey(ValueKey('category-chip-${drama.id}'));
    expect(tester.widget<FilterChip>(actionChip).selected, isFalse);

    await tapFinder(tester, actionChip);
    await tapFinder(tester, dramaChip);
    await tapFinder(tester, dramaChip);
    expect(tester.widget<FilterChip>(actionChip).selected, isTrue);
    expect(tester.widget<FilterChip>(dramaChip).selected, isFalse);

    await enterField(tester, 'anime-title-field', 'Categorised Show');
    fakePicker.directoryResults.add(folder.path);
    await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Anime added.'), findsOneWidget);
    final saved = (await animeRepository.getAllAnime()).single;
    expect(saved.title, 'Categorised Show');
    expect(
      (await animeRepository.getCategoriesForAnime(saved.id))
          .map((category) => category.name),
      ['Action'],
    );
  });

  testWidgets('add flow saves fields, favourite, episodes, and poster', (
    tester,
  ) async {
    await setLargeView(tester);
    final action = await categoryRepository.createCategory('Action');
    final folder = fixture.createAnimeFolder(
      'Add Flow',
      files: ['episode01.mkv', 'extras/info.txt'],
    );
    final folderSnapshot = fixture.snapshotDirectory(folder);
    final poster = fixture.writeTinyPng('sources/cover.png');
    await pumpFormApp(tester);
    await openAddForm(tester);

    await enterField(tester, 'anime-title-field', '  Add Flow Show  ');
    fakePicker.directoryResults.add(folder.path);
    await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
    expect(fieldText(tester, 'anime-folder-field'), folder.path);

    await enterField(tester, 'episode-current-field', '12');
    await enterField(tester, 'episode-total-field', '5');
    await enterField(tester, 'anime-description-field', '   ');

    await tapFinder(tester, find.byKey(const Key('favourite-switch')));
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('favourite-switch')))
          .value,
      isTrue,
    );
    await tapFinder(
      tester,
      find.descendant(
        of: find.byKey(const Key('watch-status-selector')),
        matching: find.text('Completed'),
      ),
    );
    await tapFinder(tester, find.byKey(ValueKey('category-chip-${action.id}')));

    fakePicker.imageResults.add(poster.path);
    await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
    expect(find.byKey(const Key('poster-preview')), findsOneWidget);

    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Anime added.'), findsOneWidget);
    expect(find.text('Add Flow Show'), findsOneWidget);

    final saved = (await animeRepository.getAllAnime()).single;
    expect(saved.title, 'Add Flow Show');
    expect(saved.folderPath, p.normalize(folder.path));
    expect(saved.episodeCurrent, 12);
    expect(saved.episodeTotal, 5);
    expect(saved.watchStatus, WatchStatusValues.completed);
    expect(saved.isFavorite, isTrue);
    expect(saved.description, isNull);
    expect(saved.videoCount, isNull);
    expect(saved.lastScannedAt, isNull);
    expect(saved.thumbnailPath, 'thumbnails/${saved.id}_aaaaa0.png');
    expect(
      (await animeRepository.getCategoriesForAnime(saved.id))
          .map((category) => category.name),
      ['Action'],
    );
    final copied = File(
      fixture.storagePaths.thumbnailFilePath(saved.thumbnailPath!),
    );
    expect(copied.existsSync(), isTrue);
    expect(copied.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
    expect(poster.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
    expect(fixture.snapshotDirectory(folder), folderSnapshot);
  });

  testWidgets('saving a new anime requests a scan and persists the result', (
    tester,
  ) async {
    await setLargeView(tester);
    final folder = fixture.createAnimeFolder(
      'Scan On Save',
      files: ['episode01.mkv', 'season2/episode02.mkv'],
    );
    scanFake.defaultResult = const FolderScanResult.scanned(2);
    await pumpFormApp(tester);
    await openAddForm(tester);

    await enterField(tester, 'anime-title-field', 'Scan On Save');
    fakePicker.directoryResults.add(folder.path);
    await tapFinder(tester, find.byKey(const Key('browse-folder-button')));
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));
    await tester.pumpAndSettle();

    expect(find.byType(LibraryPage), findsOneWidget);
    expect(scanFake.callCount, 1);
    expect(scanFake.scannedPaths, [p.normalize(folder.path)]);
    final saved = (await animeRepository.getAllAnime()).single;
    expect(saved.videoCount, 2);
    expect(saved.lastScannedAt, isNotNull);
  });

  testWidgets('editing to a different folder clears cached scan metadata', (
    tester,
  ) async {
    await setLargeView(tester);
    final folderA = fixture.createAnimeFolder('Folder A');
    final folderB = fixture.createAnimeFolder('Folder B');
    final scannerTime = DateTime.utc(2025, 4, 5, 6, 7, 8);
    final created = await animeRepository.insertAnime(
      title: 'Folder Changer',
      folderPath: folderA.path,
      description: 'Keep me',
      episodeCurrent: 4,
      episodeTotal: 12,
      watchStatus: WatchStatusValues.watching,
      videoCount: 7,
      lastScannedAt: scannerTime,
    );
    await pumpFormApp(tester);
    await openEditForm(tester, created.id);

    await enterField(tester, 'anime-folder-field', folderB.path);
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Anime updated.'), findsOneWidget);
    expect(scanFake.scannedPaths, [p.normalize(folderB.path)]);
    final updated = (await animeRepository.getAnimeById(created.id))!;
    expect(updated.folderPath, p.normalize(folderB.path));
    expect(updated.videoCount, isNull);
    expect(updated.lastScannedAt, isNull);
    expect(updated.description, 'Keep me');
    expect(updated.episodeCurrent, 4);
    expect(updated.episodeTotal, 12);
    expect(updated.watchStatus, WatchStatusValues.watching);
    expect(updated.createdAt, created.createdAt);
  });

  testWidgets(
    'warns about duplicate folders, allows saving, and excludes self on edit',
    (tester) async {
      await setLargeView(tester);
      final folderA = fixture.createAnimeFolder('Folder A');
      final folderB = fixture.createAnimeFolder('Folder B');
      final first = await animeRepository.insertAnime(
        title: 'First Show',
        folderPath: folderA.path,
      );
      final second = await animeRepository.insertAnime(
        title: 'Second Show',
        folderPath: folderB.path,
      );
      await pumpFormApp(tester);
      await openAddForm(tester);

      await enterField(tester, 'anime-folder-field', folderA.path);
      expect(find.byKey(const Key('duplicate-folder-warning')), findsOneWidget);
      expect(
        find.text(
          'This folder is already linked to "First Show". You can still save.',
        ),
        findsOneWidget,
      );

      final freshFolder = fixture.createAnimeFolder('Fresh Folder');
      await enterField(tester, 'anime-folder-field', freshFolder.path);
      expect(find.byKey(const Key('duplicate-folder-warning')), findsNothing);

      // Cancel the add form, then confirm editing a record does not warn about
      // its own folder while still warning about another record's folder.
      await tapFinder(tester, find.byKey(const Key('cancel-anime-button')));
      await openEditForm(tester, first.id);
      expect(find.byKey(const Key('duplicate-folder-warning')), findsNothing);

      await enterField(tester, 'anime-folder-field', folderB.path);
      expect(find.byKey(const Key('duplicate-folder-warning')), findsOneWidget);
      expect(
        find.text(
          'This folder is already linked to "Second Show". You can still save.',
        ),
        findsOneWidget,
      );
      await tapFinder(tester, find.byKey(const Key('cancel-anime-button')));

      // A duplicate folder is only a warning; saving is still allowed.
      await openAddForm(tester);
      await enterField(tester, 'anime-title-field', 'Duplicate Save');
      await enterField(tester, 'anime-folder-field', folderA.path);
      expect(find.byKey(const Key('duplicate-folder-warning')), findsOneWidget);
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));
      expect(find.text('Anime added.'), findsOneWidget);
      expect(await animeRepository.getAllAnime(), hasLength(3));
      expect(second.id, isNot(first.id));
    },
  );

  testWidgets(
    'edit prefills fields, preserves scanner fields, and replaces then removes poster',
    (tester) async {
      await setLargeView(tester);
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      final folder = fixture.createAnimeFolder(
        'Edit Flow',
        files: ['episode01.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Original Title',
          folderPath: folder.path,
          description: 'Original description',
          episodeCurrent: 3,
          episodeTotal: 12,
          watchStatus: WatchStatusValues.watching,
          isFavorite: true,
          categoryIds: [action.id],
          newPosterSourcePath: oldSource.path,
        ),
      );
      final scannerTime = DateTime.utc(2025, 5, 6, 7, 8, 9);
      await animeRepository.updateAnime(
        (await animeRepository.getAnimeById(created.id))!.copyWith(
          videoCount: const Value(7),
          lastScannedAt: Value(scannerTime),
        ),
      );
      final oldThumbnail = created.thumbnailPath!;
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(oldThumbnail),
      );
      expect(oldPosterFile.existsSync(), isTrue);

      await pumpFormApp(tester);
      await openEditForm(tester, created.id);

      expect(fieldText(tester, 'anime-title-field'), 'Original Title');
      expect(fieldText(tester, 'anime-folder-field'), p.normalize(folder.path));
      expect(fieldText(tester, 'episode-current-field'), '3');
      expect(fieldText(tester, 'episode-total-field'), '12');
      expect(
        fieldText(tester, 'anime-description-field'),
        'Original description',
      );
      expect(
        tester
            .widget<SwitchListTile>(find.byKey(const Key('favourite-switch')))
            .value,
        isTrue,
      );
      expect(
        tester
            .widget<SegmentedButton<String>>(
              find.byKey(const Key('watch-status-selector')),
            )
            .selected,
        {WatchStatusValues.watching},
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(ValueKey('category-chip-${action.id}')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<FilterChip>(
              find.byKey(ValueKey('category-chip-${drama.id}')),
            )
            .selected,
        isFalse,
      );
      expect(find.byKey(const Key('poster-preview')), findsOneWidget);
      expect(find.text('Change image'), findsOneWidget);
      expect(find.byKey(const Key('remove-poster-button')), findsOneWidget);

      // Replace the poster while editing fields, categories, and status.
      final newBytes = [9, 8, 7, 6, 5];
      final newSource = fixture.writeFile('sources/new.webp', newBytes);
      await enterField(tester, 'anime-title-field', 'Updated Title');
      await enterField(
        tester,
        'anime-description-field',
        'Updated description',
      );
      await enterField(tester, 'episode-current-field', '20');
      await tapFinder(
        tester,
        find.descendant(
          of: find.byKey(const Key('watch-status-selector')),
          matching: find.text('Dropped'),
        ),
      );
      await tapFinder(tester, find.byKey(const Key('favourite-switch')));
      await tapFinder(
        tester,
        find.byKey(ValueKey('category-chip-${action.id}')),
      );
      await tapFinder(
        tester,
        find.byKey(ValueKey('category-chip-${drama.id}')),
      );
      fakePicker.imageResults.add(newSource.path);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.text('Anime updated.'), findsOneWidget);

      final updated = (await animeRepository.getAnimeById(created.id))!;
      expect(updated.title, 'Updated Title');
      expect(updated.description, 'Updated description');
      expect(updated.episodeCurrent, 20);
      expect(updated.episodeTotal, 12);
      expect(updated.watchStatus, WatchStatusValues.dropped);
      expect(updated.isFavorite, isFalse);
      expect(updated.videoCount, 7);
      expect(updated.lastScannedAt, scannerTime);
      expect(updated.createdAt, created.createdAt);
      expect(updated.thumbnailPath, isNot(oldThumbnail));
      expect(
        (await animeRepository.getCategoriesForAnime(created.id))
            .map((category) => category.name),
        ['Drama'],
      );
      expect(oldPosterFile.existsSync(), isFalse);
      final newPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(updated.thumbnailPath!),
      );
      expect(newPosterFile.existsSync(), isTrue);
      expect(newPosterFile.readAsBytesSync(), newBytes);
      expect(newSource.readAsBytesSync(), newBytes);
      expect(fixture.snapshotDirectory(folder), folderSnapshot);

      // Let the confirmation SnackBar dismiss before reopening the form so it
      // cannot obscure the bottom action bar.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      // Reopen and remove the poster.
      await openEditForm(tester, created.id);
      expect(find.byKey(const Key('poster-preview')), findsOneWidget);
      await tapFinder(tester, find.byKey(const Key('remove-poster-button')));
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
      expect(find.text('Choose image'), findsOneWidget);
      expect(find.byKey(const Key('remove-poster-button')), findsNothing);
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.text('Anime updated.'), findsOneWidget);
      final removed = (await animeRepository.getAnimeById(created.id))!;
      expect(removed.thumbnailPath, isNull);
      expect(removed.videoCount, 7);
      expect(removed.lastScannedAt, scannerTime);
      expect(newPosterFile.existsSync(), isFalse);
      expect(fixture.listThumbnails(), isEmpty);
      expect(fixture.snapshotDirectory(folder), folderSnapshot);
    },
  );

  testWidgets(
    'failed poster replacement on edit preserves the record and old poster',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder('Safe Edit');
      final oldSource = fixture.writeTinyPng('sources/old.png');
      final newSource = fixture.writeFile('sources/new.png', [4, 4, 4, 4]);
      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Stable Title',
          folderPath: folder.path,
          newPosterSourcePath: oldSource.path,
        ),
      );
      final oldThumbnail = created.thumbnailPath!;
      final oldPosterFile = File(
        fixture.storagePaths.thumbnailFilePath(oldThumbnail),
      );
      expect(oldPosterFile.existsSync(), isTrue);

      await db.customStatement(
        "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );

      await pumpFormApp(tester);
      await openEditForm(tester, created.id);
      await enterField(tester, 'anime-title-field', 'Should Not Apply');
      fakePicker.imageResults.add(newSource.path);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.byType(AnimeFormPage), findsOneWidget);
      expect(find.text('Could not update the anime record.'), findsOneWidget);
      expect(find.text('Should Not Apply'), findsWidgets);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save-anime-button')))
            .onPressed,
        isNotNull,
      );

      final after = (await animeRepository.getAnimeById(created.id))!;
      expect(after.title, 'Stable Title');
      expect(after.thumbnailPath, oldThumbnail);
      expect(oldPosterFile.existsSync(), isTrue);
      expect(fixture.listThumbnails(), hasLength(1));
      expect(fixture.listThumbnails().single.path, oldPosterFile.path);
      expect(syncThumbnails.copiedSources, [oldSource.path, newSource.path]);
      expect(syncThumbnails.deletedPaths, contains(isNot(oldThumbnail)));
      expect(newSource.existsSync(), isTrue);
    },
  );

  testWidgets(
    'failed poster copy on create keeps the form open and saves nothing',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder('Broken Poster');
      final poster = fixture.writeTinyPng('sources/cover.png');
      await pumpFormApp(tester);
      await openAddForm(tester);

      await enterField(tester, 'anime-title-field', 'Broken Poster Show');
      await enterField(tester, 'anime-folder-field', folder.path);
      fakePicker.imageResults.add(poster.path);
      await tapFinder(tester, find.byKey(const Key('choose-poster-button')));
      expect(find.byKey(const Key('poster-preview')), findsOneWidget);

      // Remove the staged source before saving so the copy step fails.
      poster.deleteSync();
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.byType(AnimeFormPage), findsOneWidget);
      expect(
        find.text('The selected poster image could not be found.'),
        findsOneWidget,
      );
      expect(await animeRepository.getAllAnime(), isEmpty);
      expect(fixture.listThumbnails(), isEmpty);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('save-anime-button')))
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('cancel discards edits and missing posters show a notice', (
    tester,
  ) async {
    await setLargeView(tester);
    final folder = fixture.createAnimeFolder('Cancel Flow');
    await pumpFormApp(tester);
    await openAddForm(tester);

    await enterField(tester, 'anime-title-field', 'Not Saved');
    await tapFinder(tester, find.byKey(const Key('cancel-anime-button')));

    expect(find.byType(LibraryPage), findsOneWidget);
    expect(find.text('Your library is empty'), findsOneWidget);
    expect(await animeRepository.getAllAnime(), isEmpty);

    final orphan = await animeRepository.insertAnime(
      title: 'Missing Poster',
      folderPath: folder.path,
      thumbnailPath: 'thumbnails/missing_poster.png',
    );
    await openEditForm(tester, orphan.id);

    expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
    expect(find.text('Poster file is missing'), findsOneWidget);
    expect(
      find.text(
        'The stored poster file could not be found. You can choose a new '
        'image or save without changing the poster.',
      ),
      findsOneWidget,
    );
    expect(find.text('Change image'), findsOneWidget);
    expect(find.byKey(const Key('remove-poster-button')), findsOneWidget);
  });

  testWidgets(
    'missing edit route shows a not-found state that returns to Anime',
    (tester) async {
      await setLargeView(tester);
      await pumpFormApp(tester);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(AnimeLibraryApp)),
      );
      container.read(routerProvider).go(AppRoutes.animeEdit(999));
      await tester.pumpAndSettle();

      expect(find.byType(AnimeFormPage), findsOneWidget);
      expect(find.text('Anime not found'), findsOneWidget);
      expect(find.byKey(const Key('not-found-back-button')), findsOneWidget);

      await tapFinder(tester, find.byKey(const Key('not-found-back-button')));
      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.text('Your library is empty'), findsOneWidget);
    },
  );

  testWidgets('non-numeric edit route shows not-found state', (tester) async {
    await setLargeView(tester);
    await pumpFormApp(tester);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(AnimeLibraryApp)),
    );
    container.read(routerProvider).go('/anime/not-a-number/edit');
    await tester.pumpAndSettle();

    expect(find.text('Anime not found'), findsOneWidget);
    expect(find.byKey(const Key('not-found-back-button')), findsOneWidget);
  });
}

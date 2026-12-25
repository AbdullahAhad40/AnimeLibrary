import 'dart:async';
import 'dart:io';

import 'package:anime_library/core/services/file_picker_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/anime_management_service.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/season_group_detector.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_file_picker.dart';
import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/fake_season_group_detector.dart';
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

File _writeStoredThumbnail(TestStorageFixture fixture, String storedPath) {
  final file = File(fixture.storagePaths.thumbnailFilePath(storedPath));
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(TestStorageFixture.tinyPngBytes);
  return file;
}

void main() {
  late TestStorageFixture fixture;
  late AppDatabase db;
  late AnimeRepository animeRepository;
  late EpisodeRepository episodeRepository;
  late SyncThumbnailStorage syncThumbnails;
  late FakeAnimeFilePicker fakePicker;
  late FakeFolderScanService scanFake;
  late AnimeManagementService service;
  late FakeSeasonGroupDetector detector;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_season_form_test_');
    db = createTestDatabase();
    animeRepository = AnimeRepository(db);
    episodeRepository = EpisodeRepository(db);
    syncThumbnails = SyncThumbnailStorage(fixture.storagePaths);
    fakePicker = FakeAnimeFilePicker();
    scanFake = FakeFolderScanService(
      defaultResult: const FolderScanResult.unknown(reason: 'test-default'),
    );
    service = AnimeManagementService(
      repository: animeRepository,
      thumbnailStorage: syncThumbnails,
      episodeRepository: episodeRepository,
    );
    detector = FakeSeasonGroupDetector();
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
      seasonGroupDetector: detector,
      overrides: [
        animeFilePickerProvider.overrideWithValue(fakePicker),
        thumbnailStorageServiceProvider.overrideWithValue(syncThumbnails),
      ],
    );
  }

  testWidgets(
    'multi-season folder shows one row per subfolder group and never Main',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder(
        'AOT-style',
        files: [
          'OVA.mkv',
          'AOTs1/e01.mkv',
          'AOTs1/e02.mkv',
          'AOTs2/e01.mkv',
          'AOTs3/e01.mkv',
          'AOTs4/e01.mkv',
        ],
      );
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folder.path: const [
            DetectedGroup(groupKey: '', videoCount: 1),
            DetectedGroup(groupKey: 'AOTs1', videoCount: 2),
            DetectedGroup(groupKey: 'AOTs2', videoCount: 1),
            DetectedGroup(groupKey: 'AOTs3', videoCount: 1),
            DetectedGroup(groupKey: 'AOTs4', videoCount: 1),
          ],
        },
      );
      await pumpFormApp(tester);
      await openAddForm(tester);
      expect(find.byKey(const Key('season-posters-section')), findsNothing);

      await enterField(tester, 'anime-folder-field', folder.path);

      final section = find.byKey(const Key('season-posters-section'));
      expect(section, findsOneWidget);
      expect(find.text('Season posters (optional)'), findsOneWidget);
      expect(
        find.text('Seasons without a poster use the main poster.'),
        findsOneWidget,
      );
      for (final key in ['AOTs1', 'AOTs2', 'AOTs3', 'AOTs4']) {
        expect(find.byKey(ValueKey('season-poster-row-$key')), findsOneWidget);
        expect(
          find.byKey(ValueKey('season-poster-placeholder-$key')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('season-poster-remove-$key')), findsNothing);
      }
      expect(
        find.descendant(of: section, matching: find.textContaining('Main')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('season-poster-row-')), findsNothing);
      expect(find.text('AOTs1 · 2 episodes'), findsOneWidget);
      expect(find.text('AOTs2 · 1 episode'), findsOneWidget);
      expect(find.text('AOTs3 · 1 episode'), findsOneWidget);
      expect(find.text('AOTs4 · 1 episode'), findsOneWidget);

      // The main poster picker is still there, untouched.
      expect(find.byKey(const Key('choose-poster-button')), findsOneWidget);
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);
      expect(detector.requestedPaths, [folder.path]);
    },
  );

  testWidgets(
    'hides the season posters section for flat, single-group, and empty folders',
    (tester) async {
      await setLargeView(tester);
      final flat = fixture.createAnimeFolder(
        'Flat',
        files: ['e01.mkv', 'e02.mkv', 'e03.mkv'],
      );
      final single = fixture.createAnimeFolder(
        'Single',
        files: ['Season 1/e01.mkv', 'Season 1/e02.mkv'],
      );
      final empty = fixture.createAnimeFolder('Empty Folder');
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          flat.path: const [DetectedGroup(groupKey: '', videoCount: 3)],
          single.path: const [
            DetectedGroup(groupKey: 'Season 1', videoCount: 2),
          ],
          empty.path: const [],
        },
      );
      await pumpFormApp(tester);
      await openAddForm(tester);

      await enterField(tester, 'anime-folder-field', flat.path);
      expect(find.byKey(const Key('season-posters-section')), findsNothing);
      expect(find.text('Season posters (optional)'), findsNothing);

      await enterField(tester, 'anime-folder-field', single.path);
      expect(find.byKey(const Key('season-posters-section')), findsNothing);

      await enterField(tester, 'anime-folder-field', empty.path);
      expect(find.byKey(const Key('season-posters-section')), findsNothing);
      expect(find.byKey(const Key('season-detection-spinner')), findsNothing);
    },
  );

  testWidgets(
    'debounces detection and shows a spinner beside the folder field',
    (tester) async {
      await setLargeView(tester);
      final folderA = fixture.createAnimeFolder('Debounce A');
      final folderB = fixture.createAnimeFolder('Debounce B');
      final completer = Completer<List<DetectedGroup>>();
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folderB.path: const [
            DetectedGroup(groupKey: 'S1', videoCount: 4),
            DetectedGroup(groupKey: 'S2', videoCount: 6),
          ],
        },
      )..pending = completer.future;
      await pumpFormApp(tester);
      await openAddForm(tester);
      expect(find.byKey(const Key('season-detection-spinner')), findsNothing);

      final field = find.byKey(const Key('anime-folder-field'));
      await tester.ensureVisible(field);
      await tester.pump();
      await tester.enterText(field, folderA.path);
      await tester.pump();
      expect(find.byKey(const Key('season-detection-spinner')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(field, folderB.path);
      await tester.pump(const Duration(milliseconds: 200));
      expect(
        detector.callCount,
        0,
        reason: 'the debounce should wait for the latest edit',
      );
      expect(find.byKey(const Key('season-detection-spinner')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      expect(detector.callCount, 1);
      expect(detector.requestedPaths, [folderB.path]);
      expect(find.byKey(const Key('season-detection-spinner')), findsOneWidget);
      expect(find.byKey(const Key('season-posters-section')), findsNothing);

      completer.complete(const [
        DetectedGroup(groupKey: 'S1', videoCount: 4),
        DetectedGroup(groupKey: 'S2', videoCount: 6),
      ]);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('season-detection-spinner')), findsNothing);
      expect(find.byKey(const Key('season-posters-section')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('season-poster-row-S1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-row-S2')),
        findsOneWidget,
      );
      expect(detector.cancelTokens.single, isNotNull);
      expect(detector.callCount, 1);
    },
  );

  testWidgets(
    'choosing, rejecting, and removing a season poster updates only that row',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder('Poster Picker');
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folder.path: const [
            DetectedGroup(groupKey: 'AOTs1', videoCount: 25),
            DetectedGroup(groupKey: 'AOTs2', videoCount: 12),
          ],
        },
      );
      final poster = fixture.writeTinyPng('sources/season1.png');
      final badFile = fixture.writeFile('sources/notes.txt', [1, 2, 3]);
      await pumpFormApp(tester);
      await openAddForm(tester);
      await enterField(tester, 'anime-folder-field', folder.path);
      expect(find.byKey(const Key('season-posters-section')), findsOneWidget);

      // Unsupported file is rejected and the row stays empty.
      fakePicker.imageResults.add(badFile.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-AOTs1')),
      );
      expect(
        find.text('Poster images must be JPG, JPEG, PNG, or WebP files.'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs1')),
        findsOneWidget,
      );

      // Valid pick only fills the chosen season.
      fakePicker.imageResults.add(poster.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-AOTs1')),
      );
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('season-poster-row-AOTs1')),
          matching: find.text('Change image'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs2')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('season-poster-row-AOTs2')),
          matching: find.text('Choose image'),
        ),
        findsOneWidget,
      );
      // The main poster stays empty.
      expect(find.byKey(const Key('poster-empty-placeholder')), findsOneWidget);

      // Remove drops the staged pick.
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-remove-AOTs1')),
      );
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs1')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('season-poster-row-AOTs1')),
          matching: find.text('Choose image'),
        ),
        findsOneWidget,
      );

      // Picking only stages the image; nothing is written and the source stays.
      expect(fixture.listThumbnails(), isEmpty);
      expect(poster.existsSync(), isTrue);
      expect(fakePicker.imageCallCount, 2);
      expect(fakePicker.lastImageInitial, folder.path);
    },
  );

  testWidgets(
    'edit mode loads existing season posters and uses group display names',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder(
        'Edit Seasons',
        files: ['AOTs1/e1.mkv', 'AOTs2/e1.mkv', 'AOTs3/e1.mkv'],
      );
      final created = await service.createAnime(
        AnimeSaveInput(title: 'Season Show', folderPath: folder.path),
      );
      final storedPath = 'thumbnails/${created.id}_s_aaaaa0.png';
      final storedFile = _writeStoredThumbnail(fixture, storedPath);
      await episodeRepository.setGroupThumbnail(
        animeId: created.id,
        groupKey: 'AOTs1',
        storedRelativePath: storedPath,
      );
      await db
          .into(db.episodeGroupTable)
          .insertOnConflictUpdate(
            EpisodeGroupTableCompanion.insert(
              animeId: created.id,
              groupKey: 'AOTs2',
              displayName: const Value('Attack on Titan Season 2'),
            ),
          );
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folder.path: const [
            DetectedGroup(groupKey: '', videoCount: 0),
            DetectedGroup(groupKey: 'AOTs1', videoCount: 2),
            DetectedGroup(groupKey: 'AOTs2', videoCount: 5),
            DetectedGroup(groupKey: 'AOTs3', videoCount: 1),
          ],
        },
      );
      await pumpFormApp(tester);
      await openEditForm(tester, created.id);

      expect(find.byKey(const Key('season-posters-section')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('season-poster-row-AOTs1')),
          matching: find.text('Change image'),
        ),
        findsOneWidget,
      );
      expect(find.text('AOTs1 · 2 episodes'), findsOneWidget);

      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs2')),
        findsNothing,
      );
      expect(
        find.text('Attack on Titan Season 2 · 5 episodes'),
        findsOneWidget,
      );

      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs3')),
        findsOneWidget,
      );
      expect(find.text('AOTs3 · 1 episode'), findsOneWidget);

      // Loading the form never changes stored posters or files.
      expect(await episodeRepository.getGroupThumbnails(created.id), {
        'AOTs1': storedPath,
      });
      expect(storedFile.existsSync(), isTrue);
      expect(fixture.listThumbnails().single.path, storedFile.path);
      expect(fakePicker.imageCallCount, 0);
    },
  );

  testWidgets(
    'changing the folder path keeps surviving posters and drops the rest from the form only',
    (tester) async {
      await setLargeView(tester);
      final folderA = fixture.createAnimeFolder(
        'Path A',
        files: ['AOTs1/e1.mkv', 'AOTs2/e1.mkv', 'AOTs3/e1.mkv'],
      );
      final folderB = fixture.createAnimeFolder(
        'Path B',
        files: ['AOTs1/e1.mkv', 'AOTs4/e1.mkv'],
      );
      final created = await service.createAnime(
        AnimeSaveInput(title: 'Moving Show', folderPath: folderA.path),
      );
      final storedPath = 'thumbnails/${created.id}_s_bbbbb1.png';
      final storedFile = _writeStoredThumbnail(fixture, storedPath);
      await episodeRepository.setGroupThumbnail(
        animeId: created.id,
        groupKey: 'AOTs1',
        storedRelativePath: storedPath,
      );
      final newPoster = fixture.writeTinyPng('sources/season2.png');
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folderA.path: const [
            DetectedGroup(groupKey: 'AOTs1', videoCount: 2),
            DetectedGroup(groupKey: 'AOTs2', videoCount: 1),
            DetectedGroup(groupKey: 'AOTs3', videoCount: 1),
          ],
          folderB.path: const [
            DetectedGroup(groupKey: 'AOTs1', videoCount: 3),
            DetectedGroup(groupKey: 'AOTs4', videoCount: 1),
          ],
        },
      );
      await pumpFormApp(tester);
      await openEditForm(tester, created.id);

      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsOneWidget,
      );
      // Stage a new poster for AOTs2 that is not stored in the database.
      fakePicker.imageResults.add(newPoster.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-AOTs2')),
      );
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs2')),
        findsOneWidget,
      );

      // Switching to a folder with different seasons keeps only surviving keys.
      await enterField(tester, 'anime-folder-field', folderB.path);
      expect(
        find.byKey(const ValueKey('season-poster-row-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-row-AOTs4')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-row-AOTs2')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('season-poster-row-AOTs3')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs4')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs4')),
        findsNothing,
      );

      // Returning to the original folder keeps AOTs1 but not the dropped draft.
      await enterField(tester, 'anime-folder-field', folderA.path);
      expect(
        find.byKey(const ValueKey('season-poster-preview-AOTs1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs2')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('season-poster-remove-AOTs2')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-AOTs3')),
        findsOneWidget,
      );

      // Neither the database row nor the stored file was removed.
      expect(await episodeRepository.getGroupThumbnails(created.id), {
        'AOTs1': storedPath,
      });
      expect(storedFile.existsSync(), isTrue);
      expect(fixture.listThumbnails().map((entity) => entity.path), [
        storedFile.path,
      ]);
      expect(
        (await animeRepository.getAnimeById(created.id))!.folderPath,
        folderA.path,
      );
      expect(newPoster.existsSync(), isTrue);
      expect(fakePicker.imageCallCount, 1);
    },
  );

  testWidgets('clearing the folder path hides the season posters section', (
    tester,
  ) async {
    await setLargeView(tester);
    final folder = fixture.createAnimeFolder(
      'Cleared',
      files: ['S1/e1.mkv', 'S2/e1.mkv'],
    );
    detector = FakeSeasonGroupDetector(
      groupsByPath: {
        folder.path: const [
          DetectedGroup(groupKey: 'S1', videoCount: 1),
          DetectedGroup(groupKey: 'S2', videoCount: 1),
        ],
      },
    );
    await pumpFormApp(tester);
    await openAddForm(tester);
    await enterField(tester, 'anime-folder-field', folder.path);
    expect(find.byKey(const Key('season-posters-section')), findsOneWidget);

    await enterField(tester, 'anime-folder-field', '');
    expect(find.byKey(const Key('season-posters-section')), findsNothing);
    expect(find.byKey(const Key('season-detection-spinner')), findsNothing);
    expect(detector.callCount, 1);
  });

  testWidgets(
    'add flow saves picked season posters and keeps the main poster empty',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder(
        'Save Seasons',
        files: ['S1/e1.mkv', 'S2/e1.mkv', 'S3/e1.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folder.path: const [
            DetectedGroup(groupKey: 'S1', videoCount: 3),
            DetectedGroup(groupKey: 'S2', videoCount: 4),
            DetectedGroup(groupKey: 'S3', videoCount: 5),
          ],
        },
      );
      final s1 = fixture.writeTinyPng('sources/s1.png');
      final s2 = fixture.writeFile('sources/s2.jpg', [5, 5, 5]);
      await pumpFormApp(tester);
      await openAddForm(tester);
      await enterField(tester, 'anime-title-field', 'Saved Seasons');
      await enterField(tester, 'anime-folder-field', folder.path);

      fakePicker.imageResults.add(s1.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-S1')),
      );
      fakePicker.imageResults.add(s2.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-S2')),
      );
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.text('Anime added.'), findsOneWidget);
      final saved = (await animeRepository.getAllAnime()).single;
      expect(saved.title, 'Saved Seasons');
      expect(saved.thumbnailPath, isNull);
      final posters = await episodeRepository.getGroupThumbnails(saved.id);
      expect(posters.keys.toSet(), {'S1', 'S2'});
      expect(
        posters['S1'],
        matches(RegExp('^thumbnails/${saved.id}_s_[a-z0-9]{6}\\.png\$')),
      );
      expect(
        posters['S2'],
        matches(RegExp('^thumbnails/${saved.id}_s_[a-z0-9]{6}\\.jpg\$')),
      );
      for (final stored in posters.values) {
        expect(
          File(fixture.storagePaths.thumbnailFilePath(stored)).existsSync(),
          isTrue,
        );
      }
      final groups = await episodeRepository.getEpisodeGroups(saved.id);
      expect(groups.map((group) => group.groupKey).toList(), ['S1', 'S2']);
      expect(fixture.listThumbnails(), hasLength(2));
      expect(syncThumbnails.copiedSources, [s1.path, s2.path]);
      expect(fixture.snapshotDirectory(folder), folderSnapshot);
      expect(s1.existsSync(), isTrue);
      expect(s2.existsSync(), isTrue);
    },
  );

  testWidgets(
    'edit flow replaces and removes season posters and cleans up old files',
    (tester) async {
      await setLargeView(tester);
      final folder = fixture.createAnimeFolder(
        'Season Edit',
        files: ['S1/e1.mkv', 'S2/e1.mkv', 'S3/e1.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      detector = FakeSeasonGroupDetector(
        groupsByPath: {
          folder.path: const [
            DetectedGroup(groupKey: 'S1', videoCount: 3),
            DetectedGroup(groupKey: 'S2', videoCount: 4),
            DetectedGroup(groupKey: 'S3', videoCount: 5),
          ],
        },
      );
      final oldS1 = fixture.writeTinyPng('sources/old-s1.png');
      final oldS2 = fixture.writeTinyPng('sources/old-s2.png');
      final newS1 = fixture.writeTinyPng('sources/new-s1.png');
      final created = await service.createAnime(
        AnimeSaveInput(
          title: 'Season Edit',
          folderPath: folder.path,
          seasonPosterChanges: [
            SeasonPosterChange(groupKey: 'S1', newSourcePath: oldS1.path),
            SeasonPosterChange(groupKey: 'S2', newSourcePath: oldS2.path),
          ],
        ),
      );
      final before = await episodeRepository.getGroupThumbnails(created.id);
      final oldS1File = File(
        fixture.storagePaths.thumbnailFilePath(before['S1']!),
      );
      final oldS2File = File(
        fixture.storagePaths.thumbnailFilePath(before['S2']!),
      );
      expect(oldS1File.existsSync(), isTrue);
      expect(oldS2File.existsSync(), isTrue);

      await pumpFormApp(tester);
      await openEditForm(tester, created.id);
      expect(
        find.byKey(const ValueKey('season-poster-preview-S1')),
        findsOneWidget,
      );

      fakePicker.imageResults.add(newS1.path);
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-choose-S1')),
      );
      await tapFinder(
        tester,
        find.byKey(const ValueKey('season-poster-remove-S2')),
      );
      expect(
        find.byKey(const ValueKey('season-poster-placeholder-S2')),
        findsOneWidget,
      );
      await tapFinder(tester, find.byKey(const Key('save-anime-button')));

      expect(find.byType(LibraryPage), findsOneWidget);
      expect(find.text('Anime updated.'), findsOneWidget);
      final after = await episodeRepository.getGroupThumbnails(created.id);
      expect(after.keys.toSet(), {'S1'});
      expect(after['S1'], isNot(before['S1']));
      final newFile = File(
        fixture.storagePaths.thumbnailFilePath(after['S1']!),
      );
      expect(newFile.existsSync(), isTrue);
      expect(oldS1File.existsSync(), isFalse);
      expect(oldS2File.existsSync(), isFalse);
      expect(fixture.listThumbnails().single.path, newFile.path);
      final groups = await episodeRepository.getEpisodeGroups(created.id);
      expect(groups.map((group) => group.groupKey).toList(), ['S1', 'S2']);
      expect(
        groups.singleWhere((group) => group.groupKey == 'S2').thumbnailPath,
        isNull,
      );
      expect(syncThumbnails.deletedPaths, containsAll(before.values));
      expect(fixture.snapshotDirectory(folder), folderSnapshot);
      expect(newS1.existsSync(), isTrue);
    },
  );

  testWidgets('failed season poster save keeps the draft and restores files', (
    tester,
  ) async {
    await setLargeView(tester);
    final folder = fixture.createAnimeFolder(
      'Season Failure',
      files: ['S1/e1.mkv', 'S2/e1.mkv'],
    );
    detector = FakeSeasonGroupDetector(
      groupsByPath: {
        folder.path: const [
          DetectedGroup(groupKey: 'S1', videoCount: 3),
          DetectedGroup(groupKey: 'S2', videoCount: 4),
        ],
      },
    );
    final oldS1 = fixture.writeTinyPng('sources/old-s1.png');
    final newS1 = fixture.writeTinyPng('sources/new-s1.png');
    final created = await service.createAnime(
      AnimeSaveInput(
        title: 'Season Failure',
        folderPath: folder.path,
        seasonPosterChanges: [
          SeasonPosterChange(groupKey: 'S1', newSourcePath: oldS1.path),
        ],
      ),
    );
    final oldStored = (await episodeRepository.getGroupThumbnails(
      created.id,
    ))['S1']!;
    final oldFile = File(fixture.storagePaths.thumbnailFilePath(oldStored));
    await db.customStatement(
      "CREATE TRIGGER block_group_update BEFORE UPDATE ON episode_group "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );

    await pumpFormApp(tester);
    await openEditForm(tester, created.id);
    fakePicker.imageResults.add(newS1.path);
    await tapFinder(
      tester,
      find.byKey(const ValueKey('season-poster-choose-S1')),
    );
    await tapFinder(tester, find.byKey(const Key('save-anime-button')));

    expect(find.byType(AnimeFormPage), findsOneWidget);
    expect(find.text('Could not save the season poster.'), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('save-anime-button')))
          .onPressed,
      isNotNull,
    );
    expect(
      find.byKey(const ValueKey('season-poster-preview-S1')),
      findsOneWidget,
    );
    expect(
      (await animeRepository.getAnimeById(created.id))!.title,
      'Season Failure',
    );
    expect(await episodeRepository.getGroupThumbnails(created.id), {
      'S1': oldStored,
    });
    expect(oldFile.existsSync(), isTrue);
    expect(fixture.listThumbnails().single.path, oldFile.path);
    expect(newS1.existsSync(), isTrue);
  });
}

import 'dart:async';
import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/core/storage/storage_paths_provider.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:anime_library/features/anime_form/anime_form_page.dart';
import 'package:anime_library/features/library/library_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Deletes managed thumbnails synchronously so widget tests avoid mixing real
/// async file IO with the fake-async test zone. File behavior itself is
/// covered by the storage and management service tests.
class _SyncDeleteThumbnailStorage extends ThumbnailStorageService {
  _SyncDeleteThumbnailStorage(this._paths) : super(_paths);

  final StoragePaths _paths;
  final List<String?> deletedPaths = [];

  @override
  Future<void> deletePoster(String? storedRelativePath) async {
    deletedPaths.add(storedRelativePath);
    if (storedRelativePath == null) {
      return;
    }
    final file = File(_paths.thumbnailFilePath(storedRelativePath));
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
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
    final db = createTestDatabase();
    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(find.text('Your library is empty'), findsOneWidget);
    expect(find.byKey(const Key('add-anime-button')), findsOneWidget);
    expect(find.byKey(const Key('empty-add-anime-button')), findsOneWidget);

    await tester.tap(find.byKey(const Key('add-anime-button')));
    await tester.pumpAndSettle();

    expect(find.byType(AnimeFormPage), findsOneWidget);
    expect(find.text('Add anime'), findsOneWidget);
  });

  testWidgets('lists registered anime and opens Edit from the row', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder('Frieren');
    final anime = await AnimeRepository(db).insertAnime(
      title: 'Frieren',
      folderPath: folder.path,
      watchStatus: WatchStatusValues.watching,
      isFavorite: true,
    );
    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    await openAnimePage(tester);

    expect(find.text('Frieren'), findsOneWidget);
    expect(find.text(p.normalize(folder.path)), findsOneWidget);
    expect(find.text('Watching'), findsOneWidget);
    expect(
      find.byKey(ValueKey('favourite-indicator-${anime.id}')),
      findsOneWidget,
    );
    expect(find.byKey(ValueKey('edit-anime-${anime.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('delete-anime-${anime.id}')), findsOneWidget);

    await tester.tap(find.byKey(ValueKey('edit-anime-${anime.id}')));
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
      final categoryRepository = CategoryRepository(db);
      final category = await categoryRepository.createCategory('Action');
      final folder = fixture.createAnimeFolder(
        'DeleteMe',
        files: ['episode01.mkv'],
      );
      final folderSnapshot = fixture.snapshotDirectory(folder);
      final posterFile = File(
        p.join(fixture.thumbnailsDirectory, '1_poster.jpg'),
      )..writeAsBytesSync([1, 2, 3]);
      final syncThumbnails = _SyncDeleteThumbnailStorage(fixture.storagePaths);
      final anime = await animeRepository.insertAnime(
        title: 'Delete Me',
        folderPath: folder.path,
        thumbnailPath: 'thumbnails/1_poster.jpg',
      );
      await animeRepository.setCategoriesForAnime(anime.id, [category.id]);

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
        overrides: [
          thumbnailStorageServiceProvider.overrideWithValue(syncThumbnails),
        ],
      );
      await openAnimePage(tester);

      await tester.tap(find.byKey(ValueKey('delete-anime-${anime.id}')));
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

      await tester.tap(find.byKey(ValueKey('delete-anime-${anime.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
      await tester.pumpAndSettle();

      expect(syncThumbnails.deletedPaths, ['thumbnails/1_poster.jpg']);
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

  testWidgets(
    'delete failure shows a message and keeps the record and poster',
    (tester) async {
      await setLargeView(tester);
      final db = createTestDatabase();
      final animeRepository = AnimeRepository(db);
      final folder = fixture.createAnimeFolder('Protected');
      final posterFile = File(
        p.join(fixture.thumbnailsDirectory, 'safe_poster.png'),
      )..writeAsBytesSync([9, 9]);
      final anime = await animeRepository.insertAnime(
        title: 'Protected Show',
        folderPath: folder.path,
        thumbnailPath: 'thumbnails/safe_poster.png',
      );
      await db.customStatement(
        "CREATE TRIGGER block_anime_delete BEFORE DELETE ON anime "
        "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
      );

      await pumpTestApp(
        tester,
        database: db,
        storagePaths: fixture.storagePaths,
      );
      await openAnimePage(tester);

      await tester.tap(find.byKey(ValueKey('delete-anime-${anime.id}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-delete-anime-button')));
      await tester.pumpAndSettle();

      expect(find.text('Could not delete the anime record.'), findsOneWidget);
      expect(await animeRepository.getAnimeById(anime.id), isNotNull);
      expect(posterFile.existsSync(), isTrue);
      expect(find.text('Protected Show'), findsOneWidget);
    },
  );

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
        animeListProvider.overrideWith((ref) {
          attempts++;
          if (shouldFail) {
            return Stream<List<AnimeRecord>>.error(
              const PersistenceException('Could not load anime records.'),
            );
          }
          return Stream<List<AnimeRecord>>.value(const []);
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

  testWidgets('shows a loading indicator while the anime stream is pending', (
    tester,
  ) async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final controller = StreamController<List<AnimeRecord>>();
    addTearDown(controller.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          storagePathsProvider.overrideWithValue(fixture.storagePaths),
          animeListProvider.overrideWith((ref) => controller.stream),
        ],
        child: const MaterialApp(home: LibraryPage()),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    controller.add(const []);
    await tester.pumpAndSettle();

    expect(find.text('Your library is empty'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}

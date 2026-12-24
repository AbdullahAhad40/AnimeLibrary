import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/features/more/categories_page.dart';
import 'package:anime_library/features/more/more_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

Future<void> pumpApp(
  WidgetTester tester, {
  required AppDatabase database,
  StoragePathsOptions? storage,
}) async {
  await pumpTestApp(
    tester,
    database: database,
    storagePaths: storage?.toStoragePaths(),
  );
}

class StoragePathsOptions {
  const StoragePathsOptions({
    required this.userDataDirectory,
    required this.usesAppDataFallback,
  });

  final String userDataDirectory;
  final bool usesAppDataFallback;

  StoragePaths toStoragePaths() {
    return testStoragePaths(
      userDataDirectory: userDataDirectory,
      usesAppDataFallback: usesAppDataFallback,
    );
  }
}

Future<void> openMore(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('More'),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> openSettings(WidgetTester tester) async {
  await openMore(tester);
  expect(find.byType(MorePage), findsOneWidget);
  await tester.tap(find.byKey(const Key('more-row-settings')));
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget);
}

Future<void> openCategories(WidgetTester tester) async {
  await openMore(tester);
  await tester.tap(find.byKey(const Key('more-row-categories')));
  await tester.pumpAndSettle();
  expect(find.byType(CategoriesPage), findsOneWidget);
}

Future<void> submitCategoryDialog(
  WidgetTester tester, {
  required String confirmLabel,
  required String name,
}) async {
  await tester.enterText(find.byType(TextFormField), name);
  await tester.tap(find.widgetWithText(FilledButton, confirmLabel));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'manages categories in Categories and preserves anime when deleting',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = createTestDatabase();
      final categoryRepository = CategoryRepository(db);
      final animeRepository = AnimeRepository(db);
      final action = await categoryRepository.createCategory('Action');
      final anime = await animeRepository.insertAnime(
        title: 'Frieren',
        folderPath: p.join(
          Directory.systemTemp.path,
          'anime-library-tests',
          'frieren',
        ),
      );
      await animeRepository.setCategoriesForAnime(anime.id, [action.id]);

      await pumpApp(tester, database: db);
      await openCategories(tester);

      expect(find.text('Action'), findsOneWidget);
      expect(find.text('1 anime'), findsOneWidget);
      expect(find.text('Local data is stored in AppData'), findsNothing);

      // Add a category and check empty-name validation.
      await tester.tap(find.byKey(const Key('add-category-button')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Category name'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a category name.'), findsOneWidget);

      await submitCategoryDialog(
        tester,
        confirmLabel: 'Add',
        name: '  Drama  ',
      );
      expect(find.text('Drama'), findsOneWidget);
      expect(find.text('0 anime'), findsOneWidget);

      // Duplicate names are rejected with a friendly message.
      await tester.tap(find.byKey(const Key('add-category-button')));
      await tester.pumpAndSettle();
      await submitCategoryDialog(tester, confirmLabel: 'Add', name: 'action');
      expect(
        find.text('A category named "action" already exists.'),
        findsOneWidget,
      );
      expect((await categoryRepository.getCategories()).map((c) => c.name), [
        'Action',
        'Drama',
      ]);

      // Rename a category.
      await tester.tap(find.byTooltip('Rename Action'));
      await tester.pumpAndSettle();
      expect(find.text('Rename category'), findsOneWidget);
      expect(find.text('Action'), findsWidgets);
      await submitCategoryDialog(
        tester,
        confirmLabel: 'Rename',
        name: 'Adventure',
      );
      expect(find.text('Adventure'), findsOneWidget);
      expect(find.text('Action'), findsNothing);
      expect(find.text('1 anime'), findsOneWidget);
      expect((await categoryRepository.getCategories()).map((c) => c.name), [
        'Adventure',
        'Drama',
      ]);

      // Deleting confirms the associated anime count and preserves anime.
      await tester.tap(find.byTooltip('Delete Adventure'));
      await tester.pumpAndSettle();
      expect(find.text('Delete category?'), findsOneWidget);
      final confirmationText = tester.widget<Text>(
        find.textContaining('remove it from 1 anime'),
      );
      expect(confirmationText.data, contains('Anime records are preserved'));
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Adventure'), findsOneWidget);
      expect((await categoryRepository.getCategories()).map((c) => c.name), [
        'Adventure',
        'Drama',
      ]);

      await tester.tap(find.byTooltip('Delete Adventure'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Adventure'), findsNothing);
      expect(find.text('Drama'), findsOneWidget);
      expect((await categoryRepository.getCategories()).map((c) => c.name), [
        'Drama',
      ]);

      final preservedAnime = await animeRepository.getAnimeById(anime.id);
      expect(preservedAnime, isNotNull);
      expect(preservedAnime!.title, 'Frieren');
      expect(await animeRepository.getCategoriesForAnime(anime.id), isEmpty);
    },
  );

  testWidgets('adds categories from the Categories dialog and reorders them', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final db = createTestDatabase();
    await pumpApp(tester, database: db);
    await openCategories(tester);

    expect(find.text('No categories yet'), findsOneWidget);

    for (final name in ['Alpha', 'Beta', 'Gamma']) {
      await tester.tap(find.byKey(const Key('add-category-button')));
      await tester.pumpAndSettle();
      await submitCategoryDialog(tester, confirmLabel: 'Add', name: name);
      expect(find.text(name), findsOneWidget);
    }

    var categories = await CategoryRepository(db).getCategories();
    expect(categories.map((c) => c.name), ['Alpha', 'Beta', 'Gamma']);

    final handles = find.byIcon(Icons.drag_handle);
    expect(handles, findsNWidgets(3));

    // Drag the first category below the second category.
    final gesture = await tester.startGesture(tester.getCenter(handles.first));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveBy(const Offset(0, 60));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    categories = await CategoryRepository(db).getCategories();
    expect(categories.map((c) => c.name), ['Beta', 'Alpha', 'Gamma']);
    expect(categories.map((c) => c.sortOrder), [0, 1, 2]);
  });

  testWidgets('shows the AppData fallback notice once and persists dismissal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const fallbackPath = r'C:\Test\AppData\AnimeLibrary\userdata';
    final db = createTestDatabase();
    await pumpApp(
      tester,
      database: db,
      storage: const StoragePathsOptions(
        userDataDirectory: fallbackPath,
        usesAppDataFallback: true,
      ),
    );
    await openSettings(tester);

    expect(find.text('Local data is stored in AppData'), findsOneWidget);
    expect(find.text(fallbackPath), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Local data is stored in AppData'), findsNothing);
    expect(await SettingsRepository(db).isFallbackNoticeDismissed(), isTrue);

    // Relaunch with the same database; the dismissed notice stays hidden.
    await tester.pumpWidget(const SizedBox());
    await pumpApp(
      tester,
      database: db,
      storage: const StoragePathsOptions(
        userDataDirectory: fallbackPath,
        usesAppDataFallback: true,
      ),
    );
    await openSettings(tester);
    expect(find.text('Local data is stored in AppData'), findsNothing);
    expect(find.text(fallbackPath), findsNothing);
  });

  testWidgets('persists theme and categories across application restarts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final tempDirectory = Directory.systemTemp.createTempSync(
      'anime_library_settings_test_',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    final databaseFile = File(p.join(tempDirectory.path, 'library.sqlite'));

    AppDatabase openDatabase() {
      return createAppDatabase(
        DatabaseConnection(
          NativeDatabase(databaseFile),
          closeStreamsSynchronously: true,
        ),
      );
    }

    MaterialApp materialApp() =>
        tester.widget<MaterialApp>(find.byType(MaterialApp));

    final firstDatabase = openDatabase();
    await pumpApp(tester, database: firstDatabase);
    await openSettings(tester);

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(materialApp().themeMode, ThemeMode.dark);

    await openCategories(tester);
    await tester.tap(find.byKey(const Key('add-category-button')));
    await tester.pumpAndSettle();
    await submitCategoryDialog(tester, confirmLabel: 'Add', name: 'Seasonal');
    expect(find.text('Seasonal'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await firstDatabase.close();
    expect(databaseFile.existsSync(), isTrue);

    final secondDatabase = openDatabase();
    await pumpApp(tester, database: secondDatabase);
    expect(materialApp().themeMode, ThemeMode.dark);

    await openSettings(tester);
    final segmented = tester.widget<SegmentedButton<ThemeMode>>(
      find.byType(SegmentedButton<ThemeMode>),
    );
    expect(segmented.selected, {ThemeMode.dark});
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).brightness,
      Brightness.dark,
    );

    await openCategories(tester);
    expect(find.text('Seasonal'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await secondDatabase.close();
  });
}

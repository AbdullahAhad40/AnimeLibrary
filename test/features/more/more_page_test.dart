import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/features/more/about_page.dart';
import 'package:anime_library/features/more/backup_page.dart';
import 'package:anime_library/features/more/categories_page.dart';
import 'package:anime_library/features/more/more_page.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:anime_library/features/stats/statistics_page.dart';
import 'package:anime_library/shared/widgets/app_brand_mark.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

Future<void> setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// Scrolls the Categories page until the Quick add button is visible.
Future<void> scrollToQuickAdd(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const Key('quick-add-genres-button')),
    200,
    scrollable: find
        .descendant(
          of: find.byType(CategoriesPage),
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.pumpAndSettle();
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

Future<void> goBack(WidgetTester tester) async {
  await tester.pageBack();
  await tester.pumpAndSettle();
  expect(find.byType(MorePage), findsOneWidget);
}

void main() {
  testWidgets('More landing shows branding, version, and working rows', (
    tester,
  ) async {
    await setLargeView(tester);
    await pumpTestApp(tester);
    await openMore(tester);

    expect(find.byType(MorePage), findsOneWidget);
    // The logo image has no height until its asset resolves, so the sliver
    // treats it as offstage in tests; look it up without that filter.
    final logo = tester.widget<AppFullLogo>(
      find.byKey(const Key('more-logo'), skipOffstage: false),
    );
    expect(logo.width, 140);
    final versionText = tester.widget<Text>(
      find.byKey(const Key('more-version')),
    );
    expect(versionText.data, startsWith('アニメライブラリ  v'));

    for (final key in [
      'more-row-categories',
      'more-row-stats',
      'more-row-backup',
      'more-row-settings',
      'more-row-about',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(find.text('Genres and custom'), findsOneWidget);
    expect(find.text('Export or import zip'), findsOneWidget);
    expect(find.text('Theme, library, tracking'), findsOneWidget);

    await tester.tap(find.byKey(const Key('more-row-categories')));
    await tester.pumpAndSettle();
    expect(find.byType(CategoriesPage), findsOneWidget);
    await goBack(tester);

    await tester.tap(find.byKey(const Key('more-row-stats')));
    await tester.pumpAndSettle();
    expect(find.byType(StatisticsPage), findsOneWidget);
    await goBack(tester);

    await tester.tap(find.byKey(const Key('more-row-backup')));
    await tester.pumpAndSettle();
    expect(find.byType(BackupPage), findsOneWidget);
    await goBack(tester);

    await tester.tap(find.byKey(const Key('more-row-settings')));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsPage), findsOneWidget);
    expect(find.byType(SegmentedButton<ThemeMode>), findsOneWidget);
    await goBack(tester);

    await tester.tap(find.byKey(const Key('more-row-about')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutPage), findsOneWidget);
  });

  testWidgets('About shows the version and the data folder path', (
    tester,
  ) async {
    await setLargeView(tester);
    const dataFolder = r'C:\Test\AppData\AnimeLibrary\userdata';
    await pumpTestApp(
      tester,
      storagePaths: testStoragePaths(userDataDirectory: dataFolder),
    );
    await openMore(tester);
    await tester.tap(find.byKey(const Key('more-row-about')));
    await tester.pumpAndSettle();

    final version = tester.widget<Text>(find.byKey(const Key('about-version')));
    expect(version.data, startsWith('Version '));
    final folder = tester.widget<SelectableText>(
      find.byKey(const Key('about-data-folder')),
    );
    expect(folder.data, dataFolder);
  });

  testWidgets('Categories shows its helper line and Quick add genres', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final categories = CategoryRepository(db);
    await categories.createCategory('Action');
    await pumpTestApp(tester, database: db);
    await openMore(tester);
    await tester.tap(find.byKey(const Key('more-row-categories')));
    await tester.pumpAndSettle();

    expect(
      tester.widget<Text>(find.byKey(const Key('categories-helper'))).data,
      'Categories appear as options when adding or editing an anime',
    );

    await scrollToQuickAdd(tester);
    await tester.tap(find.byKey(const Key('quick-add-genres-button')));
    await tester.pumpAndSettle();

    final afterFirstAdd = await categories.getCategories();
    expect(
      afterFirstAdd.map((category) => category.name),
      containsAll([
        'Action',
        'Adventure',
        'Comedy',
        'Drama',
        'Fantasy',
        'Sci-Fi',
        'Isekai',
      ]),
    );
    // "Action" already existed so it was not added twice.
    expect(
      afterFirstAdd.where((category) => category.name == 'Action'),
      hasLength(1),
    );
    expect(afterFirstAdd, hasLength(15));
    expect(find.text('Added 14 genres.'), findsOneWidget);

    // Let the first snackbar disappear so it does not cover the button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Added 14 genres.'), findsNothing);

    // Adding the genres pushes the button below the fold again.
    await scrollToQuickAdd(tester);
    await tester.tap(find.byKey(const Key('quick-add-genres-button')));
    await tester.pumpAndSettle();
    final afterSecondAdd = await categories.getCategories();
    expect(afterSecondAdd, hasLength(afterFirstAdd.length));
    expect(
      find.text('All common genres are already in your list.'),
      findsOneWidget,
    );
  });
}

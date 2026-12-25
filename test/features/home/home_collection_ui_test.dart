import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

typedef HomeHarness = ({
  AppDatabase db,
  TestStorageFixture fixture,
  AnimeRepository animeRepo,
  HomeCollectionRepository homeRepo,
});

Future<HomeHarness> _pumpHome(
  WidgetTester tester, {
  AppDatabase? database,
  TestStorageFixture? fixture,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final storage =
      fixture ?? TestStorageFixture.create('anime_library_home_ui_test_');
  if (fixture == null) {
    addTearDown(storage.dispose);
  }
  final db = database ?? createTestDatabase();
  await pumpTestApp(tester, database: db, storagePaths: storage.storagePaths);
  return (
    db: db,
    fixture: storage,
    animeRepo: AnimeRepository(db),
    homeRepo: HomeCollectionRepository(db),
  );
}

Future<AnimeRecord> _insertAnime(
  HomeHarness harness,
  String title, {
  bool favorite = false,
}) {
  final folder = harness.fixture.createAnimeFolder(title);
  return harness.animeRepo.insertAnime(
    title: title,
    folderPath: folder.path,
    isFavorite: favorite,
  );
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

Future<HomeTab> _createCollection(HomeHarness harness, String name) {
  return harness.homeRepo.createCollection(name);
}

Future<void> _tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openCollectionMenu(WidgetTester tester) {
  return _tapAndSettle(tester, find.byKey(const Key('home-collection-menu')));
}

Future<void> _startSelection(WidgetTester tester) {
  return _tapAndSettle(tester, find.byKey(const Key('home-select-button')));
}

Future<void> _tapCard(WidgetTester tester, int animeId) {
  return _tapAndSettle(
    tester,
    find.byKey(ValueKey('home-anime-card-$animeId')),
  );
}

Future<void> _closeSnackBar(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Finder _insideDialog(String dialogKey, Finder matching) {
  return find.descendant(of: find.byKey(Key(dialogKey)), matching: matching);
}

void main() {
  testWidgets('Default collection is selected on first load and empty', (
    tester,
  ) async {
    await _pumpHome(tester);

    expect(find.byKey(const Key('home-collection-tabs')), findsOneWidget);
    expect(
      find.byKey(const Key('home-collection-tab-default')),
      findsOneWidget,
    );
    expect(find.text('Default'), findsOneWidget);
    expect(find.byKey(const Key('home-empty-default')), findsOneWidget);
    expect(find.text('No favourites yet'), findsOneWidget);
    expect(find.byKey(const Key('home-collection-grid')), findsNothing);
    expect(find.byKey(const Key('home-search-field')), findsNothing);
    expect(find.byKey(const Key('home-selection-count')), findsNothing);
    expect(find.byKey(const Key('continue-watching-row')), findsNothing);
  });

  testWidgets(
    'favourites appear in Default live and unfavouriting removes them',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show');
      final beta = await _insertAnime(harness, 'Beta Show');
      await _settle(tester);
      expect(find.byKey(const Key('home-empty-default')), findsOneWidget);

      final seasonal = await _createCollection(harness, 'Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );

      await harness.animeRepo.setAnimeFavorite(
        animeId: alpha.id,
        isFavorite: true,
      );
      await _settle(tester);
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
      expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsNothing);

      await harness.animeRepo.setAnimeFavorite(
        animeId: beta.id,
        isFavorite: true,
      );
      await _settle(tester);
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('home-anime-card-${beta.id}')),
        findsOneWidget,
      );

      await harness.animeRepo.setAnimeFavorite(
        animeId: alpha.id,
        isFavorite: false,
      );
      await _settle(tester);
      expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
      expect(
        find.byKey(ValueKey('home-anime-card-${beta.id}')),
        findsOneWidget,
      );

      // Unfavouriting only clears Default membership; custom collections stay and
      // the anime itself remains in the library.
      final memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id]?.contains(seasonal.id), isTrue);
      final stored = await harness.animeRepo.getAnimeById(alpha.id);
      expect(stored, isNotNull);
      expect(stored!.isFavorite, isFalse);
    },
  );

  testWidgets(
    'creates a custom collection through the dialog and validates names',
    (tester) async {
      final harness = await _pumpHome(tester);

      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-new-collection-button')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('collection-name-field')),
        'Seasonal',
      );
      await _tapAndSettle(
        tester,
        find.byKey(const Key('collection-name-save')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsNothing);
      expect(find.text('Collection "Seasonal" created.'), findsOneWidget);

      final collections = await harness.homeRepo.getCollections();
      final seasonal = collections.firstWhere((c) => c.name == 'Seasonal');
      expect(
        find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
        findsOneWidget,
      );
      await _closeSnackBar(tester);

      // Duplicate names are rejected inline without closing the dialog.
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-new-collection-button')),
      );
      await tester.enterText(
        find.byKey(const Key('collection-name-field')),
        'seasonal',
      );
      await _tapAndSettle(
        tester,
        find.byKey(const Key('collection-name-save')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsOneWidget);
      expect(find.byKey(const Key('collection-name-error')), findsOneWidget);

      // Blank names are rejected too.
      await tester.enterText(
        find.byKey(const Key('collection-name-field')),
        '   ',
      );
      await _tapAndSettle(
        tester,
        find.byKey(const Key('collection-name-save')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsOneWidget);
      expect(find.byKey(const Key('collection-name-error')), findsOneWidget);

      await _tapAndSettle(
        tester,
        find.byKey(const Key('collection-name-cancel')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsNothing);
      expect(
        (await harness.homeRepo.getCollections()).where((c) => !c.isDefault),
        hasLength(1),
      );

      // Selecting the empty custom collection shows its empty state and the
      // Go to Default action switches back.
      await _tapAndSettle(
        tester,
        find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
      );
      expect(find.byKey(const Key('home-empty-collection')), findsOneWidget);
      expect(find.text('No anime in this collection'), findsOneWidget);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-empty-go-default')),
      );
      expect(find.byKey(const Key('home-empty-default')), findsOneWidget);
    },
  );

  testWidgets('renames Default and keeps move/delete hidden for it', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    await _createCollection(harness, 'Seasonal');
    await _settle(tester);

    await _openCollectionMenu(tester);
    expect(find.byKey(const Key('home-collection-rename')), findsOneWidget);
    expect(find.byKey(const Key('home-collection-move-left')), findsNothing);
    expect(find.byKey(const Key('home-collection-move-right')), findsNothing);
    expect(find.byKey(const Key('home-collection-delete')), findsNothing);

    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-collection-rename')),
    );
    expect(find.byKey(const Key('collection-name-dialog')), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const Key('collection-name-field')),
    );
    expect(field.controller?.text, 'Default');

    // Renaming to an existing collection name fails inline.
    await tester.enterText(
      find.byKey(const Key('collection-name-field')),
      'Seasonal',
    );
    await _tapAndSettle(tester, find.byKey(const Key('collection-name-save')));
    expect(find.byKey(const Key('collection-name-error')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('collection-name-field')),
      'Favourites',
    );
    await _tapAndSettle(tester, find.byKey(const Key('collection-name-save')));
    expect(find.text('Collection renamed to "Favourites".'), findsOneWidget);

    final collections = await harness.homeRepo.getCollections();
    final defaultCollection = collections.firstWhere((c) => c.isDefault);
    expect(defaultCollection.name, 'Favourites');
    expect(defaultCollection.isDefault, isTrue);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-collection-tab-default')),
        matching: find.text('Favourites'),
      ),
      findsOneWidget,
    );
    await _closeSnackBar(tester);

    // Still protected after the rename.
    await _openCollectionMenu(tester);
    expect(find.byKey(const Key('home-collection-rename')), findsOneWidget);
    expect(find.byKey(const Key('home-collection-delete')), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
  });

  testWidgets('custom collections reorder with Move left and Move right', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    final alpha = await _createCollection(harness, 'Alpha');
    final beta = await _createCollection(harness, 'Beta');
    final gamma = await _createCollection(harness, 'Gamma');
    await _settle(tester);

    Future<List<String>> names() async =>
        (await harness.homeRepo.getCollections()).map((c) => c.name).toList();

    expect(await names(), ['Default', 'Alpha', 'Beta', 'Gamma']);

    Future<void> move(String actionKey) async {
      await _openCollectionMenu(tester);
      await _tapAndSettle(tester, find.byKey(Key(actionKey)));
      await _settle(tester);
    }

    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${gamma.id}')),
    );
    await move('home-collection-move-left');
    expect(await names(), ['Default', 'Alpha', 'Gamma', 'Beta']);

    await move('home-collection-move-left');
    expect(await names(), ['Default', 'Gamma', 'Alpha', 'Beta']);

    await move('home-collection-move-right');
    expect(await names(), ['Default', 'Alpha', 'Gamma', 'Beta']);

    // Default always stays first even if selection falls back to it.
    final betaX = tester
        .getTopLeft(find.byKey(ValueKey('home-collection-tab-${beta.id}')))
        .dx;
    final gammaX = tester
        .getTopLeft(find.byKey(ValueKey('home-collection-tab-${gamma.id}')))
        .dx;
    expect(gammaX, lessThan(betaX));

    // Move right on the last custom collection is a no-op.
    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${beta.id}')),
    );
    await move('home-collection-move-right');
    expect(await names(), ['Default', 'Alpha', 'Gamma', 'Beta']);

    // Move left on the first custom collection keeps Default first.
    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${alpha.id}')),
    );
    await move('home-collection-move-left');
    expect(await names(), ['Default', 'Alpha', 'Gamma', 'Beta']);
  });

  testWidgets('deletes a custom collection after confirmation, keeping anime', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
    final seasonal = await _createCollection(harness, 'Seasonal');
    await harness.homeRepo.applyCollectionChanges(
      animeIds: [alpha.id],
      addCollectionIds: [seasonal.id],
    );
    await _settle(tester);

    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
    );
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsOneWidget);

    await _openCollectionMenu(tester);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-collection-delete')),
    );
    expect(find.byKey(const Key('delete-collection-dialog')), findsOneWidget);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('delete-collection-cancel')),
    );
    expect(find.byKey(const Key('delete-collection-dialog')), findsNothing);
    expect(
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
      findsOneWidget,
    );

    await _openCollectionMenu(tester);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-collection-delete')),
    );
    await _tapAndSettle(
      tester,
      find.byKey(const Key('delete-collection-confirm')),
    );
    await _settle(tester);

    expect(find.text('Collection "Seasonal" deleted.'), findsOneWidget);
    expect(
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
      findsNothing,
    );
    final collections = await harness.homeRepo.getCollections();
    expect(collections.map((c) => c.name), ['Default']);

    // Selection falls back to Default, where the favourite anime remains.
    expect(find.byKey(const Key('home-empty-default')), findsNothing);
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsOneWidget);
    final stored = await harness.animeRepo.getAnimeById(alpha.id);
    expect(stored, isNotNull);
    expect(stored!.isFavorite, isTrue);
    final memberships = await harness.homeRepo.getMemberships();
    expect(memberships[alpha.id], isNot(contains(seasonal.id)));
  });

  testWidgets('selection mode, Escape, long press and tab changes behave', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
    final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
    final seasonal = await _createCollection(harness, 'Seasonal');
    await harness.homeRepo.applyCollectionChanges(
      animeIds: [alpha.id],
      addCollectionIds: [seasonal.id],
    );
    await _settle(tester);

    await _startSelection(tester);
    expect(find.byKey(const Key('home-select-button')), findsNothing);
    expect(
      tester.widget<Text>(find.byKey(const Key('home-selection-count'))).data,
      '0 selected',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('home-add-to-collections-button')),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<OutlinedButton>(
            find.byKey(const Key('home-remove-from-home-button')),
          )
          .onPressed,
      isNull,
    );

    await _tapCard(tester, alpha.id);
    expect(
      tester.widget<Text>(find.byKey(const Key('home-selection-count'))).data,
      '1 selected',
    );
    expect(
      tester
          .widget<FilledButton>(
            find.byKey(const Key('home-add-to-collections-button')),
          )
          .onPressed,
      isNotNull,
    );

    await _tapCard(tester, alpha.id);
    expect(
      tester.widget<Text>(find.byKey(const Key('home-selection-count'))).data,
      '0 selected',
    );

    // Escape exits selection mode.
    await _tapCard(tester, alpha.id);
    expect(find.byKey(const Key('home-selection-count')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('home-selection-count')), findsNothing);
    expect(find.byKey(const Key('home-select-button')), findsOneWidget);

    // Long press enters selection mode with that card selected.
    await tester.longPress(find.byKey(ValueKey('home-anime-card-${beta.id}')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('home-selection-count'))).data,
      '1 selected',
    );

    // Done exits selection mode and clears selection.
    await _tapAndSettle(tester, find.byKey(const Key('home-selection-clear')));
    expect(find.byKey(const Key('home-selection-count')), findsNothing);

    // Switching tabs clears an active selection.
    await _startSelection(tester);
    await _tapCard(tester, alpha.id);
    expect(find.byKey(const Key('home-selection-count')), findsOneWidget);
    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
    );
    expect(find.byKey(const Key('home-selection-count')), findsNothing);
    expect(find.byKey(const Key('home-select-button')), findsOneWidget);
    expect(
      find.byKey(ValueKey('home-card-checkbox-${alpha.id}')),
      findsNothing,
    );
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsNothing);
  });

  testWidgets(
    'Add to collections creates collections inline and assigns anime',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      await _settle(tester);

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-add-to-collections-button')),
      );
      expect(
        find.byKey(const Key('assign-collections-dialog')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('assign-collections-count')))
            .data,
        '1 anime selected',
      );
      expect(
        find.byKey(const Key('assign-create-collection-button')),
        findsOneWidget,
      );
      expect(
        _insideDialog(
          'assign-collections-dialog',
          find.textContaining('No custom collections yet'),
        ),
        findsOneWidget,
      );

      await _tapAndSettle(
        tester,
        find.byKey(const Key('assign-create-collection-button')),
      );
      expect(find.byKey(const Key('collection-name-dialog')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('collection-name-field')),
        'Seasonal',
      );
      await _tapAndSettle(
        tester,
        find.byKey(const Key('collection-name-save')),
      );
      expect(
        find.byKey(const Key('assign-collections-dialog')),
        findsOneWidget,
      );
      final seasonal = (await harness.homeRepo.getCollections()).firstWhere(
        (c) => c.name == 'Seasonal',
      );
      final tileFinder = find.byKey(
        ValueKey('assign-collection-checkbox-${seasonal.id}'),
      );
      expect(tileFinder, findsOneWidget);
      // The Default collection is never listed in this dialog.
      expect(
        _insideDialog('assign-collections-dialog', find.text('Default')),
        findsNothing,
      );
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);

      await _tapAndSettle(tester, tileFinder);
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isTrue);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('assign-collections-confirm')),
      );
      await _settle(tester);

      expect(find.byKey(const Key('assign-collections-dialog')), findsNothing);
      expect(find.text('Collections updated.'), findsOneWidget);
      expect(find.byKey(const Key('home-selection-count')), findsNothing);

      final memberships = await harness.homeRepo.getMemberships();
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((c) => c.isDefault);
      expect(
        memberships[alpha.id],
        containsAll([defaultCollection.id, seasonal.id]),
      );

      await _tapAndSettle(
        tester,
        find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
      );
      expect(
        find.byKey(ValueKey('home-anime-card-${alpha.id}')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Add to collections supports tristate apply, unassign and cancel',
    (tester) async {
      final harness = await _pumpHome(tester);
      final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
      final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
      final seasonal = await _createCollection(harness, 'Seasonal');
      await harness.homeRepo.applyCollectionChanges(
        animeIds: [alpha.id],
        addCollectionIds: [seasonal.id],
      );
      await _settle(tester);

      final tileFinder = find.byKey(
        ValueKey('assign-collection-checkbox-${seasonal.id}'),
      );

      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-add-to-collections-button')),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const Key('assign-collections-count')))
            .data,
        '2 anime selected',
      );
      // One of two assigned: mixed tristate.
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isNull);

      // Cancel after toggling changes nothing.
      await _tapAndSettle(tester, tileFinder);
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isTrue);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('assign-collections-cancel')),
      );
      await _settle(tester);
      var memberships = await harness.homeRepo.getMemberships();
      expect(memberships[beta.id]?.contains(seasonal.id) ?? false, isFalse);
      expect(memberships[alpha.id], contains(seasonal.id));
      expect(find.byKey(const Key('home-selection-count')), findsOneWidget);

      // Toggle to checked and Apply assigns both.
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-add-to-collections-button')),
      );
      await _tapAndSettle(tester, tileFinder);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('assign-collections-confirm')),
      );
      await _settle(tester);
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id], contains(seasonal.id));
      expect(memberships[beta.id], contains(seasonal.id));
      await _closeSnackBar(tester);

      // Both assigned: checked baseline, toggling off unassigns both.
      await _startSelection(tester);
      await _tapCard(tester, alpha.id);
      await _tapCard(tester, beta.id);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-add-to-collections-button')),
      );
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isTrue);
      await _tapAndSettle(tester, tileFinder);
      expect(tester.widget<CheckboxListTile>(tileFinder).value, isFalse);
      await _tapAndSettle(
        tester,
        find.byKey(const Key('assign-collections-confirm')),
      );
      await _settle(tester);
      memberships = await harness.homeRepo.getMemberships();
      expect(memberships[alpha.id]?.contains(seasonal.id) ?? false, isFalse);
      expect(memberships[beta.id]?.contains(seasonal.id) ?? false, isFalse);
      // Favourites remain in Default without any custom membership.
      final defaultCollection = (await harness.homeRepo.getCollections())
          .firstWhere((c) => c.isDefault);
      expect(memberships[alpha.id], {defaultCollection.id});
      expect(memberships[beta.id], {defaultCollection.id});
    },
  );

  testWidgets('Remove from Home cancel and non-destructive removal paths', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
    final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
    final seasonal = await _createCollection(harness, 'Seasonal');
    await harness.homeRepo.applyCollectionChanges(
      animeIds: [alpha.id, beta.id],
      addCollectionIds: [seasonal.id],
    );
    await _settle(tester);

    await _startSelection(tester);
    await _tapCard(tester, alpha.id);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-remove-from-home-button')),
    );
    expect(find.byKey(const Key('remove-home-dialog')), findsOneWidget);
    expect(find.text('Remove from Home?'), findsOneWidget);
    expect(
      tester
          .widget<CheckboxListTile>(
            find.byKey(const Key('remove-also-delete-checkbox')),
          )
          .value,
      isFalse,
    );

    // Cancel changes nothing.
    await _tapAndSettle(tester, find.byKey(const Key('remove-home-cancel')));
    expect(find.byKey(const Key('remove-home-dialog')), findsNothing);
    var stored = await harness.animeRepo.getAnimeById(alpha.id);
    expect(stored!.isFavorite, isTrue);
    var memberships = await harness.homeRepo.getMemberships();
    expect(memberships[alpha.id], containsAll([seasonal.id]));

    // Non-destructive removal (checkbox left unchecked).
    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-remove-from-home-button')),
    );
    await _tapAndSettle(tester, find.byKey(const Key('remove-home-confirm')));
    await _settle(tester);

    expect(find.byKey(const Key('remove-home-dialog')), findsNothing);
    expect(find.text('1 anime removed from Home.'), findsOneWidget);
    expect(find.byKey(const Key('home-selection-count')), findsNothing);
    stored = await harness.animeRepo.getAnimeById(alpha.id);
    expect(stored, isNotNull);
    expect(stored!.isFavorite, isFalse);
    memberships = await harness.homeRepo.getMemberships();
    expect(memberships[alpha.id]?.contains(seasonal.id) ?? false, isFalse);
    expect(memberships[alpha.id]?.contains(beta.id) ?? false, isFalse);

    // Anime remains in the library (still openable in custom collections and
    // untouched for favourites) while disappearing from Default and Seasonal.
    expect(
      (await harness.animeRepo.getAllAnime()).map((a) => a.id),
      containsAll([alpha.id, beta.id]),
    );
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
    expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsOneWidget);

    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
    );
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
    expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsOneWidget);
  });

  testWidgets('Remove from Home also-delete requires the second confirmation', (
    tester,
  ) async {
    final harness = await _pumpHome(tester);
    final alpha = await _insertAnime(harness, 'Alpha Show', favorite: true);
    final beta = await _insertAnime(harness, 'Beta Show', favorite: true);
    final seasonal = await _createCollection(harness, 'Seasonal');
    await harness.homeRepo.applyCollectionChanges(
      animeIds: [alpha.id],
      addCollectionIds: [seasonal.id],
    );
    await _settle(tester);

    Future<void> openRemoveWithDeleteChecked() async {
      if (find.byKey(const Key('home-select-button')).evaluate().isNotEmpty) {
        await _startSelection(tester);
      }
      final countText = find.byKey(const Key('home-selection-count'));
      if (countText.evaluate().isNotEmpty &&
          tester.widget<Text>(countText).data != '1 selected') {
        await _tapCard(tester, alpha.id);
      }
      await _tapAndSettle(
        tester,
        find.byKey(const Key('home-remove-from-home-button')),
      );
      await _tapAndSettle(
        tester,
        find.byKey(const Key('remove-also-delete-checkbox')),
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const Key('remove-also-delete-checkbox')),
            )
            .value,
        isTrue,
      );
      expect(
        find.text('You will be asked to confirm the permanent deletion next.'),
        findsOneWidget,
      );
      await _tapAndSettle(tester, find.byKey(const Key('remove-home-confirm')));
    }

    // Cancelling the second confirmation leaves everything untouched.
    await openRemoveWithDeleteChecked();
    expect(
      find.byKey(const Key('delete-home-database-dialog')),
      findsOneWidget,
    );
    expect(find.text('Delete from the database?'), findsOneWidget);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('delete-home-database-cancel')),
    );
    expect(find.byKey(const Key('delete-home-database-dialog')), findsNothing);
    expect(await harness.animeRepo.getAnimeById(alpha.id), isNotNull);
    var memberships = await harness.homeRepo.getMemberships();
    expect(memberships[alpha.id], contains(seasonal.id));
    expect(find.byKey(const Key('home-selection-count')), findsOneWidget);

    // Confirming both dialogs deletes just the selected anime from the database.
    await openRemoveWithDeleteChecked();
    await _tapAndSettle(
      tester,
      find.byKey(const Key('delete-home-database-confirm')),
    );
    await _settle(tester);

    expect(find.byKey(const Key('delete-home-database-dialog')), findsNothing);
    expect(find.text('1 anime deleted from the database.'), findsOneWidget);
    expect(find.byKey(const Key('home-selection-count')), findsNothing);
    expect(await harness.animeRepo.getAnimeById(alpha.id), isNull);
    expect(await harness.animeRepo.getAnimeById(beta.id), isNotNull);
    memberships = await harness.homeRepo.getMemberships();
    expect(memberships.containsKey(alpha.id), isFalse);
    expect(memberships[beta.id], isNotNull);
    expect(find.byKey(ValueKey('home-anime-card-${alpha.id}')), findsNothing);
    expect(find.byKey(ValueKey('home-anime-card-${beta.id}')), findsOneWidget);

    await _tapAndSettle(
      tester,
      find.byKey(ValueKey('home-collection-tab-${seasonal.id}')),
    );
    expect(find.byKey(const Key('home-empty-collection')), findsOneWidget);
  });

  testWidgets('Continue Watching sits above collections and survives removal', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final fixture = TestStorageFixture.create('anime_library_home_ui_test_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    final folder = fixture.createAnimeFolder(
      'Watching Show',
      files: const ['episode01.mp4', 'episode02.mp4'],
    );
    final anime = await AnimeRepository(db).insertAnime(
      title: 'Watching Show',
      folderPath: folder.path,
      isFavorite: true,
    );
    final episodes = EpisodeRepository(db);
    await episodes.applyScanResult(
      animeId: anime.id,
      expectedFolderPath: anime.folderPath,
      files: const [
        ScannedEpisodeFile(
          relPath: 'episode01.mp4',
          fileName: 'episode01.mp4',
          fileSize: 4,
          groupKey: '',
        ),
        ScannedEpisodeFile(
          relPath: 'episode02.mp4',
          fileName: 'episode02.mp4',
          fileSize: 4,
          groupKey: '',
        ),
      ],
      scannedAt: DateTime.utc(2026, 6, 1),
    );
    final ordered = await episodes.getOrderedEpisodes(anime.id);
    await episodes.saveProgress(
      episodeId: ordered[0].id,
      positionMs: 30000,
      durationMs: 120000,
      thresholdPercent: 90,
    );

    await pumpTestApp(tester, database: db, storagePaths: fixture.storagePaths);
    final harness = (
      db: db,
      fixture: fixture,
      animeRepo: AnimeRepository(db),
      homeRepo: HomeCollectionRepository(db),
    );

    expect(find.byKey(const Key('continue-watching-row')), findsOneWidget);
    expect(find.text('Continue Watching'), findsOneWidget);
    expect(
      find.byKey(ValueKey('continue-watching-card-${anime.id}')),
      findsOneWidget,
    );

    final rowTop = tester
        .getTopLeft(find.byKey(const Key('continue-watching-row')))
        .dy;
    final tabsTop = tester
        .getTopLeft(find.byKey(const Key('home-collection-tabs')))
        .dy;
    expect(rowTop, lessThan(tabsTop));

    await _startSelection(tester);
    await _tapCard(tester, anime.id);
    await _tapAndSettle(
      tester,
      find.byKey(const Key('home-remove-from-home-button')),
    );
    await _tapAndSettle(tester, find.byKey(const Key('remove-home-confirm')));
    await _settle(tester);

    // Removal from Home is non-destructive: watch progress and Continue
    // Watching remain while Default becomes empty.
    expect(find.byKey(const Key('home-empty-default')), findsOneWidget);
    expect(find.byKey(const Key('continue-watching-row')), findsOneWidget);
    expect(
      find.byKey(ValueKey('continue-watching-card-${anime.id}')),
      findsOneWidget,
    );
    expect(find.text('Watching Show'), findsOneWidget);
    expect(await harness.animeRepo.getAnimeById(anime.id), isNotNull);
    expect(File(p.join(folder.path, 'episode01.mp4')).existsSync(), isTrue);
  });
}

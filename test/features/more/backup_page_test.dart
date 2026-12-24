import 'dart:io';

import 'package:anime_library/core/services/file_picker_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/services/backup_service.dart';
import 'package:anime_library/features/more/backup_page.dart';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_file_picker.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<void> openBackup(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('More'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('more-row-backup')));
  await tester.pumpAndSettle();
  expect(find.byType(BackupPage), findsOneWidget);
}

Future<void> tapButton(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('exports a backup zip into the chosen folder', (tester) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fixture = TestStorageFixture.create('anime_library_backup_page_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    await AnimeRepository(db)
        .insertAnime(title: 'Export Show', folderPath: r'C:\anime\Export');
    final backupDirectory = Directory(
      p.join(fixture.rootDirectory.path, 'backups'),
    )..createSync();
    final picker = FakeAnimeFilePicker()
      ..directoryResults.add(backupDirectory.path)
      ..directoryResults.add(
        p.join(fixture.rootDirectory.path, 'missing-folder'),
      );

    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [animeFilePickerProvider.overrideWithValue(picker)],
    );
    await openBackup(tester);

    expect(
      tester.widget<Text>(find.byKey(const Key('backup-help-text'))).data,
      'Watch progress is included. If your anime folders moved, re-link '
      'them and progress is kept.',
    );

    await tapButton(tester, 'export-backup-button');

    expect(picker.directoryCallCount, 1);
    final files = backupDirectory.listSync().whereType<File>().toList();
    expect(files, hasLength(1));
    expect(p.basename(files.single.path), startsWith('anime-library-backup-'));
    final archive = ZipDecoder().decodeBytes(files.single.readAsBytesSync());
    expect(
      archive.files.map((file) => file.name),
      contains(BackupService.databaseEntryName),
    );
    expect(find.textContaining('Backup saved to '), findsOneWidget);

    // A folder that no longer exists reports a friendly error.
    await tapButton(tester, 'export-backup-button');
    expect(picker.directoryCallCount, 2);
    expect(
      find.text('The selected backup folder could not be found.'),
      findsOneWidget,
    );
    expect(backupDirectory.listSync(), hasLength(1));
  });

  testWidgets('restores after confirmation and leaves the library on cancel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fixture = TestStorageFixture.create('anime_library_restore_page_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    final anime = await AnimeRepository(db).insertAnime(
      title: 'Backup Show',
      folderPath: r'C:\anime\Backup',
      videoCount: 1,
    );
    await db
        .into(db.episodeTable)
        .insert(
          EpisodeTableCompanion.insert(
            animeId: anime.id,
            relPath: 'E01.mp4',
            fileName: 'E01.mp4',
            positionMs: const Value(120000),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
    final backupDirectory = Directory(
      p.join(fixture.rootDirectory.path, 'backups'),
    )..createSync();
    final backupPath = (await BackupService(
      database: db,
      storagePaths: fixture.storagePaths,
    ).exportBackup(backupDirectory.path)).filePath;

    // Change the live library after exporting.
    await AnimeRepository(db)
        .insertAnime(title: 'Added Later', folderPath: r'C:\anime\Later');
    expect(await AnimeRepository(db).getAllAnime(), hasLength(2));

    final picker = FakeAnimeFilePicker()
      ..zipResults.add(backupPath)
      ..zipResults.add(backupPath);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [animeFilePickerProvider.overrideWithValue(picker)],
    );
    await openBackup(tester);

    // Cancelling the confirmation dialog changes nothing.
    await tapButton(tester, 'restore-backup-button');
    expect(find.text('Restore backup?'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Restore backup?'), findsNothing);
    expect(await AnimeRepository(db).getAllAnime(), hasLength(2));

    // Confirming replaces the library with the backup contents.
    await tapButton(tester, 'restore-backup-button');
    await tester.tap(find.byKey(const Key('restore-confirm-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('Backup restored: 1 anime and 1 episodes.'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('backup-progress')), findsNothing);
    final restored = await AnimeRepository(db).getAllAnime();
    expect(restored.map((record) => record.title), ['Backup Show']);
    final episodes = await db.select(db.episodeTable).get();
    expect(episodes.single.positionMs, 120000);
    expect(picker.zipCallCount, 2);
  });

  testWidgets('invalid backup zips show an error and keep the library', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final fixture = TestStorageFixture.create('anime_library_restore_error_');
    addTearDown(fixture.dispose);
    final db = createTestDatabase();
    await AnimeRepository(db)
        .insertAnime(title: 'Still Here', folderPath: r'C:\anime\StillHere');
    final invalidZip = fixture.writeFile('invalid.zip', [
      1,
      2,
      3,
      4,
      5,
      6,
      7,
      8,
    ]);
    final picker = FakeAnimeFilePicker()..zipResults.add(invalidZip.path);
    await pumpTestApp(
      tester,
      database: db,
      storagePaths: fixture.storagePaths,
      overrides: [animeFilePickerProvider.overrideWithValue(picker)],
    );
    await openBackup(tester);

    await tapButton(tester, 'restore-backup-button');
    await tester.tap(find.byKey(const Key('restore-confirm-button')));
    await tester.pumpAndSettle();

    expect(
      find.text('That zip does not contain an Anime Library backup.'),
      findsOneWidget,
    );
    final anime = await AnimeRepository(db).getAllAnime();
    expect(anime.map((record) => record.title), ['Still Here']);
  });
}

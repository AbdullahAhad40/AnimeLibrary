import 'dart:convert';
import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/backup_service.dart';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/legacy_db.dart';
import '../../helpers/test_database.dart';
import '../../helpers/test_storage.dart';

Future<AppDatabase> seedLibrary(TestStorageFixture fixture) async {
  final db = createTestDatabase();
  final animeRepository = AnimeRepository(db);
  final categoryRepository = CategoryRepository(db);
  final settings = SettingsRepository(db);

  final action = await categoryRepository.createCategory('Action');
  await categoryRepository.createCategory('Drama');
  final frieren = await animeRepository.insertAnime(
    title: 'Frieren',
    folderPath: r'C:\anime\Frieren',
    isFavorite: true,
    watchStatus: WatchStatusValues.watching,
    videoCount: 2,
  );
  await animeRepository.insertAnime(
    title: 'Show B',
    folderPath: r'C:\anime\ShowB',
    videoCount: 0,
  );
  await animeRepository.setCategoriesForAnime(frieren.id, [action.id]);
  final collections = HomeCollectionRepository(db);
  final defaultTab = await collections.ensureDefaultCollection();
  await collections.renameCollection(defaultTab.id, 'Favourites');
  final seasonal = await collections.createCollection('Seasonal');
  await collections.applyCollectionChanges(
    animeIds: [frieren.id],
    addCollectionIds: [seasonal.id],
  );
  await db
      .into(db.episodeGroupTable)
      .insert(
        EpisodeGroupTableCompanion.insert(
          animeId: frieren.id,
          groupKey: 'Season 1',
          displayName: const Value('Season 1'),
        ),
      );
  await db
      .into(db.episodeTable)
      .insert(
        EpisodeTableCompanion.insert(
          animeId: frieren.id,
          groupKey: const Value('Season 1'),
          relPath: 'Season 1/S01E01.mp4',
          fileName: 'S01E01.mp4',
          fileSize: const Value(100),
          episodeNumber: const Value(1),
          durationMs: const Value(1440000),
          isWatched: const Value(true),
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
  await db
      .into(db.episodeTable)
      .insert(
        EpisodeTableCompanion.insert(
          animeId: frieren.id,
          groupKey: const Value('Season 1'),
          relPath: 'Season 1/S01E02.mp4',
          fileName: 'S01E02.mp4',
          fileSize: const Value(100),
          episodeNumber: const Value(2),
          durationMs: const Value(1440000),
          positionMs: const Value(600000),
          createdAt: DateTime.utc(2026, 1, 1),
        ),
      );
  await settings.setWatchedThresholdPercent(85);
  await settings.setThemeMode(ThemeMode.dark);

  File(p.join(fixture.thumbnailsDirectory, 'frieren.png'))
      .writeAsBytesSync(TestStorageFixture.tinyPngBytes, flush: true);
  File(p.join(fixture.thumbnailsDirectory, 'showb.jpg'))
      .writeAsBytesSync([9, 8, 7], flush: true);
  return db;
}

Archive readZip(String path) {
  return ZipDecoder().decodeBytes(File(path).readAsBytesSync());
}

void main() {
  test('backupFileName uses a sortable timestamp', () {
    expect(
      BackupService.backupFileName(DateTime(2026, 3, 7, 9, 5, 4)),
      'anime-library-backup-20260307-090504.zip',
    );
  });

  test(
    'export writes a zip with the database, thumbnails, and counts',
    () async {
      final fixture = TestStorageFixture.create('anime_library_backup_export_');
      addTearDown(fixture.dispose);
      final db = await seedLibrary(fixture);
      addTearDown(db.close);

      final backupDirectory = Directory(
        p.join(fixture.rootDirectory.path, 'out'),
      )..createSync();
      final service = BackupService(
        database: db,
        storagePaths: fixture.storagePaths,
        clock: () => DateTime(2026, 4, 5, 6, 7, 8),
      );

      final result = await service.exportBackup(backupDirectory.path);

      expect(
        p.basename(result.filePath),
        'anime-library-backup-20260405-060708.zip',
      );
      expect(result.animeCount, 2);
      expect(result.episodeCount, 2);
      expect(result.thumbnailCount, 2);
      expect(File(result.filePath).existsSync(), isTrue);

      final archive = readZip(result.filePath);
      final names = archive.files.map((file) => file.name).toList();
      expect(names, contains('library.sqlite'));
      expect(names, contains('thumbnails/frieren.png'));
      expect(names, contains('thumbnails/showb.jpg'));

      // The temporary snapshot is cleaned up after exporting.
      final leftovers = Directory(fixture.userDataDirectory)
          .listSync()
          .whereType<File>()
          .where((file) => p.basename(file.path).startsWith('.backup-export-'));
      expect(leftovers, isEmpty);
    },
  );

  test(
    'restore replaces the library, progress, settings, and thumbnails',
    () async {
      final source = TestStorageFixture.create('anime_library_backup_source_');
      addTearDown(source.dispose);
      final sourceDb = await seedLibrary(source);
      addTearDown(sourceDb.close);
      final backupDirectory = Directory(
        p.join(source.rootDirectory.path, 'out'),
      )..createSync();
      final backupPath = (await BackupService(
        database: sourceDb,
        storagePaths: source.storagePaths,
      ).exportBackup(backupDirectory.path)).filePath;

      final target = TestStorageFixture.create('anime_library_backup_target_');
      addTearDown(target.dispose);
      final targetDb = createTestDatabase();
      addTearDown(targetDb.close);
      final targetAnime = AnimeRepository(targetDb);
      final targetCategories = CategoryRepository(targetDb);
      await targetAnime.insertAnime(
        title: 'Old anime',
        folderPath: r'C:\anime\Old',
      );
      await targetCategories.createCategory('Old category');
      File(p.join(target.thumbnailsDirectory, 'stale.png'))
          .writeAsBytesSync([1, 2, 3], flush: true);

      final result = await BackupService(
        database: targetDb,
        storagePaths: target.storagePaths,
      ).restoreBackup(backupPath);

      expect(result.animeCount, 2);
      expect(result.episodeCount, 2);
      expect(result.thumbnailCount, 2);

      final anime = await targetAnime.getAllAnime();
      expect(anime.map((record) => record.title), ['Frieren', 'Show B']);
      expect(anime.first.isFavorite, isTrue);
      expect(anime.first.watchStatus, WatchStatusValues.watching);
      expect((await targetCategories.getCategories()).map((c) => c.name), [
        'Action',
        'Drama',
      ]);
      expect(
        await targetAnime.getCategoriesForAnime(anime.first.id),
        hasLength(1),
      );

      final episodes = await targetDb.select(targetDb.episodeTable).get();
      expect(episodes, hasLength(2));
      final second = episodes.firstWhere((row) => row.episodeNumber == 2);
      expect(second.positionMs, 600000);
      expect(second.isWatched, isFalse);
      final first = episodes.firstWhere((row) => row.episodeNumber == 1);
      expect(first.isWatched, isTrue);
      final groups = await targetDb.select(targetDb.episodeGroupTable).get();
      expect(groups.single.displayName, 'Season 1');
      final homeTabs = await targetDb.select(targetDb.homeTabTable).get();
      expect(homeTabs, hasLength(2));
      final restoredDefault = homeTabs.singleWhere((tab) => tab.isDefault);
      expect(restoredDefault.name, 'Favourites');
      expect(restoredDefault.sortOrder, 0);
      final restoredSeasonal = homeTabs.singleWhere((tab) => !tab.isDefault);
      expect(restoredSeasonal.name, 'Seasonal');
      final memberships = await HomeCollectionRepository(targetDb)
          .getMemberships();
      expect(memberships[anime.first.id], {
        restoredDefault.id,
        restoredSeasonal.id,
      });
      expect(memberships[anime.last.id], isNull);

      final settings = SettingsRepository(targetDb);
      expect(await settings.getWatchedThresholdPercent(), 85);
      expect(await settings.getThemeMode(), ThemeMode.dark);

      final thumbnails = target.listThumbnails();
      expect(thumbnails.map((entity) => p.basename(entity.path)).toList(), [
        'frieren.png',
        'showb.jpg',
      ]);
      expect(
        File(p.join(target.thumbnailsDirectory, 'frieren.png'))
            .readAsBytesSync(),
        TestStorageFixture.tinyPngBytes,
      );
    },
  );

  test(
    'restore rejects missing, non-zip, and incomplete backups safely',
    () async {
      final fixture = TestStorageFixture.create('anime_library_backup_bad_');
      addTearDown(fixture.dispose);
      final db = createTestDatabase();
      addTearDown(db.close);
      final animeRepository = AnimeRepository(db);
      await animeRepository.insertAnime(
        title: 'Keep me',
        folderPath: r'C:\anime\Keep',
      );
      final service = BackupService(
        database: db,
        storagePaths: fixture.storagePaths,
      );

      await expectLater(
        service.restoreBackup(
          p.join(fixture.rootDirectory.path, 'missing.zip'),
        ),
        throwsA(
          isA<BackupException>().having(
            (error) => error.message,
            'message',
            'The backup file could not be found.',
          ),
        ),
      );

      final notAZip = fixture.writeFile('not-a-zip.zip', utf8.encode('hello'));
      await expectLater(
        service.restoreBackup(notAZip.path),
        throwsA(
          isA<BackupException>().having(
            (error) => error.message,
            'message',
            'That zip does not contain an Anime Library backup.',
          ),
        ),
      );

      Archive withEntry(String name, List<int> bytes) {
        final archive = Archive();
        archive.add(ArchiveFile.bytes(name, bytes));
        return archive;
      }

      final noDatabase = fixture.writeFile(
        'no-database.zip',
        ZipEncoder().encodeBytes(withEntry('readme.txt', utf8.encode('hi'))),
      );
      await expectLater(
        service.restoreBackup(noDatabase.path),
        throwsA(
          isA<BackupException>().having(
            (error) => error.message,
            'message',
            'That zip does not contain an Anime Library backup.',
          ),
        ),
      );

      final brokenDatabase = fixture.writeFile(
        'broken-database.zip',
        ZipEncoder().encodeBytes(
          withEntry('library.sqlite', utf8.encode('not a sqlite file')),
        ),
      );
      await expectLater(
        service.restoreBackup(brokenDatabase.path),
        throwsA(
          isA<BackupException>().having(
            (error) => error.message,
            'message',
            'That backup file could not be read. Your library was not changed.',
          ),
        ),
      );

      // Every failed restore leaves the current library untouched.
      final anime = await animeRepository.getAllAnime();
      expect(anime.map((record) => record.title), ['Keep me']);
    },
  );

  test('restoring an older-schema backup creates Default and seeds existing favourites', () async {
    final fixture = TestStorageFixture.create('anime_library_backup_legacy_');
    addTearDown(fixture.dispose);
    final legacyFile = fixture.writeFile('legacy.sqlite', const []);
    createLegacyV2Database(legacyFile, existingTabName: 'Seasonal');

    final archive = Archive()
      ..add(
        ArchiveFile.bytes(
          BackupService.databaseEntryName,
          legacyFile.readAsBytesSync(),
        ),
      )
      ..add(
        ArchiveFile.bytes(
          'thumbnails/existing_abc123.png',
          TestStorageFixture.tinyPngBytes,
        ),
      );
    final backupFile = fixture.writeFile(
      'legacy-backup.zip',
      ZipEncoder().encodeBytes(archive),
    );

    final targetDb = createTestDatabase();
    addTearDown(targetDb.close);
    final targetAnime = AnimeRepository(targetDb);
    await targetAnime.insertAnime(
      title: 'Old anime',
      folderPath: r'C:\anime\Old',
    );
    File(p.join(fixture.thumbnailsDirectory, 'stale.png'))
        .writeAsBytesSync([1, 2, 3], flush: true);

    final result = await BackupService(
      database: targetDb,
      storagePaths: fixture.storagePaths,
    ).restoreBackup(backupFile.path);

    expect(result.animeCount, 2);
    expect(result.thumbnailCount, 1);
    expect(
      result.episodeCount,
      2,
      reason: 'legacy v2 episodes must be preserved through migration',
    );

    final anime = await targetAnime.getAllAnime();
    expect(anime.map((record) => record.title), [
      'Existing Show',
      'Second Show',
    ]);
    expect(anime.first.isFavorite, isTrue);
    expect(anime.last.isFavorite, isFalse);

    final episodes = await (targetDb.select(
      targetDb.episodeTable,
    )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
    expect(episodes, hasLength(2));
    expect(episodes.first.positionMs, 45000);
    expect(episodes.first.durationMs, 120000);
    expect(episodes.last.isWatched, isTrue);
    expect(
      await targetDb.select(targetDb.episodeGroupTable).get(),
      hasLength(1),
    );

    final tabs = await targetDb.select(targetDb.homeTabTable).get();
    expect(tabs, hasLength(2));
    final defaultTab = tabs.singleWhere((tab) => tab.isDefault);
    expect(defaultTab.name, 'Default');
    expect(defaultTab.sortOrder, 0);
    final seasonal = tabs.singleWhere((tab) => !tab.isDefault);
    expect(seasonal.id, 1);
    expect(seasonal.name, 'Seasonal');

    final memberships = await HomeCollectionRepository(targetDb)
        .getMemberships();
    expect(memberships[anime.first.id], {defaultTab.id, seasonal.id});
    expect(memberships[anime.last.id], isNull);

    expect(await SettingsRepository(targetDb).getThemeMode(), ThemeMode.dark);
    expect(
      fixture
          .listThumbnails()
          .map((entity) => p.basename(entity.path))
          .toList(),
      ['existing_abc123.png'],
    );
  });

  test(
    'season posters survive export, clearing userdata, and restore',
    () async {
      final source = TestStorageFixture.create(
        'anime_library_backup_season_source_',
      );
      addTearDown(source.dispose);
      final sourceDb = await seedLibrary(source);
      addTearDown(sourceDb.close);
      final frieren = (await AnimeRepository(
        sourceDb,
      ).getAllAnime()).firstWhere((record) => record.title == 'Frieren');
      final seasonPosterPath = 'thumbnails/${frieren.id}_s_abc123.png';
      await EpisodeRepository(sourceDb).setGroupThumbnail(
        animeId: frieren.id,
        groupKey: 'Season 1',
        storedRelativePath: seasonPosterPath,
      );
      File(source.storagePaths.thumbnailFilePath(seasonPosterPath))
          .writeAsBytesSync(TestStorageFixture.tinyPngBytes, flush: true);
      final backupDirectory = Directory(
        p.join(source.rootDirectory.path, 'out'),
      )..createSync();
      final exported = await BackupService(
        database: sourceDb,
        storagePaths: source.storagePaths,
      ).exportBackup(backupDirectory.path);
      expect(exported.thumbnailCount, 3);

      // Simulate wiping userdata before restoring: a fresh, empty target.
      final target = TestStorageFixture.create(
        'anime_library_backup_season_target_',
      );
      addTearDown(target.dispose);
      expect(target.listThumbnails(), isEmpty);
      final targetDb = createTestDatabase();
      addTearDown(targetDb.close);
      final restored = await BackupService(
        database: targetDb,
        storagePaths: target.storagePaths,
      ).restoreBackup(exported.filePath);

      expect(restored.thumbnailCount, 3);
      final restoredFrieren = (await AnimeRepository(
        targetDb,
      ).getAllAnime()).firstWhere((record) => record.title == 'Frieren');
      final restoredEpisodeRepository = EpisodeRepository(targetDb);
      final restoredGroups = await restoredEpisodeRepository.getEpisodeGroups(
        restoredFrieren.id,
      );
      final seasonGroup = restoredGroups.singleWhere(
        (group) => group.groupKey == 'Season 1',
      );
      expect(seasonGroup.thumbnailPath, seasonPosterPath);
      expect(
        await restoredEpisodeRepository.getGroupThumbnails(restoredFrieren.id),
        {'Season 1': seasonPosterPath},
      );
      final restoredFile = File(
        target.storagePaths.thumbnailFilePath(seasonPosterPath),
      );
      expect(restoredFile.existsSync(), isTrue);
      expect(restoredFile.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
    },
  );
}

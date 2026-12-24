import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_connection.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDirectory;
  late File databaseFile;

  AppDatabase openDatabase() {
    return createAppDatabase(
      DatabaseConnection(
        NativeDatabase(databaseFile),
        closeStreamsSynchronously: true,
      ),
    );
  }

  setUp(() {
    tempDirectory = Directory.systemTemp.createTempSync(
      'anime_library_persistence_test_',
    );
    databaseFile = File(p.join(tempDirectory.path, 'library.sqlite'));
  });

  tearDown(() {
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  test(
    'persists theme, categories, anime, and associations across reopening',
    () async {
      final firstSession = openDatabase();
      try {
        await firstSession.ensureInitialized();
        final settings = SettingsRepository(firstSession);
        final categories = CategoryRepository(firstSession);
        final animeRepository = AnimeRepository(firstSession);

        await settings.setThemeMode(ThemeMode.dark);
        await settings.dismissFallbackNotice();

        final action = await categories.createCategory('Action');
        final drama = await categories.createCategory('Drama');
        await categories.reorderCategories([drama.id, action.id]);

        final anime = await animeRepository.insertAnime(
          title: 'Persisted Anime',
          folderPath: p.join(tempDirectory.path, 'anime', 'persisted'),
          thumbnailPath: 'thumbnails/persisted_abc123.jpg',
          description: 'Survives restart',
          watchStatus: WatchStatusValues.completed,
          isFavorite: true,
          videoCount: 0,
        );
        await animeRepository.setCategoriesForAnime(anime.id, [
          action.id,
          drama.id,
        ]);
      } finally {
        await firstSession.close();
      }

      expect(databaseFile.existsSync(), isTrue);
      expect(databaseFile.lengthSync(), greaterThan(0));

      final secondSession = openDatabase();
      try {
        await secondSession.ensureInitialized();

        final version = await secondSession
            .customSelect('PRAGMA user_version')
            .getSingle();
        expect(version.data['user_version'], 3);

        final settings = SettingsRepository(secondSession);
        expect(await settings.getThemeMode(), ThemeMode.dark);
        expect(await settings.isFallbackNoticeDismissed(), isTrue);

        final categories = CategoryRepository(secondSession);
        final orderedCategories = await categories.getCategories();
        expect(orderedCategories.map((c) => c.name), ['Drama', 'Action']);
        expect(orderedCategories.map((c) => c.sortOrder), [0, 1]);

        final animeRepository = AnimeRepository(secondSession);
        final loaded = await animeRepository.getAllAnime();
        expect(loaded, hasLength(1));
        expect(loaded.single.title, 'Persisted Anime');
        expect(loaded.single.thumbnailPath, 'thumbnails/persisted_abc123.jpg');
        expect(loaded.single.description, 'Survives restart');
        expect(loaded.single.watchStatus, WatchStatusValues.completed);
        expect(loaded.single.isFavorite, isTrue);
        expect(loaded.single.videoCount, 0);

        final linked = await animeRepository.getCategoriesForAnime(
          loaded.single.id,
        );
        expect(linked.map((c) => c.name), ['Drama', 'Action']);
      } finally {
        await secondSession.close();
      }
    },
  );

  test(
    'production background connection creates and reopens the database',
    () async {
      final firstSession = AppDatabase(openAppDatabaseConnection(databaseFile));
      try {
        await firstSession.ensureInitialized();
        await SettingsRepository(firstSession).setThemeMode(ThemeMode.light);
        await CategoryRepository(firstSession).createCategory('Background');
      } finally {
        await firstSession.close();
      }
      expect(databaseFile.existsSync(), isTrue);

      final secondSession = AppDatabase(
        openAppDatabaseConnection(databaseFile),
      );
      try {
        await secondSession.ensureInitialized();
        expect(
          await SettingsRepository(secondSession).getThemeMode(),
          ThemeMode.light,
        );
        final categories = await CategoryRepository(secondSession)
            .getCategories();
        expect(categories.map((c) => c.name), ['Background']);
      } finally {
        await secondSession.close();
      }
    },
  );
}

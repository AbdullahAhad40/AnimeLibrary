import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Schema version 1 exactly as shipped with Phase 5.
const List<String> _v1Schema = <String>[
  '''
CREATE TABLE "anime" (
  "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  "title" TEXT NOT NULL,
  "folder_path" TEXT NOT NULL,
  "thumbnail_path" TEXT NULL,
  "description" TEXT NULL,
  "episode_current" INTEGER NULL,
  "episode_total" INTEGER NULL,
  "watch_status" TEXT NOT NULL DEFAULT 'none' CHECK("watch_status" IN ('none', 'watching', 'completed', 'dropped')),
  "is_favorite" INTEGER NOT NULL DEFAULT 0,
  "video_count" INTEGER NULL,
  "last_scanned_at" TEXT NULL,
  "created_at" TEXT NOT NULL,
  "updated_at" TEXT NOT NULL
)
''',
  '''
CREATE TABLE "category" (
  "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  "name" TEXT NOT NULL UNIQUE COLLATE NOCASE,
  "sort_order" INTEGER NOT NULL DEFAULT 0
)
''',
  '''
CREATE TABLE "anime_category" (
  "anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE,
  "category_id" INTEGER NOT NULL REFERENCES category (id) ON DELETE CASCADE,
  PRIMARY KEY ("anime_id", "category_id")
)
''',
  '''
CREATE TABLE "home_tab" (
  "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  "name" TEXT NOT NULL UNIQUE COLLATE NOCASE,
  "sort_order" INTEGER NOT NULL DEFAULT 0
)
''',
  '''
CREATE TABLE "anime_home_tab" (
  "anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE,
  "home_tab_id" INTEGER NOT NULL REFERENCES home_tab (id) ON DELETE CASCADE,
  PRIMARY KEY ("anime_id", "home_tab_id")
)
''',
  '''
CREATE TABLE "setting" (
  "key" TEXT NOT NULL,
  "value" TEXT NOT NULL,
  PRIMARY KEY ("key")
)
''',
  'CREATE INDEX idx_anime_title ON anime (title COLLATE NOCASE)',
  'CREATE INDEX idx_anime_favorite ON anime (is_favorite)',
];

/// Episode tables added by schema version 2 (Phase 5).
const List<String> _v2EpisodeSchema = <String>[
  '''
CREATE TABLE "episode" (
  "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
  "anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE,
  "group_key" TEXT NOT NULL DEFAULT '',
  "rel_path" TEXT NOT NULL,
  "file_name" TEXT NOT NULL,
  "file_size" INTEGER NOT NULL DEFAULT 0,
  "episode_number" REAL NULL,
  "sort_index" INTEGER NOT NULL DEFAULT 0,
  "is_extra" INTEGER NOT NULL DEFAULT 0,
  "duration_ms" INTEGER NULL,
  "position_ms" INTEGER NOT NULL DEFAULT 0,
  "is_watched" INTEGER NOT NULL DEFAULT 0,
  "last_played_at" TEXT NULL,
  "is_missing" INTEGER NOT NULL DEFAULT 0,
  "created_at" TEXT NOT NULL,
  UNIQUE ("anime_id", "rel_path")
)
''',
  '''
CREATE TABLE "episode_group" (
  "anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE,
  "group_key" TEXT NOT NULL,
  "display_name" TEXT NULL,
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY ("anime_id", "group_key")
)
''',
  'CREATE INDEX idx_episode_anime ON episode (anime_id, group_key, sort_index)',
  'CREATE INDEX idx_episode_last_played ON episode (last_played_at DESC)',
];

void _createV1Database(File file) {
  final db = sqlite.sqlite3.open(file.path);
  try {
    for (final statement in _v1Schema) {
      db.execute(statement);
    }
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, thumbnail_path, description, episode_current,
  episode_total, watch_status, is_favorite, video_count, last_scanned_at,
  created_at, updated_at
) VALUES (
  1, 'Existing Show', 'C:\\Anime\\Existing Show',
  'thumbnails/existing_abc123.png', 'Kept across migration', 4, 12,
  'watching', 1, 9, '2025-01-02T03:04:05.000Z',
  '2024-05-06T07:08:09.000Z', '2025-01-02T03:04:05.000Z'
)
''');
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, description, watch_status, is_favorite, video_count,
  created_at, updated_at
) VALUES (
  2, 'Second Show', 'D:\\Anime\\Second Show', NULL, 'none', 0, 0,
  '2024-06-01T00:00:00.000Z', '2024-06-01T00:00:00.000Z'
)
''');
    db.execute(
      "INSERT INTO category (id, name, sort_order) VALUES (1, 'Action', 0)",
    );
    db.execute(
      "INSERT INTO category (id, name, sort_order) VALUES (2, 'Drama', 1)",
    );
    db.execute(
      'INSERT INTO anime_category (anime_id, category_id) VALUES (1, 1)',
    );
    db.execute(
      'INSERT INTO anime_category (anime_id, category_id) VALUES (1, 2)',
    );
    db.execute(
      "INSERT INTO home_tab (id, name, sort_order) VALUES (1, 'Favourites', 0)",
    );
    db.execute(
      'INSERT INTO anime_home_tab (anime_id, home_tab_id) VALUES (1, 1)',
    );
    db.execute(
      "INSERT INTO setting (key, value) VALUES ('theme_mode', 'dark')",
    );
    db.execute('PRAGMA user_version = 1');
  } finally {
    db.close();
  }
}

/// Creates a schema version 2 database with episodes, progress and, optionally,
/// one pre-existing Home tab linked to an anime.
void _createV2Database(
  File file, {
  String? existingTabName,
  int existingLinkAnimeId = 1,
}) {
  final db = sqlite.sqlite3.open(file.path);
  try {
    for (final statement in <String>[..._v1Schema, ..._v2EpisodeSchema]) {
      db.execute(statement);
    }
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, thumbnail_path, description, episode_current,
  episode_total, watch_status, is_favorite, video_count, last_scanned_at,
  created_at, updated_at
) VALUES (
  1, 'Existing Show', 'C:\\Anime\\Existing Show',
  'thumbnails/existing_abc123.png', 'Kept across migration', 4, 12,
  'watching', 1, 9, '2025-01-02T03:04:05.000Z',
  '2024-05-06T07:08:09.000Z', '2025-01-02T03:04:05.000Z'
)
''');
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, description, watch_status, is_favorite, video_count,
  created_at, updated_at
) VALUES (
  2, 'Second Show', 'D:\\Anime\\Second Show', NULL, 'none', 0, 0,
  '2024-06-01T00:00:00.000Z', '2024-06-01T00:00:00.000Z'
)
''');
    db.execute(
      "INSERT INTO category (id, name, sort_order) VALUES (1, 'Action', 0)",
    );
    db.execute(
      'INSERT INTO anime_category (anime_id, category_id) VALUES (1, 1)',
    );
    db.execute('''
INSERT INTO episode (
  id, anime_id, group_key, rel_path, file_name, file_size, episode_number,
  sort_index, is_extra, duration_ms, position_ms, is_watched, last_played_at,
  is_missing, created_at
) VALUES (
  1, 1, 'Season 1', 'Season 1/episode01.mp4', 'episode01.mp4', 1024, 1,
  0, 0, 120000, 45000, 0, '2025-01-03T00:00:00.000Z', 0,
  '2024-05-06T07:08:09.000Z'
)
''');
    db.execute('''
INSERT INTO episode (
  id, anime_id, group_key, rel_path, file_name, file_size, episode_number,
  sort_index, is_extra, duration_ms, position_ms, is_watched, last_played_at,
  is_missing, created_at
) VALUES (
  2, 1, 'Season 1', 'Season 1/episode02.mp4', 'episode02.mp4', 2048, 2,
  1, 0, 120000, 120000, 1, '2025-01-04T00:00:00.000Z', 0,
  '2024-05-06T07:08:09.000Z'
)
''');
    db.execute('''
INSERT INTO episode_group (anime_id, group_key, display_name, sort_order)
VALUES (1, 'Season 1', 'Season 1', 0)
''');
    if (existingTabName != null) {
      final escapedName = existingTabName.replaceAll("'", "''");
      db.execute(
        "INSERT INTO home_tab (id, name, sort_order) VALUES (1, '$escapedName', 0)",
      );
      db.execute(
        'INSERT INTO anime_home_tab (anime_id, home_tab_id) '
        'VALUES ($existingLinkAnimeId, 1)',
      );
    }
    db.execute(
      "INSERT INTO setting (key, value) VALUES ('theme_mode', 'dark')",
    );
    db.execute('PRAGMA user_version = 2');
  } finally {
    db.close();
  }
}

/// Creates a schema version 3 database with episodes, progress, collections
/// and no season poster paths.
void _createV3Database(File file) {
  final db = sqlite.sqlite3.open(file.path);
  try {
    for (final statement in <String>[..._v1Schema, ..._v2EpisodeSchema]) {
      db.execute(statement);
    }
    db.execute(
      'ALTER TABLE home_tab ADD COLUMN "is_default" INTEGER NOT NULL DEFAULT 0',
    );
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, thumbnail_path, description, episode_current,
  episode_total, watch_status, is_favorite, video_count, last_scanned_at,
  created_at, updated_at
) VALUES (
  1, 'Existing Show', 'C:\\Anime\\Existing Show',
  'thumbnails/existing_abc123.png', 'Kept across migration', 4, 12,
  'watching', 1, 9, '2025-01-02T03:04:05.000Z',
  '2024-05-06T07:08:09.000Z', '2025-01-02T03:04:05.000Z'
)
''');
    db.execute('''
INSERT INTO anime (
  id, title, folder_path, description, watch_status, is_favorite, video_count,
  created_at, updated_at
) VALUES (
  2, 'Second Show', 'D:\\Anime\\Second Show', NULL, 'none', 0, 0,
  '2024-06-01T00:00:00.000Z', '2024-06-01T00:00:00.000Z'
)
''');
    db.execute(
      "INSERT INTO category (id, name, sort_order) VALUES (1, 'Action', 0)",
    );
    db.execute(
      'INSERT INTO anime_category (anime_id, category_id) VALUES (1, 1)',
    );
    db.execute('''
INSERT INTO episode (
  id, anime_id, group_key, rel_path, file_name, file_size, episode_number,
  sort_index, is_extra, duration_ms, position_ms, is_watched, last_played_at,
  is_missing, created_at
) VALUES (
  1, 1, 'Season 1', 'Season 1/episode01.mp4', 'episode01.mp4', 1024, 1,
  0, 0, 120000, 45000, 0, '2025-01-03T00:00:00.000Z', 0,
  '2024-05-06T07:08:09.000Z'
)
''');
    db.execute('''
INSERT INTO episode (
  id, anime_id, group_key, rel_path, file_name, file_size, episode_number,
  sort_index, is_extra, duration_ms, position_ms, is_watched, last_played_at,
  is_missing, created_at
) VALUES (
  2, 1, 'Season 1', 'Season 1/episode02.mp4', 'episode02.mp4', 2048, 2,
  1, 0, 120000, 120000, 1, '2025-01-04T00:00:00.000Z', 0,
  '2024-05-06T07:08:09.000Z'
)
''');
    db.execute('''
INSERT INTO episode_group (anime_id, group_key, display_name, sort_order)
VALUES (1, 'Season 1', 'Season 1', 0)
''');
    db.execute(
      "INSERT INTO home_tab (id, name, sort_order, is_default) "
      "VALUES (1, 'Default', 0, 1)",
    );
    db.execute(
      "INSERT INTO home_tab (id, name, sort_order, is_default) "
      "VALUES (2, 'Seasonal', 1, 0)",
    );
    db.execute(
      'INSERT INTO anime_home_tab (anime_id, home_tab_id) VALUES (1, 1)',
    );
    db.execute(
      'INSERT INTO anime_home_tab (anime_id, home_tab_id) VALUES (2, 2)',
    );
    db.execute(
      "INSERT INTO setting (key, value) VALUES ('theme_mode', 'dark')",
    );
    db.execute('PRAGMA user_version = 3');
  } finally {
    db.close();
  }
}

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
      'anime_library_migration_test_',
    );
    databaseFile = File(p.join(tempDirectory.path, 'library.sqlite'));
    _createV1Database(databaseFile);
  });

  tearDown(() {
    if (tempDirectory.existsSync()) {
      tempDirectory.deleteSync(recursive: true);
    }
  });

  Future<Map<String, String>> schemaObjects(AppDatabase db) async {
    final rows = await db
        .customSelect(
          "SELECT type, name, sql FROM sqlite_master "
          "WHERE name NOT LIKE 'sqlite_%' ORDER BY type, name",
        )
        .get();
    return {
      for (final row in rows)
        '${row.read<String>('type')}:${row.read<String>('name')}':
            row.readNullable<String>('sql') ?? '',
    };
  }

  test('migrates a v1 database to v4 without losing any user data', () async {
    final db = openDatabase();
    try {
      await db.ensureInitialized();

      expect(db.schemaVersion, 4);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 4);

      final schema = await schemaObjects(db);
      expect(
        schema.keys,
        containsAll(<String>['table:episode', 'table:episode_group']),
      );
      expect(schema.keys, contains('index:idx_episode_anime'));
      expect(schema.keys, contains('index:idx_episode_last_played'));
      expect(
        schema['table:home_tab'],
        contains('"is_default" INTEGER NOT NULL DEFAULT 0'),
      );
      expect(
        schema['table:episode_group'],
        contains('"thumbnail_path" TEXT NULL'),
      );
      // Existing v1 tables are untouched.
      expect(
        schema.keys,
        containsAll(<String>[
          'table:anime',
          'table:category',
          'table:anime_category',
          'table:home_tab',
          'table:anime_home_tab',
          'table:setting',
          'index:idx_anime_title',
          'index:idx_anime_favorite',
        ]),
      );

      final animeRepository = AnimeRepository(db);
      final animeRows = await animeRepository.getAllAnime();
      expect(animeRows, hasLength(2));
      final existing = animeRows.first;
      expect(existing.id, 1);
      expect(existing.title, 'Existing Show');
      expect(existing.folderPath, r'C:\Anime\Existing Show');
      expect(existing.thumbnailPath, 'thumbnails/existing_abc123.png');
      expect(existing.description, 'Kept across migration');
      expect(existing.episodeCurrent, 4);
      expect(existing.episodeTotal, 12);
      expect(existing.watchStatus, WatchStatusValues.watching);
      expect(existing.isFavorite, isTrue);
      expect(existing.videoCount, 9);
      expect(existing.lastScannedAt, DateTime.utc(2025, 1, 2, 3, 4, 5));
      expect(existing.createdAt, DateTime.utc(2024, 5, 6, 7, 8, 9));
      expect(existing.updatedAt, DateTime.utc(2025, 1, 2, 3, 4, 5));
      expect(animeRows.last.title, 'Second Show');

      final categories = await CategoryRepository(db).getCategories();
      expect(categories.map((category) => category.name), ['Action', 'Drama']);
      final linked = await animeRepository.getCategoriesForAnime(1);
      expect(linked.map((category) => category.name), ['Action', 'Drama']);

      final settings = SettingsRepository(db);
      expect(await settings.getThemeMode(), ThemeMode.dark);

      final homeTabs = await db.select(db.homeTabTable).get();
      expect(homeTabs, hasLength(2));
      final defaultTab = homeTabs.singleWhere((tab) => tab.isDefault);
      expect(defaultTab.name, 'Default');
      expect(defaultTab.sortOrder, 0);
      final customTab = homeTabs.singleWhere((tab) => !tab.isDefault);
      expect(customTab.id, 1);
      expect(customTab.name, 'Favourites');

      // The existing Favourites link is preserved and the favourite anime
      // is seeded into Default without duplicating links.
      final linkedTabs = await db.select(db.animeHomeTabTable).get();
      expect(
        linkedTabs.map((link) => '${link.animeId}:${link.homeTabId}').toSet(),
        <String>{'1:${customTab.id}', '1:${defaultTab.id}'},
      );
      expect(linkedTabs, hasLength(2));

      expect(await db.select(db.episodeTable).get(), isEmpty);
      expect(await db.select(db.episodeGroupTable).get(), isEmpty);
    } finally {
      await db.close();
    }
  });

  test(
    'migrated database supports episode sync and keeps scan safety',
    () async {
      final db = openDatabase();
      try {
        await db.ensureInitialized();
        final animeRepository = AnimeRepository(db);
        final episodes = EpisodeRepository(db);
        final anime = (await animeRepository.getAnimeById(1))!;

        final outcome = await episodes.applyScanResult(
          animeId: anime.id,
          expectedFolderPath: anime.folderPath,
          files: const [
            ScannedEpisodeFile(
              relPath: 'Season 1/episode01.mp4',
              fileName: 'episode01.mp4',
              fileSize: 1024,
              groupKey: 'Season 1',
            ),
          ],
          scannedAt: DateTime.utc(2026, 1, 2),
        );
        expect(outcome.applied, isTrue);
        expect(outcome.videoCount, 1);
        expect(outcome.added, 1);

        final ordered = await episodes.getOrderedEpisodes(anime.id);
        expect(ordered, hasLength(1));
        expect(ordered.single.relPath, 'Season 1/episode01.mp4');
        final groups = await episodes.getEpisodeGroups(anime.id);
        expect(groups.map((group) => group.groupKey), ['Season 1']);

        // The migrated anime row keeps all other fields; only scan fields move.
        final saved = (await animeRepository.getAnimeById(anime.id))!;
        expect(saved.title, 'Existing Show');
        expect(saved.episodeCurrent, 4);
        expect(saved.thumbnailPath, 'thumbnails/existing_abc123.png');
        expect(saved.videoCount, 1);
        expect(saved.lastScannedAt, DateTime.utc(2026, 1, 2));
        expect(saved.updatedAt, anime.updatedAt);
      } finally {
        await db.close();
      }
    },
  );

  test('migrates a v2 database to v4, seeds Default, and preserves episodes and progress', () async {
    databaseFile.deleteSync();
    _createV2Database(databaseFile, existingTabName: 'Favourites');

    final db = openDatabase();
    try {
      await db.ensureInitialized();

      expect(db.schemaVersion, 4);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 4);

      final animeRepository = AnimeRepository(db);
      final animeRows = await animeRepository.getAllAnime();
      expect(animeRows.map((anime) => anime.title), [
        'Existing Show',
        'Second Show',
      ]);
      expect(animeRows.first.isFavorite, isTrue);
      expect(animeRows.last.isFavorite, isFalse);

      final episodes = await (db.select(
        db.episodeTable,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      expect(episodes, hasLength(2));
      final first = episodes.first;
      expect(first.groupKey, 'Season 1');
      expect(first.relPath, 'Season 1/episode01.mp4');
      expect(first.episodeNumber, 1);
      expect(first.durationMs, 120000);
      expect(first.positionMs, 45000);
      expect(first.isWatched, isFalse);
      expect(first.lastPlayedAt, DateTime.utc(2025, 1, 3));
      final second = episodes.last;
      expect(second.episodeNumber, 2);
      expect(second.positionMs, 120000);
      expect(second.isWatched, isTrue);
      expect(second.lastPlayedAt, DateTime.utc(2025, 1, 4));

      final groups = await db.select(db.episodeGroupTable).get();
      expect(groups, hasLength(1));
      expect(groups.single.groupKey, 'Season 1');
      expect(groups.single.displayName, 'Season 1');
      expect(groups.single.thumbnailPath, isNull);

      expect(
        (await animeRepository.getCategoriesForAnime(1)).map((c) => c.name),
        ['Action'],
      );

      final homeTabs = await db.select(db.homeTabTable).get();
      expect(homeTabs, hasLength(2));
      final defaultTab = homeTabs.singleWhere((tab) => tab.isDefault);
      expect(defaultTab.name, 'Default');
      expect(defaultTab.sortOrder, 0);
      final favouritesTab = homeTabs.singleWhere((tab) => !tab.isDefault);
      expect(favouritesTab.id, 1);
      expect(favouritesTab.name, 'Favourites');

      final links = await db.select(db.animeHomeTabTable).get();
      expect(
        links.map((link) => '${link.animeId}:${link.homeTabId}').toSet(),
        <String>{'1:${defaultTab.id}', '1:${favouritesTab.id}'},
      );
      expect(links, hasLength(2));
    } finally {
      await db.close();
    }
  });

  test('migrates a v3 database to v4, keeps all data, and leaves season poster paths null', () async {
    databaseFile.deleteSync();
    _createV3Database(databaseFile);

    final db = openDatabase();
    try {
      await db.ensureInitialized();

      expect(db.schemaVersion, 4);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.read<int>('user_version'), 4);

      // The new column exists on episode_group and is nullable.
      final columns = await db
          .customSelect('PRAGMA table_info(episode_group)')
          .get();
      final column = columns.singleWhere(
        (row) => row.read<String>('name') == 'thumbnail_path',
      );
      expect(column.read<String>('type'), 'TEXT');
      expect(column.read<int>('notnull'), 0);
      expect(column.data['dflt_value'], isNull);

      // Existing anime, categories, and settings remain intact.
      final animeRepository = AnimeRepository(db);
      final animeRows = await animeRepository.getAllAnime();
      expect(animeRows.map((anime) => anime.title), [
        'Existing Show',
        'Second Show',
      ]);
      expect(animeRows.first.isFavorite, isTrue);
      expect(animeRows.first.thumbnailPath, 'thumbnails/existing_abc123.png');
      expect(
        (await animeRepository.getCategoriesForAnime(1)).map((c) => c.name),
        ['Action'],
      );
      expect(await SettingsRepository(db).getThemeMode(), ThemeMode.dark);

      // Episodes and progress remain intact.
      final episodes = await (db.select(
        db.episodeTable,
      )..orderBy([(table) => OrderingTerm.asc(table.id)])).get();
      expect(episodes, hasLength(2));
      expect(episodes.first.positionMs, 45000);
      expect(episodes.first.lastPlayedAt, DateTime.utc(2025, 1, 3));
      expect(episodes.last.isWatched, isTrue);
      expect(episodes.last.positionMs, 120000);

      // Existing episode groups remain intact with a null poster path.
      final groups = await db.select(db.episodeGroupTable).get();
      expect(groups, hasLength(1));
      expect(groups.single.groupKey, 'Season 1');
      expect(groups.single.displayName, 'Season 1');
      expect(groups.single.thumbnailPath, isNull);

      // Collections and their links remain intact.
      final homeTabs = await db.select(db.homeTabTable).get();
      expect(homeTabs, hasLength(2));
      final defaultTab = homeTabs.singleWhere((tab) => tab.isDefault);
      expect(defaultTab.id, 1);
      expect(defaultTab.name, 'Default');
      final seasonalTab = homeTabs.singleWhere((tab) => !tab.isDefault);
      expect(seasonalTab.id, 2);
      expect(seasonalTab.name, 'Seasonal');
      final links = await db.select(db.animeHomeTabTable).get();
      expect(
        links.map((link) => '${link.animeId}:${link.homeTabId}').toSet(),
        <String>{'1:1', '2:2'},
      );

      // The repository can save and read a season poster after migration,
      // including creating a group row on demand.
      final episodeRepository = EpisodeRepository(db);
      expect(await episodeRepository.getGroupThumbnails(1), isEmpty);
      await episodeRepository.setGroupThumbnail(
        animeId: 2,
        groupKey: 'Season 2',
        storedRelativePath: 'thumbnails/2_s_abc123.png',
      );
      await episodeRepository.setGroupThumbnail(
        animeId: 1,
        groupKey: 'Season 1',
        storedRelativePath: 'thumbnails/1_s_def456.png',
      );
      expect(await episodeRepository.getGroupThumbnails(1), {
        'Season 1': 'thumbnails/1_s_def456.png',
      });
      expect(await episodeRepository.getGroupThumbnails(2), {
        'Season 2': 'thumbnails/2_s_abc123.png',
      });
    } finally {
      await db.close();
    }
  });

  test(
    'promotes an existing row named Default instead of creating a duplicate',
    () async {
      databaseFile.deleteSync();
      _createV2Database(
        databaseFile,
        existingTabName: 'default',
        existingLinkAnimeId: 2,
      );

      final db = openDatabase();
      try {
        await db.ensureInitialized();

        final homeTabs = await db.select(db.homeTabTable).get();
        expect(homeTabs, hasLength(1));
        final promoted = homeTabs.single;
        expect(promoted.id, 1);
        expect(promoted.name, 'default');
        expect(promoted.isDefault, isTrue);
        expect(promoted.sortOrder, 0);

        // The pre-existing custom link stays and favourite anime 1 is seeded.
        final links = await db.select(db.animeHomeTabTable).get();
        expect(
          links.map((link) => '${link.animeId}:${link.homeTabId}').toSet(),
          <String>{'1:1', '2:1'},
        );
        expect(links, hasLength(2));
      } finally {
        await db.close();
      }
    },
  );

  test('reopening an already migrated database is a no-op', () async {
    final first = openDatabase();
    try {
      await first.ensureInitialized();
      await EpisodeRepository(first).applyScanResult(
        animeId: 1,
        expectedFolderPath: r'C:\Anime\Existing Show',
        files: const [
          ScannedEpisodeFile(
            relPath: 'episode01.mp4',
            fileName: 'episode01.mp4',
            fileSize: 10,
            groupKey: '',
          ),
        ],
        scannedAt: DateTime.utc(2026, 2, 3),
      );
    } finally {
      await first.close();
    }

    final second = openDatabase();
    try {
      await second.ensureInitialized();
      final version = await second
          .customSelect('PRAGMA user_version')
          .getSingle();
      expect(version.read<int>('user_version'), 4);
      final episodes = await EpisodeRepository(second).getOrderedEpisodes(1);
      expect(episodes, hasLength(1));
      expect(episodes.single.fileName, 'episode01.mp4');
      expect((await AnimeRepository(second).getAllAnime()), hasLength(2));

      final homeTabs = await second.select(second.homeTabTable).get();
      expect(homeTabs, hasLength(2));
      expect(homeTabs.where((tab) => tab.isDefault), hasLength(1));
      final links = await second.select(second.animeHomeTabTable).get();
      expect(links, hasLength(2));
    } finally {
      await second.close();
    }
  });
}

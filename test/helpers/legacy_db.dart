import 'dart:io';

import 'package:sqlite3/sqlite3.dart' as sqlite;

/// Schema version 1 exactly as shipped with Phase 5.
const List<String> legacyV1Schema = <String>[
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
const List<String> legacyV2EpisodeSchema = <String>[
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

/// Creates a schema version 1 database with sample anime, categories, a custom
/// Home tab link, and settings.
void createLegacyV1Database(File file) {
  final db = sqlite.sqlite3.open(file.path);
  try {
    for (final statement in legacyV1Schema) {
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
void createLegacyV2Database(
  File file, {
  String? existingTabName,
  int existingLinkAnimeId = 1,
}) {
  final db = sqlite.sqlite3.open(file.path);
  try {
    for (final statement in <String>[
      ...legacyV1Schema,
      ...legacyV2EpisodeSchema,
    ]) {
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

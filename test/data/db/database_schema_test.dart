import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = createTestDatabase();
  });

  tearDown(() async {
    await db.close();
  });

  Future<Map<String, String>> schemaObjects() async {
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

  Future<int> insertAnime({String title = 'Test Anime', int? videoCount}) {
    final now = DateTime.now().toUtc();
    return db
        .into(db.animeTable)
        .insert(
          AnimeTableCompanion.insert(
            title: title,
            folderPath: r'C:\Anime\Test Anime',
            videoCount: Value(videoCount),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  test(
    'creates schema version 1 with all tables and foreign keys enabled',
    () async {
      await db.ensureInitialized();

      expect(db.schemaVersion, 1);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.data['user_version'], 1);
      final foreignKeys = await db
          .customSelect('PRAGMA foreign_keys')
          .getSingle();
      expect(foreignKeys.data['foreign_keys'], 1);

      final schema = await schemaObjects();
      final tableNames = schema.keys
          .where((key) => key.startsWith('table:'))
          .map((key) => key.substring('table:'.length))
          .toSet();
      expect(tableNames, {
        'anime',
        'category',
        'anime_category',
        'home_tab',
        'anime_home_tab',
        'setting',
      });
    },
  );

  test('creates the specified columns, types and constraints', () async {
    await db.ensureInitialized();
    final schema = await schemaObjects();

    final animeSql = schema['table:anime']!;
    expect(
      animeSql,
      contains('"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT'),
    );
    expect(animeSql, contains('"title" TEXT NOT NULL'));
    expect(animeSql, contains('"folder_path" TEXT NOT NULL'));
    expect(animeSql, contains('"thumbnail_path" TEXT NULL'));
    expect(animeSql, contains('"description" TEXT NULL'));
    expect(animeSql, contains('"episode_current" INTEGER NULL'));
    expect(animeSql, contains('"episode_total" INTEGER NULL'));
    expect(
      animeSql,
      contains(
        '"watch_status" TEXT NOT NULL DEFAULT \'none\' '
        'CHECK("watch_status" IN (\'none\', \'watching\', \'completed\', \'dropped\'))',
      ),
    );
    expect(animeSql, contains('"is_favorite" INTEGER NOT NULL DEFAULT 0'));
    expect(animeSql, contains('"video_count" INTEGER NULL'));
    expect(animeSql, contains('"last_scanned_at" TEXT NULL'));
    expect(animeSql, contains('"created_at" TEXT NOT NULL'));
    expect(animeSql, contains('"updated_at" TEXT NOT NULL'));

    expect(
      schema['table:category'],
      allOf(
        contains('"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT'),
        contains('"name" TEXT NOT NULL UNIQUE COLLATE NOCASE'),
        contains('"sort_order" INTEGER NOT NULL DEFAULT 0'),
      ),
    );
    expect(
      schema['table:home_tab'],
      allOf(
        contains('"id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT'),
        contains('"name" TEXT NOT NULL UNIQUE COLLATE NOCASE'),
        contains('"sort_order" INTEGER NOT NULL DEFAULT 0'),
      ),
    );
    expect(
      schema['table:anime_category'],
      allOf(
        contains(
          '"anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE',
        ),
        contains(
          '"category_id" INTEGER NOT NULL REFERENCES category (id) ON DELETE CASCADE',
        ),
        contains('PRIMARY KEY ("anime_id", "category_id")'),
      ),
    );
    expect(
      schema['table:anime_home_tab'],
      allOf(
        contains(
          '"anime_id" INTEGER NOT NULL REFERENCES anime (id) ON DELETE CASCADE',
        ),
        contains(
          '"home_tab_id" INTEGER NOT NULL REFERENCES home_tab (id) ON DELETE CASCADE',
        ),
        contains('PRIMARY KEY ("anime_id", "home_tab_id")'),
      ),
    );
    expect(
      schema['table:setting'],
      allOf(
        contains('"key" TEXT NOT NULL'),
        contains('"value" TEXT NOT NULL'),
        contains('PRIMARY KEY ("key")'),
      ),
    );
  });

  test('creates the title and favourite indexes', () async {
    await db.ensureInitialized();
    final schema = await schemaObjects();

    expect(
      schema['index:idx_anime_title'],
      'CREATE INDEX idx_anime_title ON anime (title COLLATE NOCASE)',
    );
    expect(
      schema['index:idx_anime_favorite'],
      'CREATE INDEX idx_anime_favorite ON anime (is_favorite)',
    );
  });

  test(
    'applies anime defaults and preserves NULL versus zero video_count',
    () async {
      final defaultId = await insertAnime();
      final zeroId = await insertAnime(title: 'Zero Videos', videoCount: 0);

      final defaultAnime = await (db.select(
        db.animeTable,
      )..where((table) => table.id.equals(defaultId))).getSingle();
      expect(defaultAnime.watchStatus, WatchStatusValues.none);
      expect(defaultAnime.isFavorite, isFalse);
      expect(defaultAnime.videoCount, isNull);

      final zeroAnime = await (db.select(
        db.animeTable,
      )..where((table) => table.id.equals(zeroId))).getSingle();
      expect(zeroAnime.videoCount, 0);
      expect(zeroAnime.videoCount, isNotNull);
    },
  );

  test('enforces valid watch status values', () async {
    final now = DateTime.now().toUtc();
    await expectLater(
      db
          .into(db.animeTable)
          .insert(
            AnimeTableCompanion.insert(
              title: 'Invalid Status',
              folderPath: r'C:\Anime\Invalid',
              watchStatus: const Value('paused'),
              createdAt: now,
              updatedAt: now,
            ),
          ),
      throwsA(isA<SqliteException>()),
    );
  });

  test(
    'enforces case-insensitive unique category and home tab names',
    () async {
      await db
          .into(db.categoryTable)
          .insert(CategoryTableCompanion.insert(name: 'Action'));
      await expectLater(
        db
            .into(db.categoryTable)
            .insert(CategoryTableCompanion.insert(name: 'action')),
        throwsA(isA<SqliteException>()),
      );

      await db
          .into(db.homeTabTable)
          .insert(HomeTabTableCompanion.insert(name: 'Favourites'));
      await expectLater(
        db
            .into(db.homeTabTable)
            .insert(HomeTabTableCompanion.insert(name: 'FAVOURITES')),
        throwsA(isA<SqliteException>()),
      );
    },
  );

  test(
    'enforces foreign keys and composite primary keys on associations',
    () async {
      final animeId = await insertAnime();
      final categoryId = await db
          .into(db.categoryTable)
          .insert(CategoryTableCompanion.insert(name: 'Action'));

      await expectLater(
        db
            .into(db.animeCategoryTable)
            .insert(
              AnimeCategoryTableCompanion.insert(
                animeId: 9999,
                categoryId: categoryId,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
      await expectLater(
        db
            .into(db.animeCategoryTable)
            .insert(
              AnimeCategoryTableCompanion.insert(
                animeId: animeId,
                categoryId: 9999,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      await db
          .into(db.animeCategoryTable)
          .insert(
            AnimeCategoryTableCompanion.insert(
              animeId: animeId,
              categoryId: categoryId,
            ),
          );
      await expectLater(
        db
            .into(db.animeCategoryTable)
            .insert(
              AnimeCategoryTableCompanion.insert(
                animeId: animeId,
                categoryId: categoryId,
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    },
  );

  test('deleting anime cascades category and home tab links', () async {
    final animeId = await insertAnime();
    final categoryId = await db
        .into(db.categoryTable)
        .insert(CategoryTableCompanion.insert(name: 'Action'));
    final homeTabId = await db
        .into(db.homeTabTable)
        .insert(HomeTabTableCompanion.insert(name: 'Favourites'));
    await db
        .into(db.animeCategoryTable)
        .insert(
          AnimeCategoryTableCompanion.insert(
            animeId: animeId,
            categoryId: categoryId,
          ),
        );
    await db
        .into(db.animeHomeTabTable)
        .insert(
          AnimeHomeTabTableCompanion.insert(
            animeId: animeId,
            homeTabId: homeTabId,
          ),
        );

    await (db.delete(
      db.animeTable,
    )..where((table) => table.id.equals(animeId))).go();

    expect(await db.select(db.animeCategoryTable).get(), isEmpty);
    expect(await db.select(db.animeHomeTabTable).get(), isEmpty);
    expect(await db.select(db.categoryTable).get(), hasLength(1));
    expect(await db.select(db.homeTabTable).get(), hasLength(1));
  });
}

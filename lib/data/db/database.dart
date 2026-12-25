import 'package:drift/drift.dart';

import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    AnimeTable,
    CategoryTable,
    AnimeCategoryTable,
    HomeTabTable,
    AnimeHomeTabTable,
    EpisodeTable,
    EpisodeGroupTable,
    SettingTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 4;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
      await _ensureDefaultHomeTab();
    },
    onUpgrade: (migrator, from, to) async {
      // Version 1 is the original schema. Version 2 adds episode tables
      // for per-file tracking. Version 3 marks the built-in Default Home
      // collection and seeds its memberships from existing favourites.
      // Version 4 adds the optional season poster path on episode groups.
      // Existing tables and rows are never dropped.
      if (from < 2) {
        await migrator.createTable(episodeTable);
        await migrator.createTable(episodeGroupTable);
        await migrator.createIndex(idxEpisodeAnime);
        await migrator.createIndex(idxEpisodeLastPlayed);
      }
      if (from < 3) {
        await migrator.addColumn(homeTabTable, homeTabTable.isDefault);
        final defaultId = await _ensureDefaultHomeTab();
        await customStatement(
          'INSERT OR IGNORE INTO anime_home_tab (anime_id, home_tab_id) '
          'SELECT id, $defaultId FROM anime WHERE is_favorite = 1',
        );
      }
      // A v1 database creates `episode_group` above from the current schema,
      // which already includes `thumbnail_path`, so only add the column when
      // the table pre-existed.
      if (from >= 2 && from < 4) {
        await migrator.addColumn(
          episodeGroupTable,
          episodeGroupTable.thumbnailPath,
        );
      }
    },
    beforeOpen: (details) async {
      // SQLite disables foreign keys per connection unless explicitly enabled.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Opens the database and runs pending migrations if it has not been opened
  /// yet. Used during application startup so failures surface before the main
  /// shell is displayed.
  Future<void> ensureInitialized() async {
    await customSelect('SELECT 1').get();
  }

  /// Returns the built-in Default Home collection id, creating the row when it
  /// is missing. If a row simply named `Default` already exists it is promoted
  /// instead of inserting a duplicate name.
  Future<int> _ensureDefaultHomeTab() async {
    final marked = await customSelect(
      'SELECT id FROM home_tab WHERE is_default = 1 ORDER BY id LIMIT 1',
    ).getSingleOrNull();
    if (marked != null) {
      return marked.read<int>('id');
    }
    final named = await customSelect(
      "SELECT id FROM home_tab WHERE name = 'Default' COLLATE NOCASE "
      'ORDER BY id LIMIT 1',
    ).getSingleOrNull();
    if (named != null) {
      final id = named.read<int>('id');
      await customStatement(
        'UPDATE home_tab SET is_default = 1 WHERE id = $id',
      );
      return id;
    }
    await customStatement(
      "INSERT INTO home_tab (name, sort_order, is_default) "
      "VALUES ('Default', 0, 1)",
    );
    final inserted = await customSelect('SELECT last_insert_rowid() AS id')
        .getSingle();
    return inserted.read<int>('id');
  }
}

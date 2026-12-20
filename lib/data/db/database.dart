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
    SettingTable,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (migrator) async {
      await migrator.createAll();
    },
    onUpgrade: (migrator, from, to) async {
      // Schema version 1 is the migration baseline. Future versions add
      // step-by-step migrations here before incrementing [schemaVersion].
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
}

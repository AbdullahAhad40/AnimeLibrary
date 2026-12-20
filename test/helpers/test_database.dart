import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/core/storage/storage_paths_provider.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

AppDatabase createTestDatabase() {
  return createAppDatabase(
    DatabaseConnection(
      NativeDatabase.memory(),
      closeStreamsSynchronously: true,
    ),
  );
}

StoragePaths testStoragePaths({
  String userDataDirectory = r'C:\test-only\AnimeLibrary\userdata',
  bool usesAppDataFallback = false,
}) {
  return StoragePaths(
    userDataDirectory: userDataDirectory,
    usesAppDataFallback: usesAppDataFallback,
  );
}

List<Override> testDatabaseOverrides({
  required AppDatabase database,
  StoragePaths? storagePaths,
}) {
  return [
    databaseProvider.overrideWithValue(database),
    storagePathsProvider.overrideWithValue(storagePaths ?? testStoragePaths()),
  ];
}

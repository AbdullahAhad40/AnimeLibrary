import 'package:anime_library/app.dart';
import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/core/storage/storage_paths_provider.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import 'fake_folder_status_service.dart';
import 'test_database.dart';

Future<AppDatabase> pumpTestApp(
  WidgetTester tester, {
  AppDatabase? database,
  StoragePaths? storagePaths,
  Override? storagePathsOverride,
  FolderStatusService? folderStatusService,
  List<Override> overrides = const [],
}) async {
  final db = database ?? createTestDatabase();
  addTearDown(() async {
    await db.close();
  });

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(db),
        storagePathsOverride ??
            storagePathsProvider.overrideWithValue(
              storagePaths ?? testStoragePaths(),
            ),
        folderStatusServiceProvider.overrideWithValue(
          folderStatusService ?? defaultTestFolderStatusService,
        ),
        ...overrides,
      ],
      child: const AnimeLibraryApp(),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

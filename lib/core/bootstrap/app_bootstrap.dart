import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../data/db/database_provider.dart';
import '../../data/repositories/settings_repository.dart';
import '../models/library_sort.dart';
import '../storage/storage_paths.dart';
import '../storage/storage_paths_provider.dart';

/// Data prepared before the main navigation shell is shown.
class AppBootstrap {
  const AppBootstrap({
    required this.storagePaths,
    required this.initialThemeMode,
    required this.initialLibrarySort,
  });

  final StoragePaths storagePaths;
  final ThemeMode initialThemeMode;
  final LibrarySortOption initialLibrarySort;
}

/// Resolves storage, opens/migrates the database, and loads initial settings.
///
/// Errors are captured by the [AsyncValue] so the app can present a readable
/// startup error instead of crashing.
final appBootstrapProvider = FutureProvider<AppBootstrap>((ref) async {
  final storagePaths = ref.watch(storagePathsProvider);
  final database = ref.watch(databaseProvider);
  await database.ensureInitialized();

  final settingsRepository = ref.watch(settingsRepositoryProvider);
  final initialThemeMode = await settingsRepository.getThemeMode();
  final initialLibrarySort = await settingsRepository.getLibrarySort();

  return AppBootstrap(
    storagePaths: storagePaths,
    initialThemeMode: initialThemeMode,
    initialLibrarySort: initialLibrarySort,
  );
});

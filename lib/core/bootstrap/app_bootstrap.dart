import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../data/db/database_provider.dart';
import '../../data/repositories/home_collection_repository.dart';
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
    this.initialUseWindowsAccent = false,
    this.initialCheckFoldersAtStartup = true,
  });

  final StoragePaths storagePaths;
  final ThemeMode initialThemeMode;
  final LibrarySortOption initialLibrarySort;

  /// Whether the Windows accent color seeds the theme palette at startup.
  final bool initialUseWindowsAccent;

  /// Whether anime folders are checked for availability at startup.
  final bool initialCheckFoldersAtStartup;
}

/// Resolves storage, opens/migrates the database, and loads initial settings.
///
/// Errors are captured by the [AsyncValue] so the app can present a readable
/// startup error instead of crashing.
final appBootstrapProvider = FutureProvider<AppBootstrap>((ref) async {
  final storagePaths = ref.watch(storagePathsProvider);
  final database = ref.watch(databaseProvider);
  await database.ensureInitialized();
  await ref.watch(homeCollectionRepositoryProvider).ensureDefaultCollection();

  final settingsRepository = ref.watch(settingsRepositoryProvider);
  final initialThemeMode = await settingsRepository.getThemeMode();
  final initialLibrarySort = await settingsRepository.getLibrarySort();
  final initialUseWindowsAccent = await settingsRepository
      .getUseWindowsAccent();
  final initialCheckFoldersAtStartup = await settingsRepository
      .getCheckFoldersAtStartup();

  return AppBootstrap(
    storagePaths: storagePaths,
    initialThemeMode: initialThemeMode,
    initialLibrarySort: initialLibrarySort,
    initialUseWindowsAccent: initialUseWindowsAccent,
    initialCheckFoldersAtStartup: initialCheckFoldersAtStartup,
  );
});

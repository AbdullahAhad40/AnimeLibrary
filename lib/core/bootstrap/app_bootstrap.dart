import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../data/db/database_provider.dart';
import '../../data/repositories/settings_repository.dart';
import '../storage/storage_paths.dart';
import '../storage/storage_paths_provider.dart';

/// Data prepared before the main navigation shell is shown.
class AppBootstrap {
  const AppBootstrap({
    required this.storagePaths,
    required this.initialThemeMode,
  });

  final StoragePaths storagePaths;
  final ThemeMode initialThemeMode;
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

  return AppBootstrap(
    storagePaths: storagePaths,
    initialThemeMode: initialThemeMode,
  );
});

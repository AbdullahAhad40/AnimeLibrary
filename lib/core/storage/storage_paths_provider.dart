import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'storage_paths.dart';

/// Resolves the storage paths used by the running application.
///
/// Set `--dart-define=ANIME_LIBRARY_DATA_DIR=<path>` (or
/// `ANIME_LIBRARY_DATA_DIR` in the environment when supported) to force a
/// specific data directory. The override is strict and never falls back.
final storagePathsProvider = Provider<StoragePaths>((ref) {
  const configuredOverride = String.fromEnvironment('ANIME_LIBRARY_DATA_DIR');
  final environmentOverride = Platform.environment['ANIME_LIBRARY_DATA_DIR'];
  final override = configuredOverride.isNotEmpty
      ? configuredOverride
      : environmentOverride;
  return StoragePathsResolver(
    executablePath: Platform.resolvedExecutable,
    workingDirectory: Directory.current.path,
    appDataDirectory: Platform.environment['APPDATA'],
    overrideDirectory: override,
    isDebugMode: kDebugMode,
  ).resolve();
});

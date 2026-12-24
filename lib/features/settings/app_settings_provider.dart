import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';
import '../../data/services/app_settings.dart';

/// Loads all player and tracking settings in one read.
final appSettingsProvider = FutureProvider<AppSettings>((ref) async {
  final repository = ref.watch(settingsRepositoryProvider);
  final results = await Future.wait<Object>([
    repository.getWatchedThresholdPercent(),
    repository.getAutoUpdateStatus(),
    repository.getAutoplayNext(),
    repository.getResumeMode(),
    repository.getScanOnOpen(),
    repository.getShowExtras(),
    repository.getCheckFoldersAtStartup(),
    repository.getUseWindowsAccent(),
    repository.getPlayerVolume(),
    repository.getPlayerMuted(),
  ]);
  return AppSettings(
    watchedThresholdPercent: results[0] as int,
    autoUpdateStatus: results[1] as bool,
    autoplayNext: results[2] as bool,
    resumeMode: results[3] as String,
    scanOnOpen: results[4] as bool,
    showExtras: results[5] as bool,
    checkFoldersAtStartup: results[6] as bool,
    useWindowsAccent: results[7] as bool,
    volume: results[8] as double,
    muted: results[9] as bool,
  );
});

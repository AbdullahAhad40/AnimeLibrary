import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../core/models/library_sort.dart';
import '../../core/theme/app_font.dart';
import '../../core/theme/app_palette.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import '../services/app_settings.dart';
import 'repository_exceptions.dart';

abstract final class SettingKeys {
  static const String themeMode = 'theme_mode';
  static const String storageFallbackNoticeDismissed =
      'storage_fallback_notice_dismissed';
  static const String librarySort = 'library_sort';
  static const String librarySortDesc = 'library_sort_desc';
  static const String watchedThreshold = 'watched_threshold';
  static const String autoUpdateStatus = 'auto_update_status';
  static const String autoplayNext = 'autoplay_next';
  static const String resumeMode = 'resume_mode';
  static const String scanOnOpen = 'scan_on_open';
  static const String showExtras = 'show_extras';
  static const String checkFoldersStartup = 'check_folders_startup';
  static const String useWindowsAccent = 'use_windows_accent';
  static const String playerVolume = 'volume';
  static const String playerMuted = 'player_muted';
  static const String darkPalette = 'dark_palette';
  static const String lightPalette = 'light_palette';
  static const String appFont = 'app_font';
}

class SettingsRepository {
  SettingsRepository(this._db);

  final AppDatabase _db;

  Future<String?> getString(String key) {
    return _guard('Could not read the saved setting.', () async {
      final row = await (_db.select(
        _db.settingTable,
      )..where((table) => table.key.equals(key))).getSingleOrNull();
      return row?.value;
    });
  }

  Future<void> setString(String key, String value) {
    return _guard('Could not save the setting.', () async {
      await _db
          .into(_db.settingTable)
          .insertOnConflictUpdate(
            SettingTableCompanion.insert(key: key, value: value),
          );
    });
  }

  Future<void> removeString(String key) {
    return _guard('Could not remove the saved setting.', () async {
      await (_db.delete(
        _db.settingTable,
      )..where((table) => table.key.equals(key))).go();
    });
  }

  Future<ThemeMode> getThemeMode() async {
    final value = await getString(SettingKeys.themeMode);
    return parseThemeMode(value);
  }

  Future<void> setThemeMode(ThemeMode mode) {
    return setString(SettingKeys.themeMode, serializeThemeMode(mode));
  }

  Future<LibrarySortOption> getLibrarySort() async {
    final values = await _guard('Could not read the saved setting.', () async {
      final rows =
          await (_db.select(_db.settingTable)..where(
                (table) => table.key.isIn([
                  SettingKeys.librarySort,
                  SettingKeys.librarySortDesc,
                ]),
              ))
              .get();
      return {for (final row in rows) row.key: row.value};
    });
    return parseLibrarySort(
      values[SettingKeys.librarySort],
      values[SettingKeys.librarySortDesc],
    );
  }

  Future<void> setLibrarySort(LibrarySortOption option) {
    final serialized = serializeLibrarySort(option);
    return _guard('Could not save the setting.', () {
      return _db.transaction(() async {
        await _db
            .into(_db.settingTable)
            .insertOnConflictUpdate(
              SettingTableCompanion.insert(
                key: SettingKeys.librarySort,
                value: serialized.sort,
              ),
            );
        await _db
            .into(_db.settingTable)
            .insertOnConflictUpdate(
              SettingTableCompanion.insert(
                key: SettingKeys.librarySortDesc,
                value: serialized.desc,
              ),
            );
      });
    });
  }

  Future<bool> isFallbackNoticeDismissed() async {
    return await getString(SettingKeys.storageFallbackNoticeDismissed) == '1';
  }

  Future<void> dismissFallbackNotice() {
    return setString(SettingKeys.storageFallbackNoticeDismissed, '1');
  }

  /// Percentage of an episode that must be played to mark it watched.
  Future<int> getWatchedThresholdPercent() async {
    final value = int.tryParse(
      await getString(SettingKeys.watchedThreshold) ?? '',
    );
    if (value == null) {
      return AppSettingsDefaults.watchedThresholdPercent;
    }
    return value.clamp(70, 100);
  }

  Future<void> setWatchedThresholdPercent(int percent) {
    return setString(
      SettingKeys.watchedThreshold,
      percent.clamp(70, 100).toString(),
    );
  }

  Future<bool> getAutoUpdateStatus() async {
    return await getString(SettingKeys.autoUpdateStatus) != '0';
  }

  Future<void> setAutoUpdateStatus(bool enabled) {
    return setString(SettingKeys.autoUpdateStatus, enabled ? '1' : '0');
  }

  Future<bool> getAutoplayNext() async {
    return await getString(SettingKeys.autoplayNext) != '0';
  }

  Future<void> setAutoplayNext(bool enabled) {
    return setString(SettingKeys.autoplayNext, enabled ? '1' : '0');
  }

  /// Either [AppSettingsDefaults.resumeModeAutomatic] or
  /// [AppSettingsDefaults.resumeModeAsk].
  Future<String> getResumeMode() async {
    final value = await getString(SettingKeys.resumeMode);
    return value == AppSettingsDefaults.resumeModeAsk
        ? AppSettingsDefaults.resumeModeAsk
        : AppSettingsDefaults.resumeModeAutomatic;
  }

  Future<void> setResumeMode(String mode) {
    return setString(
      SettingKeys.resumeMode,
      mode == AppSettingsDefaults.resumeModeAsk
          ? AppSettingsDefaults.resumeModeAsk
          : AppSettingsDefaults.resumeModeAutomatic,
    );
  }

  Future<bool> getScanOnOpen() async {
    return await getString(SettingKeys.scanOnOpen) != '0';
  }

  Future<void> setScanOnOpen(bool enabled) {
    return setString(SettingKeys.scanOnOpen, enabled ? '1' : '0');
  }

  /// Whether extras (openings, trailers, ...) are shown in episode lists.
  Future<bool> getShowExtras() async {
    return await getString(SettingKeys.showExtras) == '1';
  }

  Future<void> setShowExtras(bool show) {
    return setString(SettingKeys.showExtras, show ? '1' : '0');
  }

  /// Whether anime folders are checked for availability at startup.
  Future<bool> getCheckFoldersAtStartup() async {
    return await getString(SettingKeys.checkFoldersStartup) != '0';
  }

  Future<void> setCheckFoldersAtStartup(bool enabled) {
    return setString(SettingKeys.checkFoldersStartup, enabled ? '1' : '0');
  }

  /// Whether the Windows accent color seeds the theme palette.
  Future<bool> getUseWindowsAccent() async {
    return await getString(SettingKeys.useWindowsAccent) == '1';
  }

  Future<void> setUseWindowsAccent(bool enabled) {
    return setString(SettingKeys.useWindowsAccent, enabled ? '1' : '0');
  }

  /// Accent palette used by the dark theme.
  Future<AppPalette> getDarkPalette() async {
    return AppPalette.parse(await getString(SettingKeys.darkPalette));
  }

  Future<void> setDarkPalette(AppPalette palette) {
    return setString(SettingKeys.darkPalette, palette.id);
  }

  /// Accent palette used by the light theme.
  Future<AppPalette> getLightPalette() async {
    return AppPalette.parse(await getString(SettingKeys.lightPalette));
  }

  Future<void> setLightPalette(AppPalette palette) {
    return setString(SettingKeys.lightPalette, palette.id);
  }

  /// Font applied across the app; unknown values fall back to system.
  Future<AppFont> getAppFont() async {
    return AppFont.parse(await getString(SettingKeys.appFont));
  }

  Future<void> setAppFont(AppFont font) {
    return setString(SettingKeys.appFont, font.id);
  }

  /// Player volume from 0 to 100, remembered between sessions.
  Future<double> getPlayerVolume() async {
    final value = double.tryParse(
      await getString(SettingKeys.playerVolume) ?? '',
    );
    if (value == null) {
      return AppSettingsDefaults.volume;
    }
    return value.clamp(0, 100);
  }

  Future<void> setPlayerVolume(double volume) {
    return setString(
      SettingKeys.playerVolume,
      volume.clamp(0, 100).toStringAsFixed(1),
    );
  }

  Future<bool> getPlayerMuted() async {
    return await getString(SettingKeys.playerMuted) == '1';
  }

  Future<void> setPlayerMuted(bool muted) {
    return setString(SettingKeys.playerMuted, muted ? '1' : '0');
  }

  static ThemeMode parseThemeMode(String? value) {
    return switch (value) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static String serializeThemeMode(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
    };
  }

  static LibrarySortOption parseLibrarySort(String? sort, String? desc) {
    return switch (sort) {
      'title' =>
        desc == '1' ? LibrarySortOption.titleDesc : LibrarySortOption.titleAsc,
      'recently_added' => LibrarySortOption.recentlyAdded,
      'recently_edited' => LibrarySortOption.recentlyEdited,
      'episode_count' => LibrarySortOption.episodeCount,
      _ => LibrarySortOption.titleAsc,
    };
  }

  static ({String sort, String desc}) serializeLibrarySort(
    LibrarySortOption option,
  ) {
    return switch (option) {
      LibrarySortOption.titleAsc => (sort: 'title', desc: '0'),
      LibrarySortOption.titleDesc => (sort: 'title', desc: '1'),
      LibrarySortOption.recentlyAdded => (sort: 'recently_added', desc: '1'),
      LibrarySortOption.recentlyEdited => (sort: 'recently_edited', desc: '1'),
      LibrarySortOption.episodeCount => (sort: 'episode_count', desc: '1'),
    };
  }

  Future<T> _guard<T>(String message, Future<T> Function() operation) async {
    try {
      return await operation();
    } on RepositoryException {
      rethrow;
    } catch (error) {
      throw PersistenceException(message, cause: error);
    }
  }
}

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepository(ref.watch(databaseProvider));
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../core/models/library_sort.dart';
import '../db/database.dart';
import '../db/database_provider.dart';
import 'repository_exceptions.dart';

abstract final class SettingKeys {
  static const String themeMode = 'theme_mode';
  static const String storageFallbackNoticeDismissed =
      'storage_fallback_notice_dismissed';
  static const String librarySort = 'library_sort';
  static const String librarySortDesc = 'library_sort_desc';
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

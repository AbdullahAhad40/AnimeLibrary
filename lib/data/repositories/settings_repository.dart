import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../db/database.dart';
import '../db/database_provider.dart';
import 'repository_exceptions.dart';

abstract final class SettingKeys {
  static const String themeMode = 'theme_mode';
  static const String storageFallbackNoticeDismissed =
      'storage_fallback_notice_dismissed';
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

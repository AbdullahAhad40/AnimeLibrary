import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late SettingsRepository repository;

  setUp(() {
    db = createTestDatabase();
    repository = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('reads, writes, updates, and removes settings', () async {
    expect(await repository.getString('sample_key'), isNull);

    await repository.setString('sample_key', 'first');
    expect(await repository.getString('sample_key'), 'first');

    await repository.setString('sample_key', 'second');
    expect(await repository.getString('sample_key'), 'second');

    await repository.setString('other_key', 'value');
    expect(await repository.getString('other_key'), 'value');

    await repository.removeString('sample_key');
    expect(await repository.getString('sample_key'), isNull);
    await repository.removeString('missing_key');
    expect(await repository.getString('other_key'), 'value');
  });

  test(
    'persists theme mode values and falls back to system for invalid data',
    () async {
      expect(await repository.getThemeMode(), ThemeMode.system);

      await repository.setThemeMode(ThemeMode.dark);
      expect(await repository.getThemeMode(), ThemeMode.dark);
      expect(await repository.getString(SettingKeys.themeMode), 'dark');

      await repository.setThemeMode(ThemeMode.light);
      expect(await repository.getThemeMode(), ThemeMode.light);
      expect(await repository.getString(SettingKeys.themeMode), 'light');

      await repository.setThemeMode(ThemeMode.system);
      expect(await repository.getThemeMode(), ThemeMode.system);
      expect(await repository.getString(SettingKeys.themeMode), 'system');

      await repository.setString(SettingKeys.themeMode, 'sepia');
      expect(await repository.getThemeMode(), ThemeMode.system);

      await repository.removeString(SettingKeys.themeMode);
      expect(await repository.getThemeMode(), ThemeMode.system);
    },
  );

  test('persists dismissal of the storage fallback notice', () async {
    expect(await repository.isFallbackNoticeDismissed(), isFalse);

    await repository.dismissFallbackNotice();

    expect(await repository.isFallbackNoticeDismissed(), isTrue);
    expect(
      await repository.getString(SettingKeys.storageFallbackNoticeDismissed),
      '1',
    );
  });

  test('round-trips every library sort option', () async {
    expect(await repository.getLibrarySort(), LibrarySortOption.titleAsc);

    for (final option in LibrarySortOption.values) {
      await repository.setLibrarySort(option);
      expect(await repository.getLibrarySort(), option);
      final serialized = SettingsRepository.serializeLibrarySort(option);
      expect(
        await repository.getString(SettingKeys.librarySort),
        serialized.sort,
      );
      expect(
        await repository.getString(SettingKeys.librarySortDesc),
        serialized.desc,
      );
    }
  });

  test('parses missing, partial, and invalid sort values safely', () async {
    expect(
      SettingsRepository.parseLibrarySort(null, null),
      LibrarySortOption.titleAsc,
    );
    expect(
      SettingsRepository.parseLibrarySort('unknown', '1'),
      LibrarySortOption.titleAsc,
    );
    expect(
      SettingsRepository.parseLibrarySort('title', null),
      LibrarySortOption.titleAsc,
    );
    expect(
      SettingsRepository.parseLibrarySort('title', '0'),
      LibrarySortOption.titleAsc,
    );
    expect(
      SettingsRepository.parseLibrarySort('title', '1'),
      LibrarySortOption.titleDesc,
    );
    expect(
      SettingsRepository.parseLibrarySort('recently_added', '1'),
      LibrarySortOption.recentlyAdded,
    );

    await repository.setString(SettingKeys.librarySort, 'unexpected');
    await repository.setString(SettingKeys.librarySortDesc, '1');
    expect(await repository.getLibrarySort(), LibrarySortOption.titleAsc);

    await repository.setString(SettingKeys.librarySort, 'title');
    await repository.removeString(SettingKeys.librarySortDesc);
    expect(await repository.getLibrarySort(), LibrarySortOption.titleAsc);
  });
}

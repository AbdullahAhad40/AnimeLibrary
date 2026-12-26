import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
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

  test('persists dark and light palettes independently', () async {
    expect(await repository.getDarkPalette(), AppPalette.defaultPalette);
    expect(await repository.getLightPalette(), AppPalette.defaultPalette);

    for (final palette in AppPalette.values) {
      await repository.setDarkPalette(palette);
      expect(await repository.getDarkPalette(), palette);
      expect(
        await repository.getString(SettingKeys.darkPalette),
        palette.id,
      );
      expect(await repository.getLightPalette(), AppPalette.defaultPalette);
    }
    for (final palette in AppPalette.values) {
      await repository.setLightPalette(palette);
      expect(await repository.getLightPalette(), palette);
      expect(
        await repository.getString(SettingKeys.lightPalette),
        palette.id,
      );
    }

    await repository.setDarkPalette(AppPalette.rose);
    await repository.setLightPalette(AppPalette.orange);
    expect(await repository.getDarkPalette(), AppPalette.rose);
    expect(await repository.getLightPalette(), AppPalette.orange);
    final rows = await db.select(db.settingTable).get();
    expect(
      {for (final row in rows) row.key: row.value},
      {
        SettingKeys.darkPalette: 'rose',
        SettingKeys.lightPalette: 'orange',
      },
    );

    await repository.setString(SettingKeys.darkPalette, 'not-a-palette');
    await repository.removeString(SettingKeys.lightPalette);
    expect(await repository.getDarkPalette(), AppPalette.defaultPalette);
    expect(await repository.getLightPalette(), AppPalette.defaultPalette);
  });

  test('persists the app font and falls back to system for invalid data', () async {
    expect(await repository.getAppFont(), AppFont.system);

    for (final font in AppFont.values) {
      await repository.setAppFont(font);
      expect(await repository.getAppFont(), font);
      expect(await repository.getString(SettingKeys.appFont), font.id);
    }

    await repository.setDarkPalette(AppPalette.blue);
    await repository.setLightPalette(AppPalette.green);
    await repository.setAppFont(AppFont.inter);
    expect(await repository.getDarkPalette(), AppPalette.blue);
    expect(await repository.getLightPalette(), AppPalette.green);
    expect(await repository.getAppFont(), AppFont.inter);
    final keys = (await db.select(db.settingTable).get())
        .map((row) => row.key)
        .toSet();
    expect(keys, {
      SettingKeys.darkPalette,
      SettingKeys.lightPalette,
      SettingKeys.appFont,
    });

    await repository.setString(SettingKeys.appFont, 'missing-font');
    expect(await repository.getAppFont(), AppFont.system);
    await repository.removeString(SettingKeys.appFont);
    expect(await repository.getAppFont(), AppFont.system);
  });

  test('wraps palette and font storage failures in PersistenceException', () async {
    final brokenDb = createTestDatabase();
    addTearDown(brokenDb.close);
    await brokenDb.customStatement('DROP TABLE setting');
    final failing = SettingsRepository(brokenDb);

    await expectLater(
      failing.setDarkPalette(AppPalette.red),
      throwsA(isA<PersistenceException>()),
    );
    await expectLater(
      failing.setLightPalette(AppPalette.red),
      throwsA(isA<PersistenceException>()),
    );
    await expectLater(
      failing.setAppFont(AppFont.inter),
      throwsA(isA<PersistenceException>()),
    );
    await expectLater(
      failing.getDarkPalette(),
      throwsA(isA<PersistenceException>()),
    );
    await expectLater(
      failing.getLightPalette(),
      throwsA(isA<PersistenceException>()),
    );
    await expectLater(
      failing.getAppFont(),
      throwsA(isA<PersistenceException>()),
    );
  });
}

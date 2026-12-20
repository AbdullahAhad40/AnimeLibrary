import 'package:anime_library/core/bootstrap/app_bootstrap.dart';
import 'package:anime_library/core/theme/amoled.dart';
import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/core/theme/app_theme_extensions.dart';
import 'package:anime_library/core/theme/porcelain.dart';
import 'package:anime_library/core/theme/theme_controller.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/test_database.dart';

void main() {
  group('AMOLED dark theme', () {
    test('uses pure black and layered dark surfaces', () {
      final theme = AppTheme.dark();
      final scheme = theme.colorScheme;

      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.surface, const Color(0xFF000000));
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(scheme.surfaceContainerLowest, const Color(0xFF000000));
      expect(scheme.surfaceContainerLow, const Color(0xFF0A0A0A));
      expect(scheme.surfaceContainer, const Color(0xFF101010));
      expect(scheme.surfaceContainerHigh, const Color(0xFF161616));
      expect(scheme.surfaceContainerHighest, const Color(0xFF1D1D1D));
      expect(scheme.outlineVariant, const Color(0xFF2A2A2A));
      expect(AmoledColors.surface, const Color(0xFF000000));
    });

    test('keeps a cyan accent direction', () {
      final scheme = AppTheme.dark().colorScheme;

      expect(scheme.primary.g, greaterThan(scheme.primary.r));
      expect(scheme.primary.b, greaterThan(scheme.primary.r));
      expect(scheme.onSurface, isNot(equals(scheme.surface)));
    });

    test('registers the dark warning colors extension', () {
      final warning = AppTheme.dark().extension<AppWarningColors>();

      expect(warning, isNotNull);
      expect(warning!.warning, AppWarningColors.dark.warning);
      expect(warning.warningContainer, AppWarningColors.dark.warningContainer);
    });
  });

  group('Porcelain light theme', () {
    test('uses warm porcelain surfaces', () {
      final theme = AppTheme.light();
      final scheme = theme.colorScheme;

      expect(theme.useMaterial3, isTrue);
      expect(scheme.brightness, Brightness.light);
      expect(scheme.surface, const Color(0xFFF7F5F0));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F5F0));
      expect(scheme.surfaceContainerLowest, const Color(0xFFFFFFFF));
      expect(scheme.surfaceContainerLow, const Color(0xFFF2EFE9));
      expect(scheme.surfaceContainer, const Color(0xFFECE8E1));
      expect(scheme.surfaceContainerHigh, const Color(0xFFE6E1D9));
      expect(scheme.surfaceContainerHighest, const Color(0xFFE0DAD1));
      expect(PorcelainColors.surface, const Color(0xFFF7F5F0));
    });

    test('keeps a cyan accent direction and readable contrast', () {
      final scheme = AppTheme.light().colorScheme;

      expect(scheme.primary.g, greaterThan(scheme.primary.r));
      expect(scheme.primary.b, greaterThan(scheme.primary.r));
      expect(scheme.onSurface, isNot(equals(scheme.surface)));
    });

    test('registers the light warning colors extension', () {
      final warning = AppTheme.light().extension<AppWarningColors>();

      expect(warning, isNotNull);
      expect(warning!.warning, AppWarningColors.light.warning);
      expect(warning.warningContainer, AppWarningColors.light.warningContainer);
    });
  });

  test('AppWarningColors can be copied and interpolated', () {
    final copied = AppWarningColors.light.copyWith(
      warning: const Color(0xFF123456),
    );
    final lerped = AppWarningColors.light.lerp(AppWarningColors.dark, 0.5);

    expect(copied.warning, const Color(0xFF123456));
    expect(copied.onWarning, AppWarningColors.light.onWarning);
    expect(lerped.warning, isNot(AppWarningColors.light.warning));
    expect(lerped.warning, isNot(AppWarningColors.dark.warning));
    expect(AppWarningColors.light.lerp(null, 0.5), AppWarningColors.light);
  });

  test(
    'theme mode controller defaults to system and persists updates',
    () async {
      final db = createTestDatabase();
      addTearDown(db.close);
      final container = ProviderContainer(
        overrides: testDatabaseOverrides(database: db),
      );
      addTearDown(container.dispose);

      await container.read(appBootstrapProvider.future);
      expect(container.read(themeModeControllerProvider), ThemeMode.system);

      await container
          .read(themeModeControllerProvider.notifier)
          .setThemeMode(ThemeMode.dark);
      expect(container.read(themeModeControllerProvider), ThemeMode.dark);
      expect(await SettingsRepository(db).getThemeMode(), ThemeMode.dark);

      await container
          .read(themeModeControllerProvider.notifier)
          .setThemeMode(ThemeMode.light);
      expect(container.read(themeModeControllerProvider), ThemeMode.light);
      expect(await SettingsRepository(db).getThemeMode(), ThemeMode.light);
    },
  );

  test('theme mode controller loads the persisted theme on startup', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    await SettingsRepository(db).setThemeMode(ThemeMode.dark);

    final container = ProviderContainer(
      overrides: testDatabaseOverrides(database: db),
    );
    addTearDown(container.dispose);

    await container.read(appBootstrapProvider.future);
    expect(container.read(themeModeControllerProvider), ThemeMode.dark);
  });
}

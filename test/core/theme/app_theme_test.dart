import 'package:anime_library/core/bootstrap/app_bootstrap.dart';
import 'package:anime_library/core/theme/amoled.dart';
import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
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

  group('palette seeds keep fixed surface tokens', () {
    for (final palette in AppPalette.values) {
      final variant = palette == AppPalette.white
          ? DynamicSchemeVariant.monochrome
          : DynamicSchemeVariant.tonalSpot;

      test('${palette.id} light palette keeps Porcelain surfaces', () {
        final theme = AppTheme.light(seedColor: palette.seed);
        final scheme = theme.colorScheme;
        final expected = ColorScheme.fromSeed(
          seedColor: palette.seed,
          brightness: Brightness.light,
          dynamicSchemeVariant: variant,
        );

        expect(scheme.primary, expected.primary);
        expect(scheme.brightness, Brightness.light);
        expect(scheme.surface, const Color(0xFFF7F5F0));
        expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F5F0));
        expect(scheme.surfaceContainerLowest, const Color(0xFFFFFFFF));
        expect(scheme.surfaceContainerLow, const Color(0xFFF2EFE9));
        expect(scheme.surfaceContainer, const Color(0xFFECE8E1));
        expect(scheme.surfaceContainerHigh, const Color(0xFFE6E1D9));
        expect(scheme.surfaceContainerHighest, const Color(0xFFE0DAD1));
      });

      test('${palette.id} dark palette keeps AMOLED surfaces', () {
        final theme = AppTheme.dark(seedColor: palette.seed);
        final scheme = theme.colorScheme;
        final expected = ColorScheme.fromSeed(
          seedColor: palette.seed,
          brightness: Brightness.dark,
          dynamicSchemeVariant: variant,
        );

        expect(scheme.primary, expected.primary);
        expect(scheme.brightness, Brightness.dark);
        expect(scheme.surface, const Color(0xFF000000));
        expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
        expect(scheme.surfaceContainerLowest, const Color(0xFF000000));
        expect(scheme.surfaceContainerLow, const Color(0xFF0A0A0A));
        expect(scheme.surfaceContainer, const Color(0xFF101010));
        expect(scheme.surfaceContainerHigh, const Color(0xFF161616));
        expect(scheme.surfaceContainerHighest, const Color(0xFF1D1D1D));
        expect(scheme.outlineVariant, const Color(0xFF2A2A2A));
      });
    }
  });

  group('White palette uses the explicit neutral scheme', () {
    test('dark uses a pure white accent on AMOLED surfaces', () {
      final theme = AppTheme.dark(seedColor: AppPalette.white.seed);
      final scheme = theme.colorScheme;
      final legacy = ColorScheme.fromSeed(
        seedColor: AppPalette.white.seed,
        brightness: Brightness.dark,
      );

      expect(scheme.primary, const Color(0xFFFFFFFF));
      expect(scheme.primary, isNot(legacy.primary));
      expect(
        scheme.primary,
        isNot(AppTheme.dark().colorScheme.primary),
      );
      expect(scheme.onPrimary, isNot(scheme.primary));
      for (final color in [
        scheme.primary,
        scheme.secondary,
        scheme.tertiary,
        scheme.primaryContainer,
        scheme.secondaryContainer,
      ]) {
        expect(color.r, color.g);
        expect(color.g, color.b);
      }
      expect(scheme.surface, const Color(0xFF000000));
      expect(scheme.surfaceContainerHighest, const Color(0xFF1D1D1D));
      expect(scheme.outlineVariant, const Color(0xFF2A2A2A));
    });

    test('light uses neutral tones instead of the cyan-like fallback', () {
      final theme = AppTheme.light(seedColor: AppPalette.white.seed);
      final scheme = theme.colorScheme;
      final legacy = ColorScheme.fromSeed(
        seedColor: AppPalette.white.seed,
        brightness: Brightness.light,
      );

      expect(scheme.primary, const Color(0xFF000000));
      expect(scheme.primary, isNot(legacy.primary));
      expect(scheme.primary, isNot(AppTheme.light().colorScheme.primary));
      expect(scheme.onPrimary, isNot(scheme.primary));
      for (final color in [
        scheme.primary,
        scheme.secondary,
        scheme.tertiary,
        scheme.primaryContainer,
        scheme.secondaryContainer,
      ]) {
        expect(color.r, color.g);
        expect(color.g, color.b);
      }
      expect(scheme.surface, const Color(0xFFF7F5F0));
      expect(theme.scaffoldBackgroundColor, const Color(0xFFF7F5F0));
      expect(scheme.surfaceContainerHighest, const Color(0xFFE0DAD1));
    });
  });

  group('font theme', () {
    test('system default leaves typography unchanged without fallback', () {
      expect(AppFont.system.family, isNull);
      expect(AppFont.system.fontFamilyFallback, isNull);

      final baselineLight = AppTheme.light();
      final systemLight = AppTheme.light(
        fontFamily: AppFont.system.family,
        fontFamilyFallback: AppFont.system.fontFamilyFallback,
      );
      expect(
        systemLight.textTheme.bodyMedium?.fontFamily,
        baselineLight.textTheme.bodyMedium?.fontFamily,
      );
      expect(systemLight.textTheme.bodyMedium?.fontFamilyFallback, isNull);

      final baselineDark = AppTheme.dark();
      final systemDark = AppTheme.dark(
        fontFamily: AppFont.system.family,
        fontFamilyFallback: AppFont.system.fontFamilyFallback,
      );
      expect(
        systemDark.textTheme.bodyMedium?.fontFamily,
        baselineDark.textTheme.bodyMedium?.fontFamily,
      );
      expect(systemDark.textTheme.bodyMedium?.fontFamilyFallback, isNull);
    });

    for (final font in AppFont.values.where((font) => font.isBundled)) {
      test('${font.id} applies family and fallback to light and dark', () {
        for (final theme in [
          AppTheme.light(
            fontFamily: font.family,
            fontFamilyFallback: font.fontFamilyFallback,
          ),
          AppTheme.dark(
            fontFamily: font.family,
            fontFamilyFallback: font.fontFamilyFallback,
          ),
        ]) {
          expect(theme.textTheme.bodyMedium?.fontFamily, font.family);
          expect(theme.textTheme.bodyMedium?.fontFamilyFallback, [
            'Segoe UI',
            'Arial',
          ]);
        }
      });
    }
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

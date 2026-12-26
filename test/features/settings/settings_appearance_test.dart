import 'package:anime_library/core/bootstrap/app_bootstrap.dart';
import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/core/theme/windows_accent_color.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/controlled_settings_repository.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

class _FakeAccentColorService implements AccentColorService {
  _FakeAccentColorService(this.color);

  final Color? color;

  @override
  Color? currentAccentColor() => color;
}

Future<void> _setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _openSettings(WidgetTester tester) async {
  await tester.tap(
    find.descendant(
      of: find.byType(NavigationRail),
      matching: find.text('More'),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('more-row-settings')));
  await tester.pumpAndSettle();
  expect(find.byType(SettingsPage), findsOneWidget);
}

Future<void> _chooseOption(
  WidgetTester tester,
  String dropdownKey,
  String optionLabel,
) async {
  final dropdown = find.byKey(Key(dropdownKey));
  await tester.ensureVisible(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  final option = find.text(optionLabel).last;
  await tester.ensureVisible(option);
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pumpAndSettle();
}

T? _dropdownValue<T>(WidgetTester tester, String dropdownKey) {
  final dropdown = find.descendant(
    of: find.byKey(Key(dropdownKey)),
    matching: find.byType(DropdownButton<T>),
  );
  return tester.widget<DropdownButton<T>>(dropdown).value;
}

bool _dropdownEnabled<T>(WidgetTester tester, String dropdownKey) {
  final dropdown = find.descendant(
    of: find.byKey(Key(dropdownKey)),
    matching: find.byType(DropdownButton<T>),
  );
  return tester.widget<DropdownButton<T>>(dropdown).onChanged != null;
}

List<DropdownMenuItem<T>> _dropdownItems<T>(
  WidgetTester tester,
  String dropdownKey,
) {
  final dropdown = find.descendant(
    of: find.byKey(Key(dropdownKey)),
    matching: find.byType(DropdownButton<T>),
  );
  return tester.widget<DropdownButton<T>>(dropdown).items!;
}

MaterialApp _materialApp(WidgetTester tester) {
  return tester.widget<MaterialApp>(find.byType(MaterialApp));
}

Color _schemePrimary(Color seed, Brightness brightness) {
  return brightness == Brightness.light
      ? AppTheme.light(seedColor: seed).colorScheme.primary
      : AppTheme.dark(seedColor: seed).colorScheme.primary;
}

void _expectThemePrimary(
  WidgetTester tester, {
  required AppPalette light,
  required AppPalette dark,
}) {
  final app = _materialApp(tester);
  expect(
    app.theme!.colorScheme.primary,
    _schemePrimary(light.seed, Brightness.light),
  );
  expect(
    app.darkTheme!.colorScheme.primary,
    _schemePrimary(dark.seed, Brightness.dark),
  );
}

void _expectStoredFont(WidgetTester tester, AppFont font) {
  final app = _materialApp(tester);
  if (font == AppFont.system) {
    final baseline = AppTheme.light().textTheme.bodyMedium?.fontFamily;
    expect(app.theme?.textTheme.bodyMedium?.fontFamily, baseline);
    expect(app.theme?.textTheme.bodyMedium?.fontFamilyFallback, isNull);
    expect(app.darkTheme?.textTheme.bodyMedium?.fontFamily, baseline);
    expect(app.darkTheme?.textTheme.bodyMedium?.fontFamilyFallback, isNull);
    return;
  }
  for (final theme in [app.theme, app.darkTheme]) {
    expect(theme?.textTheme.bodyMedium?.fontFamily, font.family);
    expect(theme?.textTheme.bodyMedium?.fontFamilyFallback, [
      'Segoe UI',
      'Arial',
    ]);
  }
}

TextStyle? _previewStyle(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const Key('setting-font-preview')))
      .style;
}

void main() {
  testWidgets('dark and light palettes persist independently and theme the app', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await pumpTestApp(tester, database: db);
    await _openSettings(tester);

    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-palette-helper')))
          .data,
      'Choose separate accent palettes for the dark and light themes.',
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.defaultPalette,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.defaultPalette,
    );
    expect(_dropdownEnabled<AppPalette>(tester, 'setting-dark-palette'), isTrue);
    expect(
      _dropdownEnabled<AppPalette>(tester, 'setting-light-palette'),
      isTrue,
    );
    _expectThemePrimary(
      tester,
      light: AppPalette.defaultPalette,
      dark: AppPalette.defaultPalette,
    );

    await _chooseOption(tester, 'setting-dark-palette', 'Orange');
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.orange,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.defaultPalette,
    );
    expect(await repository.getDarkPalette(), AppPalette.orange);
    expect(await repository.getLightPalette(), AppPalette.defaultPalette);
    expect(await repository.getString(SettingKeys.darkPalette), 'orange');
    expect(await repository.getString(SettingKeys.lightPalette), isNull);
    _expectThemePrimary(
      tester,
      light: AppPalette.defaultPalette,
      dark: AppPalette.orange,
    );

    await _chooseOption(tester, 'setting-light-palette', 'Rose');
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.rose,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.orange,
    );
    expect(await repository.getDarkPalette(), AppPalette.orange);
    expect(await repository.getLightPalette(), AppPalette.rose);
    final keys = (await db.select(db.settingTable).get())
        .map((row) => row.key)
        .toSet();
    expect(keys, {SettingKeys.darkPalette, SettingKeys.lightPalette});
    _expectThemePrimary(
      tester,
      light: AppPalette.rose,
      dark: AppPalette.orange,
    );

    // Switching the active theme applies the matching selected palette.
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(_materialApp(tester).themeMode, ThemeMode.dark);
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
      _schemePrimary(AppPalette.orange.seed, Brightness.dark),
    );

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(_materialApp(tester).themeMode, ThemeMode.light);
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
      _schemePrimary(AppPalette.rose.seed, Brightness.light),
    );

    // Selections survive a restart.
    await tester.pumpWidget(const SizedBox());
    await pumpTestApp(tester, database: db);
    _expectThemePrimary(
      tester,
      light: AppPalette.rose,
      dark: AppPalette.orange,
    );
    expect(_materialApp(tester).themeMode, ThemeMode.light);
    await _openSettings(tester);
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.orange,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.rose,
    );
  });

  testWidgets(
    'White palette applies in both modes and persists through switches and restarts',
    (tester) async {
      await _setLargeView(tester);
      final db = createTestDatabase();
      final repository = SettingsRepository(db);
      await pumpTestApp(tester, database: db);
      await _openSettings(tester);

      final defaultDark = AppTheme.dark().colorScheme.primary;
      final defaultLight = AppTheme.light().colorScheme.primary;
      final whiteDark = AppTheme.dark(
        seedColor: AppPalette.white.seed,
      ).colorScheme.primary;
      final whiteLight = AppTheme.light(
        seedColor: AppPalette.white.seed,
      ).colorScheme.primary;
      expect(whiteDark, const Color(0xFFFFFFFF));
      expect(whiteLight, isNot(defaultLight));

      // Select White for Dark only: the Light selection stays independent.
      await _chooseOption(tester, 'setting-dark-palette', 'White');
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
        AppPalette.white,
      );
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
        AppPalette.defaultPalette,
      );
      expect(await repository.getDarkPalette(), AppPalette.white);
      expect(await repository.getLightPalette(), AppPalette.defaultPalette);
      expect(await repository.getString(SettingKeys.darkPalette), 'white');
      expect(await repository.getString(SettingKeys.lightPalette), isNull);
      expect(
        (await db.select(db.settingTable).get())
            .map((row) => row.key)
            .toSet(),
        {SettingKeys.darkPalette},
      );
      _expectThemePrimary(
        tester,
        light: AppPalette.defaultPalette,
        dark: AppPalette.white,
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        const Color(0xFFFFFFFF),
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        isNot(defaultDark),
      );
      expect(_materialApp(tester).theme!.colorScheme.primary, defaultLight);

      // Switching to Dark keeps the White accent instead of Default.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(_materialApp(tester).themeMode, ThemeMode.dark);
      final activeDark = Theme.of(
        tester.element(find.byType(SettingsPage)),
      ).colorScheme;
      expect(activeDark.primary, const Color(0xFFFFFFFF));
      expect(activeDark.primary, isNot(defaultDark));

      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
        defaultLight,
      );

      // Select White for Light too: dark stays White and both persist.
      await _chooseOption(tester, 'setting-light-palette', 'White');
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
        AppPalette.white,
      );
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
        AppPalette.white,
      );
      expect(await repository.getDarkPalette(), AppPalette.white);
      expect(await repository.getLightPalette(), AppPalette.white);
      expect(await repository.getString(SettingKeys.darkPalette), 'white');
      expect(await repository.getString(SettingKeys.lightPalette), 'white');
      expect(_materialApp(tester).theme!.colorScheme.primary, whiteLight);
      expect(
        _materialApp(tester).theme!.colorScheme.primary,
        isNot(defaultLight),
      );
      final activeLight = Theme.of(
        tester.element(find.byType(SettingsPage)),
      ).colorScheme;
      expect(activeLight.primary, whiteLight);
      expect(activeLight.primary, isNot(defaultLight));
      expect(activeLight.primary.r, activeLight.primary.g);
      expect(activeLight.primary.g, activeLight.primary.b);

      // Switching back and forth never replaces White with Default.
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
        const Color(0xFFFFFFFF),
      );
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
        whiteLight,
      );

      // Restart: White selections load before first paint and stay active.
      await tester.pumpWidget(const SizedBox());
      await pumpTestApp(tester, database: db);
      _expectThemePrimary(
        tester,
        light: AppPalette.white,
        dark: AppPalette.white,
      );
      expect(_materialApp(tester).themeMode, ThemeMode.light);
      expect(_materialApp(tester).theme!.colorScheme.primary, whiteLight);
      expect(
        _materialApp(tester).theme!.colorScheme.primary,
        isNot(defaultLight),
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        const Color(0xFFFFFFFF),
      );
      await _openSettings(tester);
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
        AppPalette.white,
      );
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
        AppPalette.white,
      );
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
        const Color(0xFFFFFFFF),
      );
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
        whiteLight,
      );
    },
  );

  testWidgets('bootstrap loads persisted palettes and font before first paint', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await repository.setDarkPalette(AppPalette.purple);
    await repository.setLightPalette(AppPalette.orange);
    await repository.setAppFont(AppFont.inter);

    await pumpTestApp(tester, database: db);
    _expectThemePrimary(
      tester,
      light: AppPalette.orange,
      dark: AppPalette.purple,
    );
    _expectStoredFont(tester, AppFont.inter);

    await _openSettings(tester);
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.purple,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.orange,
    );
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.inter,
    );
    final preview = _previewStyle(tester);
    expect(preview?.fontFamily, 'Inter');
    expect(preview?.fontFamilyFallback, ['Segoe UI', 'Arial']);
  });

  testWidgets('explicit bootstrap appearance values theme the shell', (
    tester,
  ) async {
    await _setLargeView(tester);
    final bootstrap = AppBootstrap(
      storagePaths: testStoragePaths(),
      initialThemeMode: ThemeMode.light,
      initialLibrarySort: LibrarySortOption.titleAsc,
      initialLightPalette: AppPalette.green,
      initialDarkPalette: AppPalette.rose,
      initialFont: AppFont.ibmPlexSans,
    );
    await pumpTestApp(
      tester,
      overrides: [appBootstrapProvider.overrideWith((ref) async => bootstrap)],
    );

    _expectThemePrimary(
      tester,
      light: AppPalette.green,
      dark: AppPalette.rose,
    );
    _expectStoredFont(tester, AppFont.ibmPlexSans);
  });

  test('bootstrap preloads persisted appearance preferences', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    await repository.setLightPalette(AppPalette.orange);
    await repository.setDarkPalette(AppPalette.purple);
    await repository.setAppFont(AppFont.notoSans);

    final container = ProviderContainer(
      overrides: testDatabaseOverrides(database: db),
    );
    addTearDown(container.dispose);
    final bootstrap = await container.read(appBootstrapProvider.future);
    expect(bootstrap.initialLightPalette, AppPalette.orange);
    expect(bootstrap.initialDarkPalette, AppPalette.purple);
    expect(bootstrap.initialFont, AppFont.notoSans);
  });

  testWidgets('Windows accent color takes precedence without losing palettes', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await repository.setDarkPalette(AppPalette.rose);
    await repository.setLightPalette(AppPalette.blue);
    const accent = Color(0xFFFF0000);

    await pumpTestApp(
      tester,
      database: db,
      overrides: [
        accentColorServiceProvider.overrideWithValue(
          _FakeAccentColorService(accent),
        ),
      ],
    );
    await _openSettings(tester);

    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.rose,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.blue,
    );
    _expectThemePrimary(
      tester,
      light: AppPalette.blue,
      dark: AppPalette.rose,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-palette-helper')))
          .data,
      'Choose separate accent palettes for the dark and light themes.',
    );

    final accentSwitch = find.byKey(const Key('setting-accent-color'));
    await tester.ensureVisible(accentSwitch);
    await tester.pumpAndSettle();
    await tester.tap(accentSwitch);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-palette-helper')))
          .data,
      'Windows accent color overrides palette selections while enabled.',
    );
    expect(
      _dropdownEnabled<AppPalette>(tester, 'setting-dark-palette'),
      isFalse,
    );
    expect(
      _dropdownEnabled<AppPalette>(tester, 'setting-light-palette'),
      isFalse,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.rose,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.blue,
    );
    expect(
      _materialApp(tester).theme!.colorScheme.primary,
      _schemePrimary(accent, Brightness.light),
    );
    expect(
      _materialApp(tester).darkTheme!.colorScheme.primary,
      _schemePrimary(accent, Brightness.dark),
    );
    expect(await repository.getDarkPalette(), AppPalette.rose);
    expect(await repository.getLightPalette(), AppPalette.blue);

    // Disabling the accent restores the stored palette selections.
    await tester.ensureVisible(accentSwitch);
    await tester.pumpAndSettle();
    await tester.tap(accentSwitch);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-palette-helper')))
          .data,
      'Choose separate accent palettes for the dark and light themes.',
    );
    expect(_dropdownEnabled<AppPalette>(tester, 'setting-dark-palette'), isTrue);
    expect(
      _dropdownEnabled<AppPalette>(tester, 'setting-light-palette'),
      isTrue,
    );
    _expectThemePrimary(
      tester,
      light: AppPalette.blue,
      dark: AppPalette.rose,
    );
    expect(await repository.getDarkPalette(), AppPalette.rose);
    expect(await repository.getLightPalette(), AppPalette.blue);
  });

  testWidgets(
    'Windows accent color overrides the White palette and restores it when disabled',
    (tester) async {
      await _setLargeView(tester);
      final db = createTestDatabase();
      final repository = SettingsRepository(db);
      await repository.setDarkPalette(AppPalette.white);
      await repository.setLightPalette(AppPalette.white);
      const accent = Color(0xFFFF0000);

      await pumpTestApp(
        tester,
        database: db,
        overrides: [
          accentColorServiceProvider.overrideWithValue(
            _FakeAccentColorService(accent),
          ),
        ],
      );
      await _openSettings(tester);
      _expectThemePrimary(
        tester,
        light: AppPalette.white,
        dark: AppPalette.white,
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        const Color(0xFFFFFFFF),
      );

      final accentSwitch = find.byKey(const Key('setting-accent-color'));
      await tester.ensureVisible(accentSwitch);
      await tester.pumpAndSettle();
      await tester.tap(accentSwitch);
      await tester.pumpAndSettle();

      expect(
        _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
        AppPalette.white,
      );
      expect(
        _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
        AppPalette.white,
      );
      expect(
        _dropdownEnabled<AppPalette>(tester, 'setting-dark-palette'),
        isFalse,
      );
      expect(
        _dropdownEnabled<AppPalette>(tester, 'setting-light-palette'),
        isFalse,
      );
      expect(
        _materialApp(tester).theme!.colorScheme.primary,
        _schemePrimary(accent, Brightness.light),
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        _schemePrimary(accent, Brightness.dark),
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        isNot(const Color(0xFFFFFFFF)),
      );
      expect(await repository.getDarkPalette(), AppPalette.white);
      expect(await repository.getLightPalette(), AppPalette.white);

      await tester.ensureVisible(accentSwitch);
      await tester.pumpAndSettle();
      await tester.tap(accentSwitch);
      await tester.pumpAndSettle();

      _expectThemePrimary(
        tester,
        light: AppPalette.white,
        dark: AppPalette.white,
      );
      expect(
        _materialApp(tester).darkTheme!.colorScheme.primary,
        const Color(0xFFFFFFFF),
      );
      expect(await repository.getDarkPalette(), AppPalette.white);
      expect(await repository.getLightPalette(), AppPalette.white);
    },
  );

  testWidgets('unavailable Windows accent leaves palette selections active', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await repository.setDarkPalette(AppPalette.green);
    await repository.setLightPalette(AppPalette.yellow);

    await pumpTestApp(
      tester,
      database: db,
      overrides: [
        accentColorServiceProvider.overrideWithValue(
          _FakeAccentColorService(null),
        ),
      ],
    );
    await _openSettings(tester);

    final accentSwitch = find.byKey(const Key('setting-accent-color'));
    await tester.ensureVisible(accentSwitch);
    await tester.pumpAndSettle();
    await tester.tap(accentSwitch);
    await tester.pumpAndSettle();

    expect(await repository.getUseWindowsAccent(), isTrue);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-palette-helper')))
          .data,
      'Choose separate accent palettes for the dark and light themes.',
    );
    expect(_dropdownEnabled<AppPalette>(tester, 'setting-dark-palette'), isTrue);
    expect(
      _dropdownEnabled<AppPalette>(tester, 'setting-light-palette'),
      isTrue,
    );
    _expectThemePrimary(
      tester,
      light: AppPalette.yellow,
      dark: AppPalette.green,
    );
    expect(await repository.getDarkPalette(), AppPalette.green);
    expect(await repository.getLightPalette(), AppPalette.yellow);
  });

  testWidgets('font selector lists fonts and applies family with fallback', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await pumpTestApp(tester, database: db);
    await _openSettings(tester);

    final items = _dropdownItems<AppFont>(tester, 'setting-font-family');
    expect(
      items
          .map((item) => (item.child as Text).data)
          .toList(),
      [
        'System default',
        'JetBrains Mono',
        'Inter',
        'IBM Plex Sans',
        'Atkinson Hyperlegible',
        'Noto Sans',
      ],
    );
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.system,
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('setting-font-preview'))).data,
      'The quick brown fox jumps over the lazy dog. 0123456789',
    );
    expect(_previewStyle(tester)?.fontFamily, isNull);
    expect(_previewStyle(tester)?.fontFamilyFallback, isNull);
    _expectStoredFont(tester, AppFont.system);

    await _chooseOption(tester, 'setting-font-family', 'Inter');
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.inter,
    );
    expect(_previewStyle(tester)?.fontFamily, 'Inter');
    expect(_previewStyle(tester)?.fontFamilyFallback, ['Segoe UI', 'Arial']);
    _expectStoredFont(tester, AppFont.inter);
    expect(await repository.getAppFont(), AppFont.inter);
    expect(await repository.getString(SettingKeys.appFont), 'inter');
    expect(await repository.getString(SettingKeys.darkPalette), isNull);
    expect(await repository.getString(SettingKeys.lightPalette), isNull);

    await _chooseOption(
      tester,
      'setting-font-family',
      'Atkinson Hyperlegible',
    );
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.atkinsonHyperlegible,
    );
    expect(_previewStyle(tester)?.fontFamily, 'Atkinson Hyperlegible');
    _expectStoredFont(tester, AppFont.atkinsonHyperlegible);
    expect(await repository.getAppFont(), AppFont.atkinsonHyperlegible);

    await _chooseOption(tester, 'setting-font-family', 'System default');
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.system,
    );
    expect(_previewStyle(tester)?.fontFamily, isNull);
    expect(_previewStyle(tester)?.fontFamilyFallback, isNull);
    _expectStoredFont(tester, AppFont.system);
    expect(await repository.getAppFont(), AppFont.system);
    expect(await repository.getString(SettingKeys.appFont), 'system');

    // The selected font survives a restart.
    await _chooseOption(tester, 'setting-font-family', 'Noto Sans');
    await tester.pumpWidget(const SizedBox());
    await pumpTestApp(tester, database: db);
    _expectStoredFont(tester, AppFont.notoSans);
    await _openSettings(tester);
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.notoSans,
    );
    expect(_previewStyle(tester)?.fontFamily, 'Noto Sans');
  });

  testWidgets('invalid stored appearance values fall back to defaults', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    await repository.setString(SettingKeys.darkPalette, 'unknown');
    await repository.setString(SettingKeys.lightPalette, '');
    await repository.setString(SettingKeys.appFont, 'missing-font');

    await pumpTestApp(tester, database: db);
    _expectThemePrimary(
      tester,
      light: AppPalette.defaultPalette,
      dark: AppPalette.defaultPalette,
    );
    _expectStoredFont(tester, AppFont.system);
    await _openSettings(tester);
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.defaultPalette,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.defaultPalette,
    );
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.system,
    );
    expect(_previewStyle(tester)?.fontFamily, isNull);
  });

  testWidgets('failed appearance writes revert only their own key', (
    tester,
  ) async {
    await _setLargeView(tester);
    final db = createTestDatabase();
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    await pumpTestApp(
      tester,
      database: db,
      overrides: [settingsRepositoryProvider.overrideWithValue(controlled)],
    );
    await _openSettings(tester);

    // Establish a confirmed palette selection first.
    await _chooseOption(tester, 'setting-dark-palette', 'Purple');
    expect(await repository.getDarkPalette(), AppPalette.purple);

    // Fail a newer dark palette selection while the light palette saves.
    final darkGate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.darkPalette, darkGate);
    await _chooseOption(tester, 'setting-dark-palette', 'Red');
    await darkGate.started.future;
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.red,
    );

    await _chooseOption(tester, 'setting-light-palette', 'Orange');
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.orange,
    );
    expect(await repository.getDarkPalette(), AppPalette.purple);

    darkGate.release();
    await tester.pumpAndSettle();

    expect(find.text('Simulated write failure.'), findsOneWidget);
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-dark-palette'),
      AppPalette.purple,
    );
    expect(
      _dropdownValue<AppPalette>(tester, 'setting-light-palette'),
      AppPalette.orange,
    );
    expect(await repository.getDarkPalette(), AppPalette.purple);
    expect(await repository.getLightPalette(), AppPalette.orange);
    _expectThemePrimary(
      tester,
      light: AppPalette.orange,
      dark: AppPalette.purple,
    );

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    // A failed font write reverts the font without touching palettes.
    final fontGate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.appFont, fontGate);
    await _chooseOption(tester, 'setting-font-family', 'Inter');
    await fontGate.started.future;
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.inter,
    );

    fontGate.release();
    await tester.pumpAndSettle();

    expect(find.text('Simulated write failure.'), findsOneWidget);
    expect(
      _dropdownValue<AppFont>(tester, 'setting-font-family'),
      AppFont.system,
    );
    expect(_previewStyle(tester)?.fontFamily, isNull);
    expect(await repository.getString(SettingKeys.appFont), isNull);
    expect(await repository.getDarkPalette(), AppPalette.purple);
    expect(await repository.getLightPalette(), AppPalette.orange);
    _expectThemePrimary(
      tester,
      light: AppPalette.orange,
      dark: AppPalette.purple,
    );
  });
}

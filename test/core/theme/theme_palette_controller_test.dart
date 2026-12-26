import 'dart:async';

import 'package:anime_library/core/bootstrap/app_bootstrap.dart';
import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/core/theme/theme_palette_controller.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show ThemeMode;

import '../../helpers/controlled_settings_repository.dart';
import '../../helpers/test_database.dart';

AppBootstrap _bootstrap({
  AppPalette light = AppPalette.defaultPalette,
  AppPalette dark = AppPalette.defaultPalette,
}) {
  return AppBootstrap(
    storagePaths: testStoragePaths(),
    initialThemeMode: ThemeMode.system,
    initialLibrarySort: LibrarySortOption.titleAsc,
    initialLightPalette: light,
    initialDarkPalette: dark,
  );
}

ProviderContainer _containerWith({
  required AppDatabase db,
  required ControlledSettingsRepository repository,
  List<Override> extraOverrides = const [],
}) {
  final container = ProviderContainer(
    overrides: [
      ...testDatabaseOverrides(database: db),
      settingsRepositoryProvider.overrideWithValue(repository),
      ...extraOverrides,
    ],
  );
  addTearDown(container.dispose);
  final subscription = container.listen(
    themePaletteControllerProvider,
    (_, _) {},
    fireImmediately: true,
  );
  addTearDown(subscription.close);
  return container;
}

void main() {
  test('loads persisted palettes from bootstrap and writes each key independently', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    await repository.setLightPalette(AppPalette.orange);
    await repository.setDarkPalette(AppPalette.purple);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);

    final bootstrap = await container.read(appBootstrapProvider.future);
    expect(bootstrap.initialLightPalette, AppPalette.orange);
    expect(bootstrap.initialDarkPalette, AppPalette.purple);
    expect(bootstrap.initialFont, AppFont.system);
    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.orange,
        dark: AppPalette.purple,
      ),
    );

    final notifier = container.read(themePaletteControllerProvider.notifier);
    await notifier.setLightPalette(AppPalette.rose);
    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.rose,
        dark: AppPalette.purple,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.rose);
    expect(await repository.getDarkPalette(), AppPalette.purple);
    expect(controlled.writeOrder, [SettingKeys.lightPalette]);

    await notifier.setDarkPalette(AppPalette.green);
    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.rose,
        dark: AppPalette.green,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.rose);
    expect(await repository.getDarkPalette(), AppPalette.green);
    expect(controlled.writeOrder, [
      SettingKeys.lightPalette,
      SettingKeys.darkPalette,
    ]);

    // Selecting the current value is a no-op and writes nothing else.
    await notifier.setLightPalette(AppPalette.rose);
    expect(controlled.writes, hasLength(2));
  });

  test('latest write failure reverts only that palette to the last confirmed value', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    await repository.setLightPalette(AppPalette.blue);
    await repository.setDarkPalette(AppPalette.purple);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final gate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.lightPalette, gate);
    final notifier = container.read(themePaletteControllerProvider.notifier);
    final future = notifier.setLightPalette(AppPalette.red);

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.red,
        dark: AppPalette.purple,
      ),
    );
    await gate.started.future;
    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.blue,
        dark: AppPalette.purple,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.blue);
    expect(await repository.getDarkPalette(), AppPalette.purple);
    expect(controlled.writeOrder, [SettingKeys.lightPalette]);
  });

  test('latest failure after an earlier success reverts to the confirmed success', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(themePaletteControllerProvider.notifier);
    await notifier.setDarkPalette(AppPalette.green);
    expect(await repository.getDarkPalette(), AppPalette.green);

    final gate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.darkPalette, gate);
    final future = notifier.setDarkPalette(AppPalette.red);
    expect(container.read(themePaletteControllerProvider).dark, AppPalette.red);
    await gate.started.future;
    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(container.read(themePaletteControllerProvider).dark, AppPalette.green);
    expect(await repository.getDarkPalette(), AppPalette.green);
  });

  test('stale failed write never reverts a newer palette selection', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(themePaletteControllerProvider.notifier);
    final staleGate = ControlledWrite(shouldFail: true);
    final latestGate = ControlledWrite();
    controlled
      ..gateNext(SettingKeys.lightPalette, staleGate)
      ..gateNext(SettingKeys.lightPalette, latestGate);

    final stale = notifier.setLightPalette(AppPalette.purple);
    await staleGate.started.future;
    final latest = notifier.setLightPalette(AppPalette.orange);
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.orange,
    );

    staleGate.release();
    // The stale failure is swallowed; the newer selection remains displayed.
    await stale;
    await pumpEventQueue();
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.orange,
    );

    await latestGate.started.future;
    latestGate.release();
    await latest;
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.orange,
    );
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(controlled.writeOrder, [
      SettingKeys.lightPalette,
      SettingKeys.lightPalette,
    ]);
  });

  test('slow or failing write on one palette does not block or alter the other', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(themePaletteControllerProvider.notifier);
    final darkGate = ControlledWrite();
    controlled.gateNext(SettingKeys.darkPalette, darkGate);
    final darkFuture = notifier.setDarkPalette(AppPalette.green);
    await darkGate.started.future;

    // The light write completes while the dark write is still pending.
    await notifier.setLightPalette(AppPalette.orange);
    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.orange,
        dark: AppPalette.green,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(await repository.getString(SettingKeys.darkPalette), isNull);

    darkGate.release();
    await darkFuture;
    expect(await repository.getDarkPalette(), AppPalette.green);

    // A failing light write leaves the confirmed dark selection untouched.
    final failingLight = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.lightPalette, failingLight);
    final failingFuture = notifier.setLightPalette(AppPalette.red);
    await failingLight.started.future;
    final expectation = expectLater(
      failingFuture,
      throwsA(isA<PersistenceException>()),
    );
    failingLight.release();
    await expectation;

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.orange,
        dark: AppPalette.green,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(await repository.getDarkPalette(), AppPalette.green);
  });

  test('rapid alternating changes finish on the latest values independently', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(themePaletteControllerProvider.notifier);
    final writes = <Future<void>>[
      notifier.setLightPalette(AppPalette.red),
      notifier.setLightPalette(AppPalette.orange),
      notifier.setDarkPalette(AppPalette.blue),
      notifier.setDarkPalette(AppPalette.green),
    ];
    await Future.wait(writes);

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.orange,
        dark: AppPalette.green,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(await repository.getDarkPalette(), AppPalette.green);
    expect(controlled.writes, hasLength(4));
    expect(
      controlled.writes
          .where((write) => write.key == SettingKeys.lightPalette)
          .map((write) => write.value)
          .toList(),
      ['red', 'orange'],
    );
    expect(
      controlled.writes
          .where((write) => write.key == SettingKeys.darkPalette)
          .map((write) => write.value)
          .toList(),
      ['blue', 'green'],
    );
  });

  test('late bootstrap seeds untouched palettes and preserves newer selections', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final completer = Completer<AppBootstrap>();
    final container = _containerWith(
      db: db,
      repository: controlled,
      extraOverrides: [appBootstrapProvider.overrideWith((ref) => completer.future)],
    );

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(),
    );

    // The user picks a light palette before bootstrap resolves.
    await container
        .read(themePaletteControllerProvider.notifier)
        .setLightPalette(AppPalette.purple);
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.purple,
    );

    completer.complete(
      _bootstrap(light: AppPalette.orange, dark: AppPalette.rose),
    );
    await container.read(appBootstrapProvider.future);
    await pumpEventQueue();

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.purple,
        dark: AppPalette.rose,
      ),
    );
    expect(await repository.getLightPalette(), AppPalette.purple);
    expect(await repository.getString(SettingKeys.darkPalette), isNull);
  });

  test('pending write failing after late bootstrap reverts to the bootstrap value', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final controlled = ControlledSettingsRepository(db);
    final completer = Completer<AppBootstrap>();
    final container = _containerWith(
      db: db,
      repository: controlled,
      extraOverrides: [appBootstrapProvider.overrideWith((ref) => completer.future)],
    );

    final gate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.lightPalette, gate);
    final future = container
        .read(themePaletteControllerProvider.notifier)
        .setLightPalette(AppPalette.purple);
    await gate.started.future;

    completer.complete(
      _bootstrap(light: AppPalette.orange, dark: AppPalette.rose),
    );
    await container.read(appBootstrapProvider.future);
    await pumpEventQueue();

    // The newer selection stays visible while the write is still pending.
    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.purple,
        dark: AppPalette.rose,
      ),
    );

    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(
      container.read(themePaletteControllerProvider),
      const ThemePaletteSelection(
        light: AppPalette.orange,
        dark: AppPalette.rose,
      ),
    );
  });
}

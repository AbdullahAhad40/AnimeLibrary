import 'dart:async';

import 'package:anime_library/core/bootstrap/app_bootstrap.dart';
import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/core/theme/font_controller.dart';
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
  AppFont font = AppFont.system,
}) {
  return AppBootstrap(
    storagePaths: testStoragePaths(),
    initialThemeMode: ThemeMode.system,
    initialLibrarySort: LibrarySortOption.titleAsc,
    initialLightPalette: light,
    initialDarkPalette: dark,
    initialFont: font,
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
    appFontControllerProvider,
    (_, _) {},
    fireImmediately: true,
  );
  addTearDown(subscription.close);
  return container;
}

void main() {
  test('loads the persisted font from bootstrap and writes only app_font', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    await repository.setAppFont(AppFont.atkinsonHyperlegible);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);

    final bootstrap = await container.read(appBootstrapProvider.future);
    expect(bootstrap.initialFont, AppFont.atkinsonHyperlegible);
    expect(
      container.read(appFontControllerProvider),
      AppFont.atkinsonHyperlegible,
    );

    final notifier = container.read(appFontControllerProvider.notifier);
    await notifier.setFont(AppFont.notoSans);
    expect(container.read(appFontControllerProvider), AppFont.notoSans);
    expect(await repository.getAppFont(), AppFont.notoSans);
    expect(controlled.writeOrder, [SettingKeys.appFont]);
    expect(await repository.getString(SettingKeys.lightPalette), isNull);
    expect(await repository.getString(SettingKeys.darkPalette), isNull);

    // Selecting the current font is a no-op and writes nothing else.
    await notifier.setFont(AppFont.notoSans);
    expect(controlled.writes, hasLength(1));
  });

  test('latest write failure reverts the font to the last confirmed value', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    await repository.setAppFont(AppFont.inter);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final gate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.appFont, gate);
    final notifier = container.read(appFontControllerProvider.notifier);
    final future = notifier.setFont(AppFont.jetbrainsMono);
    expect(container.read(appFontControllerProvider), AppFont.jetbrainsMono);

    await gate.started.future;
    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(container.read(appFontControllerProvider), AppFont.inter);
    expect(await repository.getAppFont(), AppFont.inter);
    expect(controlled.writeOrder, [SettingKeys.appFont]);
  });

  test('stale failed font write never reverts a newer selection', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(appFontControllerProvider.notifier);
    final staleGate = ControlledWrite(shouldFail: true);
    final latestGate = ControlledWrite();
    controlled
      ..gateNext(SettingKeys.appFont, staleGate)
      ..gateNext(SettingKeys.appFont, latestGate);

    final stale = notifier.setFont(AppFont.jetbrainsMono);
    await staleGate.started.future;
    final latest = notifier.setFont(AppFont.notoSans);
    expect(container.read(appFontControllerProvider), AppFont.notoSans);

    staleGate.release();
    await stale;
    await pumpEventQueue();
    expect(container.read(appFontControllerProvider), AppFont.notoSans);

    await latestGate.started.future;
    latestGate.release();
    await latest;
    expect(container.read(appFontControllerProvider), AppFont.notoSans);
    expect(await repository.getAppFont(), AppFont.notoSans);
  });

  test('late bootstrap seeds an untouched font and preserves a newer selection', () async {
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

    expect(container.read(appFontControllerProvider), AppFont.system);
    await container
        .read(appFontControllerProvider.notifier)
        .setFont(AppFont.inter);
    expect(container.read(appFontControllerProvider), AppFont.inter);

    completer.complete(_bootstrap(font: AppFont.notoSans));
    await container.read(appBootstrapProvider.future);
    await pumpEventQueue();

    expect(container.read(appFontControllerProvider), AppFont.inter);
    expect(await repository.getAppFont(), AppFont.inter);
  });

  test('pending font write failing after late bootstrap reverts to the bootstrap font', () async {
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
    controlled.gateNext(SettingKeys.appFont, gate);
    final future = container
        .read(appFontControllerProvider.notifier)
        .setFont(AppFont.inter);
    await gate.started.future;

    completer.complete(_bootstrap(font: AppFont.notoSans));
    await container.read(appBootstrapProvider.future);
    await pumpEventQueue();
    expect(container.read(appFontControllerProvider), AppFont.inter);

    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(container.read(appFontControllerProvider), AppFont.notoSans);
  });

  test('font writes and failures do not alter palette selections', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    await container
        .read(themePaletteControllerProvider.notifier)
        .setLightPalette(AppPalette.orange);
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.orange,
    );

    final gate = ControlledWrite(shouldFail: true);
    controlled.gateNext(SettingKeys.appFont, gate);
    final future = container
        .read(appFontControllerProvider.notifier)
        .setFont(AppFont.inter);
    await gate.started.future;
    final expectation = expectLater(
      future,
      throwsA(isA<PersistenceException>()),
    );
    gate.release();
    await expectation;

    expect(container.read(appFontControllerProvider), AppFont.system);
    expect(
      container.read(themePaletteControllerProvider).light,
      AppPalette.orange,
    );
    expect(await repository.getLightPalette(), AppPalette.orange);
    expect(await repository.getString(SettingKeys.darkPalette), isNull);
    expect(await repository.getString(SettingKeys.appFont), isNull);
  });

  test('rapid font changes finish on the latest selection', () async {
    final db = createTestDatabase();
    addTearDown(db.close);
    final repository = SettingsRepository(db);
    final controlled = ControlledSettingsRepository(db);
    final container = _containerWith(db: db, repository: controlled);
    await container.read(appBootstrapProvider.future);

    final notifier = container.read(appFontControllerProvider.notifier);
    await Future.wait([
      notifier.setFont(AppFont.inter),
      notifier.setFont(AppFont.ibmPlexSans),
      notifier.setFont(AppFont.jetbrainsMono),
      notifier.setFont(AppFont.atkinsonHyperlegible),
    ]);

    expect(
      container.read(appFontControllerProvider),
      AppFont.atkinsonHyperlegible,
    );
    expect(await repository.getAppFont(), AppFont.atkinsonHyperlegible);
    expect(controlled.writes.map((write) => write.value).toList(), [
      'inter',
      'ibm_plex_sans',
      'jetbrains_mono',
      'atkinson_hyperlegible',
    ]);
    expect(
      controlled.writes.map((write) => write.key).toSet(),
      {SettingKeys.appFont},
    );
  });
}

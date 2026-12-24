import 'dart:io';

import 'package:anime_library/core/theme/app_theme.dart';
import 'package:anime_library/core/theme/windows_accent_color.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/features/settings/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

class _FakeAccentColorService implements AccentColorService {
  @override
  Color? currentAccentColor() => const Color(0xFFFF0000);
}

String animeFolder(String name) {
  return p.join(
    Directory.systemTemp.path,
    'anime-library-settings-tests',
    name,
  );
}

Future<void> setLargeView(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> openSettings(WidgetTester tester) async {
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

Future<void> tapSetting(WidgetTester tester, String key) async {
  final finder = find.byKey(Key(key));
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('library and tracking settings persist and update the UI', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final settings = SettingsRepository(db);
    await pumpTestApp(tester, database: db);
    await openSettings(tester);

    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-threshold-label')))
          .data,
      'Mark as watched at 90%',
    );
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byKey(const Key('setting-resume-mode')),
          )
          .selected,
      {'auto'},
    );

    await tapSetting(tester, 'setting-show-extras');
    expect(await settings.getShowExtras(), isTrue);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(const Key('setting-show-extras')))
          .value,
      isTrue,
    );

    await tapSetting(tester, 'setting-check-folders-startup');
    expect(await settings.getCheckFoldersAtStartup(), isFalse);

    await tapSetting(tester, 'setting-scan-on-open');
    expect(await settings.getScanOnOpen(), isFalse);

    await tapSetting(tester, 'setting-auto-status');
    expect(await settings.getAutoUpdateStatus(), isFalse);

    await tapSetting(tester, 'setting-autoplay-next');
    expect(await settings.getAutoplayNext(), isFalse);

    await tester.ensureVisible(find.text('Ask'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    expect(await settings.getResumeMode(), 'ask');

    // Dragging the slider to the left reaches the 70% minimum.
    final slider = find.byKey(const Key('setting-threshold-slider'));
    await tester.ensureVisible(slider);
    await tester.pumpAndSettle();
    await tester.drag(slider, const Offset(-800, 0));
    await tester.pumpAndSettle();
    expect(await settings.getWatchedThresholdPercent(), 70);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('setting-threshold-label')))
          .data,
      'Mark as watched at 70%',
    );
  });

  testWidgets('Windows accent toggle changes the theme seed color', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final settings = SettingsRepository(db);
    await pumpTestApp(
      tester,
      database: db,
      overrides: [
        accentColorServiceProvider.overrideWithValue(_FakeAccentColorService()),
      ],
    );
    await openSettings(tester);

    final defaultPrimary = AppTheme.light().colorScheme.primary;
    final accentPrimary = AppTheme.light(seedColor: const Color(0xFFFF0000))
        .colorScheme
        .primary;
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
      defaultPrimary,
    );

    await tapSetting(tester, 'setting-accent-color');

    expect(await settings.getUseWindowsAccent(), isTrue);
    expect(
      Theme.of(tester.element(find.byType(SettingsPage))).colorScheme.primary,
      accentPrimary,
    );
    expect(accentPrimary, isNot(defaultPrimary));
  });

  testWidgets('Scan all library runs two folders at a time and applies files', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final repository = AnimeRepository(db);
    final first = await repository.insertAnime(
      title: 'First',
      folderPath: animeFolder('scan-one'),
    );
    final second = await repository.insertAnime(
      title: 'Second',
      folderPath: animeFolder('scan-two'),
    );
    final third = await repository.insertAnime(
      title: 'Third',
      folderPath: animeFolder('scan-three'),
    );
    final scanService = FakeFolderScanService();
    await pumpTestApp(tester, database: db, folderScanService: scanService);
    await openSettings(tester);

    final scanButton = find.byKey(const Key('scan-all-button'));
    await tester.ensureVisible(scanButton);
    await tester.pumpAndSettle();
    await tester.tap(scanButton);
    await tester.pump();
    await tester.pump();

    expect(scanService.callCount, 2);
    expect(scanService.maxConcurrentScans, 2);
    expect(find.byKey(const Key('scan-all-progress')), findsOneWidget);
    expect(find.byKey(const Key('scan-all-cancel')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('scan-all-label'))).data,
      'Scanning 0 of 3 folders…',
    );

    scanService.completeForPath(
      p.normalize(first.folderPath),
      const FolderScanResult.scanned(
        2,
        files: [
          ScannedEpisodeFile(
            relPath: 'E01.mp4',
            fileName: 'E01.mp4',
            fileSize: 100,
            groupKey: '',
          ),
          ScannedEpisodeFile(
            relPath: 'E02.mp4',
            fileName: 'E02.mp4',
            fileSize: 100,
            groupKey: '',
          ),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(scanService.callCount, 3);
    expect(
      tester.widget<Text>(find.byKey(const Key('scan-all-label'))).data,
      'Scanning 1 of 3 folders…',
    );

    scanService.completeForPath(
      p.normalize(second.folderPath),
      const FolderScanResult.scanned(4),
    );
    scanService.completeForPath(
      p.normalize(third.folderPath),
      const FolderScanResult.scanned(1),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('scan-all-progress')), findsNothing);
    expect(find.byKey(const Key('scan-all-button')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('scan-all-label'))).data,
      'Scanned 3 of 3 folders.',
    );
    expect(scanService.maxConcurrentScans, 2);

    final episodes = await db.select(db.episodeTable).get();
    expect(episodes, hasLength(2));
    expect((await repository.getAnimeById(first.id))!.videoCount, 2);
    expect((await repository.getAnimeById(second.id))!.videoCount, 4);
    expect((await repository.getAnimeById(third.id))!.videoCount, 1);
  });

  testWidgets('Scan all library can be cancelled from Settings', (
    tester,
  ) async {
    await setLargeView(tester);
    final db = createTestDatabase();
    final repository = AnimeRepository(db);
    await repository.insertAnime(
      title: 'One',
      folderPath: animeFolder('cancel-one'),
    );
    await repository.insertAnime(
      title: 'Two',
      folderPath: animeFolder('cancel-two'),
    );
    await repository.insertAnime(
      title: 'Three',
      folderPath: animeFolder('cancel-three'),
    );
    final scanService = FakeFolderScanService();
    await pumpTestApp(tester, database: db, folderScanService: scanService);
    await openSettings(tester);

    final scanButton = find.byKey(const Key('scan-all-button'));
    await tester.ensureVisible(scanButton);
    await tester.pumpAndSettle();
    await tester.tap(scanButton);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('scan-all-progress')), findsOneWidget);

    await tester.tap(find.byKey(const Key('scan-all-cancel')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('scan-all-progress')), findsNothing);
    expect(find.byKey(const Key('scan-all-button')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('scan-all-label'))).data,
      'Scan cancelled.',
    );
    expect(scanService.callCount, 2);
    expect(await db.select(db.episodeTable).get(), isEmpty);
  });
}

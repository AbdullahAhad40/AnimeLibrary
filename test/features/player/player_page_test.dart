import 'dart:async';
import 'dart:io';

import 'package:anime_library/app.dart';
import 'package:anime_library/core/router/app_router.dart';
import 'package:anime_library/core/services/file_open_service.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart' show WatchStatusValues;
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';
import 'package:anime_library/data/services/app_settings.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/features/player/player_engine.dart';
import 'package:anime_library/features/player/player_page.dart';
import 'package:anime_library/features/player/player_window_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Tracks;
import 'package:path/path.dart' as p;

import '../../helpers/fake_file_open_service.dart';
import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/fake_player_engine.dart';
import '../../helpers/fake_player_window_service.dart';
import '../../helpers/pump_test_app.dart';
import '../../helpers/test_database.dart';

typedef PlayerSetup = Future<void> Function(
  AppDatabase db,
  AnimeRecord anime,
  List<EpisodeRecord> episodes,
);

typedef PlayerScene = ({
  AppDatabase db,
  AnimeRecord anime,
  List<EpisodeRecord> episodes,
  Directory folder,
  FakePlayerEngine engine,
  FakePlayerWindowService window,
  FakeFileOpenService fileOpen,
  FakeFolderScanService folderScan,
  GoRouter router,
});

/// Creates a real temporary anime folder with small placeholder files.
///
/// The player checks that each episode file exists on disk, so the widget
/// tests seed real (tiny) files. Synchronous IO is used on purpose: widget
/// tests run in a fake-async zone where awaited disk IO would never finish.
Directory _createFolderWithFiles(List<String> relPaths) {
  final folder = Directory.systemTemp.createTempSync(
    'anime_library_player_test_',
  );
  addTearDown(() {
    if (folder.existsSync()) {
      folder.deleteSync(recursive: true);
    }
  });
  for (final relPath in relPaths) {
    final file = File(p.joinAll(<String>[folder.path, ...relPath.split('/')]));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(const <int>[0, 1, 2, 3]);
  }
  return folder;
}

ScannedEpisodeFile _scanned(String relPath, {int size = 4}) {
  final normalized = relPath.replaceAll('\\', '/');
  final parts = normalized.split('/');
  return ScannedEpisodeFile(
    relPath: normalized,
    fileName: parts.last,
    fileSize: size,
    groupKey: parts.length > 1 ? parts.first : '',
  );
}

/// Seeds one anime with [files], pumps the real app, and opens the player
/// on the episode at [openIndex] (or stays on the detail page when null).
Future<PlayerScene> _pumpPlayerScene(
  WidgetTester tester, {
  List<String> files = const <String>['episode01.mp4', 'episode02.mp4'],
  int? openIndex = 0,
  bool pushFromDetail = false,
  bool failOnOpen = false,
  bool failEngineCreation = false,
  PlayerEngineFactory? engineFactory,
  bool waitForResumeDialog = false,
  PlayerSetup? setup,
  Size size = const Size(1400, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final db = createTestDatabase();
  final folder = _createFolderWithFiles(files);
  final anime = await AnimeRepository(db)
      .insertAnime(title: 'Player Show', folderPath: folder.path);
  final repository = EpisodeRepository(db);
  await repository.applyScanResult(
    animeId: anime.id,
    expectedFolderPath: anime.folderPath,
    files: [for (final relPath in files) _scanned(relPath)],
    scannedAt: DateTime.utc(2026, 6, 1),
  );
  final episodes = await repository.getOrderedEpisodes(anime.id);
  if (setup != null) {
    await setup(db, anime, episodes);
  }

  final engine = FakePlayerEngine()..failOnOpen = failOnOpen;
  final window = FakePlayerWindowService();
  final fileOpen = FakeFileOpenService();
  final folderScan = FakeFolderScanService(
    defaultResult: const FolderScanResult.unknown(reason: 'player-test'),
  );
  final PlayerEngineFactory factory;
  if (failEngineCreation) {
    factory = () => throw StateError('native player failed to initialize');
  } else {
    factory = engineFactory ?? () => engine;
  }

  await pumpTestApp(
    tester,
    database: db,
    folderScanService: folderScan,
    overrides: [
      playerEngineFactoryProvider.overrideWithValue(factory),
      playerWindowServiceProvider.overrideWithValue(window),
      fileOpenServiceProvider.overrideWithValue(fileOpen),
    ],
  );

  final router = ProviderScope.containerOf(
    tester.element(find.byType(AnimeLibraryApp)),
  ).read(routerProvider);

  if (pushFromDetail) {
    router.go(AppRoutes.animeDetail(anime.id));
    await tester.pumpAndSettle();
  }
  if (openIndex != null) {
    final route = AppRoutes.player(episodes[openIndex].id);
    if (pushFromDetail) {
      unawaited(router.push(route));
    } else {
      router.go(route);
    }
    if (waitForResumeDialog) {
      // The loading spinner animates until the dialog is answered, so pump
      // until the dialog shows instead of waiting for every frame to settle.
      for (var i = 0; i < 50; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find
            .byKey(const Key('player-resume-dialog'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
    } else {
      await tester.pumpAndSettle();
    }
  }

  return (
    db: db,
    anime: anime,
    episodes: episodes,
    folder: folder,
    engine: engine,
    window: window,
    fileOpen: fileOpen,
    folderScan: folderScan,
    router: router,
  );
}

/// Unmounts the app so the player cancels its timers and saves final state.
Future<void> _disposePlayer(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

Future<List<EpisodeRecord>> _loadEpisodes(PlayerScene scene) {
  return EpisodeRepository(scene.db).getOrderedEpisodes(scene.anime.id);
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

Future<void> _sendKey(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('resumes from the saved position and Start over restarts', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      openIndex: 1,
      setup: (db, anime, episodes) async {
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[1].id,
          positionMs: 60000,
          durationMs: 600000,
          thresholdPercent: 90,
        );
      },
    );

    final open = scene.engine.openCalls.single;
    expect(open.filePath, p.join(scene.folder.path, 'episode02.mp4'));
    expect(open.start, const Duration(minutes: 1));
    expect(
      tester.widget<Text>(find.byKey(const Key('player-title'))).data,
      'Player Show',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('player-subtitle'))).data,
      'Main · E02 – episode02.mp4',
    );
    expect(
      tester.widget<Text>(find.byKey(const Key('player-resume-notice'))).data,
      'Resumed from 01:00',
    );

    await _tap(tester, const Key('player-start-over'));
    expect(scene.engine.seekCalls, contains(Duration.zero));
    expect(scene.engine.playCalls, 1);
    expect(find.byKey(const Key('player-resume-notice')), findsNothing);
    await _disposePlayer(tester);
  });

  testWidgets('restarts watched episodes and loads saved volume and mute', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      setup: (db, anime, episodes) async {
        final settings = SettingsRepository(db);
        await settings.setPlayerVolume(35);
        await settings.setPlayerMuted(true);
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 60000,
          durationMs: 600000,
          thresholdPercent: 90,
        );
        await EpisodeRepository(db).bulkSetWatched(
          animeId: anime.id,
          episodeIds: <int>[episodes[0].id],
          watched: true,
        );
      },
    );

    final open = scene.engine.openCalls.single;
    expect(open.start, Duration.zero);
    expect(open.volume, 35);
    expect(open.muted, isTrue);
    expect(find.byKey(const Key('player-resume-notice')), findsNothing);
    await _disposePlayer(tester);
  });

  testWidgets('ignores saved positions shorter than five seconds', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      setup: (db, anime, episodes) async {
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 4000,
          durationMs: 600000,
          thresholdPercent: 90,
        );
      },
    );

    expect(scene.engine.openCalls.single.start, Duration.zero);
    expect(find.byKey(const Key('player-resume-notice')), findsNothing);
    await _disposePlayer(tester);
  });

  testWidgets('asks before resuming when resume mode is Ask and resumes', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      waitForResumeDialog: true,
      setup: (db, anime, episodes) async {
        await SettingsRepository(db)
            .setResumeMode(AppSettingsDefaults.resumeModeAsk);
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 90000,
          durationMs: 600000,
          thresholdPercent: 90,
        );
      },
    );

    expect(find.byKey(const Key('player-resume-dialog')), findsOneWidget);
    expect(scene.engine.openCalls, isEmpty);

    await _tap(tester, const Key('player-resume-continue'));
    expect(scene.engine.openCalls.single.start, const Duration(seconds: 90));
    expect(
      tester.widget<Text>(find.byKey(const Key('player-resume-notice'))).data,
      'Resumed from 01:30',
    );
    await _disposePlayer(tester);
  });

  testWidgets('Ask resume Start over opens from the beginning', (tester) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      waitForResumeDialog: true,
      setup: (db, anime, episodes) async {
        await SettingsRepository(db)
            .setResumeMode(AppSettingsDefaults.resumeModeAsk);
        await EpisodeRepository(db).saveProgress(
          episodeId: episodes[0].id,
          positionMs: 90000,
          durationMs: 600000,
          thresholdPercent: 90,
        );
      },
    );

    expect(find.byKey(const Key('player-resume-dialog')), findsOneWidget);
    await _tap(tester, const Key('player-resume-start-over'));
    expect(scene.engine.openCalls.single.start, Duration.zero);
    expect(find.byKey(const Key('player-resume-notice')), findsNothing);
    await _disposePlayer(tester);
  });

  testWidgets('autosaves every five seconds while playing and on pause', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(tester, openIndex: 0);

    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPlaying(true);
    await tester.pump();
    scene.engine.emitPosition(const Duration(seconds: 30));
    await tester.pump();

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    var row = (await _loadEpisodes(scene))[0];
    expect(row.positionMs, 30000);
    expect(row.isWatched, isFalse);

    // Pausing stores the latest position immediately.
    scene.engine.emitPosition(const Duration(seconds: 42));
    await tester.pump();
    scene.engine.emitPlaying(false);
    await tester.pumpAndSettle();
    row = (await _loadEpisodes(scene))[0];
    expect(row.positionMs, 42000);
    await _disposePlayer(tester);
  });

  testWidgets('marks watched at the threshold and updates the anime status', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(tester, openIndex: 0);

    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPlaying(true);
    await tester.pump();

    // 80% is below the default 90% threshold.
    scene.engine.emitPosition(const Duration(minutes: 8));
    await tester.pump();
    scene.engine.emitPlaying(false);
    await tester.pumpAndSettle();
    var row = (await _loadEpisodes(scene))[0];
    expect(row.isWatched, isFalse);
    expect(row.positionMs, 480000);
    var anime = await AnimeRepository(scene.db).getAnimeById(scene.anime.id);
    expect(anime?.watchStatus, WatchStatusValues.watching);

    // 90% reaches the threshold and flips the episode to watched.
    scene.engine.emitPlaying(true);
    await tester.pump();
    scene.engine.emitPosition(const Duration(minutes: 9));
    await tester.pump();
    scene.engine.emitPlaying(false);
    await tester.pumpAndSettle();
    row = (await _loadEpisodes(scene))[0];
    expect(row.isWatched, isTrue);
    expect(row.positionMs, 0);
    anime = await AnimeRepository(scene.db).getAnimeById(scene.anime.id);
    expect(anime?.watchStatus, WatchStatusValues.watching);
    await _disposePlayer(tester);
  });

  testWidgets('toggles play and pause with the button and the space bar', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );

    await _tap(tester, const Key('player-play-pause'));
    expect(scene.engine.playCalls, 1);

    await _sendKey(tester, LogicalKeyboardKey.space);
    expect(scene.engine.pauseCalls, 1);

    await _sendKey(tester, LogicalKeyboardKey.keyK);
    expect(scene.engine.playCalls, 2);
    await _disposePlayer(tester);
  });

  testWidgets('seeks with keys, skip, and saves after each seek', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(tester, openIndex: 0);

    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPlaying(true);
    await tester.pump();
    scene.engine.emitPosition(const Duration(seconds: 30));
    await tester.pump();

    await _sendKey(tester, LogicalKeyboardKey.arrowRight);
    expect(scene.engine.seekCalls.last, const Duration(seconds: 40));
    var row = (await _loadEpisodes(scene))[0];
    expect(row.positionMs, 40000);

    await _sendKey(tester, LogicalKeyboardKey.arrowLeft);
    expect(scene.engine.seekCalls.last, const Duration(seconds: 30));

    await _sendKey(tester, LogicalKeyboardKey.keyS);
    expect(scene.engine.seekCalls.last, const Duration(seconds: 120));

    await _tap(tester, const Key('player-skip'));
    expect(scene.engine.seekCalls.last, const Duration(seconds: 210));
    row = (await _loadEpisodes(scene))[0];
    expect(row.positionMs, 210000);
    await _disposePlayer(tester);
  });

  testWidgets('handles volume, mute, speed and fullscreen shortcuts', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitDuration(const Duration(minutes: 10));
    await tester.pump();

    await _sendKey(tester, LogicalKeyboardKey.arrowDown);
    expect(scene.engine.volumeCalls.last, 95);
    await _sendKey(tester, LogicalKeyboardKey.arrowUp);
    expect(scene.engine.volumeCalls.last, 100);

    await _sendKey(tester, LogicalKeyboardKey.keyM);
    expect(scene.engine.mutedCalls.last, isTrue);
    final settings = SettingsRepository(scene.db);
    expect(await settings.getPlayerMuted(), isTrue);
    expect(await settings.getPlayerVolume(), 100);

    await _sendKey(tester, LogicalKeyboardKey.bracketRight);
    expect(scene.engine.rateCalls.last, 1.25);
    await _sendKey(tester, LogicalKeyboardKey.bracketLeft);
    expect(scene.engine.rateCalls.last, 1.0);

    await _sendKey(tester, LogicalKeyboardKey.keyF);
    expect(scene.window.fullScreenCalls, <bool>[true]);
    expect(find.byKey(const Key('player-surface')), findsOneWidget);

    // Escape leaves fullscreen first without closing the player.
    await _sendKey(tester, LogicalKeyboardKey.escape);
    expect(scene.window.fullScreenCalls, <bool>[true, false]);
    expect(find.byKey(const Key('player-surface')), findsOneWidget);
    await _disposePlayer(tester);
  });

  testWidgets('moves to the next and previous episode in the group', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4', 'episode02.mp4', 'episode03.mp4'],
      openIndex: 1,
    );
    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPosition(const Duration(minutes: 2));
    await tester.pump();

    await _tap(tester, const Key('player-next'));
    expect(scene.engine.openCalls, hasLength(2));
    expect(
      scene.engine.openCalls.last.filePath,
      p.join(scene.folder.path, 'episode03.mp4'),
    );
    expect(scene.engine.openCalls.last.start, Duration.zero);

    await _sendKey(tester, LogicalKeyboardKey.keyP);
    expect(scene.engine.openCalls, hasLength(3));
    expect(
      scene.engine.openCalls.last.filePath,
      p.join(scene.folder.path, 'episode02.mp4'),
    );
    // The saved position from before moving on is offered again.
    expect(scene.engine.openCalls.last.start, const Duration(minutes: 2));
    expect(
      tester.widget<Text>(find.byKey(const Key('player-resume-notice'))).data,
      'Resumed from 02:00',
    );
    await _disposePlayer(tester);
  });

  testWidgets('marks watched on completion and autoplays the next episode', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(tester, openIndex: 0);
    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPlaying(true);
    await tester.pump();
    scene.engine.emitPosition(const Duration(minutes: 10));
    scene.engine.emitCompleted(true);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<Text>(find.byKey(const Key('player-autoplay-countdown')))
          .data,
      'Next episode in 5 s',
    );
    var episodes = await _loadEpisodes(scene);
    expect(episodes[0].isWatched, isTrue);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(scene.engine.openCalls, hasLength(2));
    expect(
      scene.engine.openCalls.last.filePath,
      p.join(scene.folder.path, 'episode02.mp4'),
    );
    expect(find.byKey(const Key('player-autoplay-countdown')), findsNothing);
    await _disposePlayer(tester);
  });

  testWidgets('cancelling autoplay keeps the finished episode open', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(tester, openIndex: 0);
    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitCompleted(true);
    await tester.pumpAndSettle();

    await _tap(tester, const Key('player-autoplay-cancel'));
    expect(find.byKey(const Key('player-autoplay-countdown')), findsNothing);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(scene.engine.openCalls, hasLength(1));
    expect(find.byKey(const Key('player-surface')), findsOneWidget);
    await _disposePlayer(tester);
  });

  testWidgets('returns to the detail page after the last episode ends', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitCompleted(true);
    await tester.pumpAndSettle();

    expect(
      find.byKey(Key('episode-row-${scene.episodes[0].id}')),
      findsOneWidget,
    );
    expect(scene.engine.disposed, isTrue);
    final row = (await _loadEpisodes(scene)).single;
    expect(row.isWatched, isTrue);
    await _disposePlayer(tester);
  });

  testWidgets('shows the error panel when a file cannot be played', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      failOnOpen: true,
    );

    expect(find.byKey(const Key('player-error-panel')), findsOneWidget);
    expect(find.text("This file can't be played in the app"), findsOneWidget);
    expect(find.byKey(const Key('player-play-pause')), findsNothing);

    final expectedPath = p.join(scene.folder.path, 'episode01.mp4');
    await _tap(tester, const Key('player-error-open-external'));
    expect(scene.fileOpen.openedWithDefaultPlayer, <String>[expectedPath]);
    await _tap(tester, const Key('player-error-show-explorer'));
    expect(scene.fileOpen.shownInExplorer, <String>[expectedPath]);

    // A failed playback attempt must never mark the episode watched.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final row = (await _loadEpisodes(scene)).single;
    expect(row.isWatched, isFalse);
    expect(row.positionMs, 0);
    expect(row.lastPlayedAt, isNull);

    await _tap(tester, const Key('player-error-back'));
    expect(
      find.byKey(Key('episode-row-${scene.episodes[0].id}')),
      findsOneWidget,
    );
    expect(scene.engine.disposed, isTrue);
    await _disposePlayer(tester);
  });

  testWidgets('treats an engine error before playback starts as unplayable', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitError('Failed to recognize file format.');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player-error-panel')), findsOneWidget);
    expect(find.text("This file can't be played in the app"), findsOneWidget);

    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final row = (await _loadEpisodes(scene)).single;
    expect(row.isWatched, isFalse);
    expect(row.positionMs, 0);
    await _disposePlayer(tester);
  });

  testWidgets('ignores decoder errors after playback has started', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitDuration(const Duration(minutes: 10));
    await tester.pump();
    scene.engine.emitError('decoder warning');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('player-error-panel')), findsNothing);
    expect(find.byKey(const Key('player-surface')), findsOneWidget);
    await _disposePlayer(tester);
  });

  testWidgets('shows the missing file panel and re-scans from it', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      setup: (db, anime, episodes) async {
        File(p.join(anime.folderPath, 'episode01.mp4')).deleteSync();
      },
    );

    expect(find.byKey(const Key('player-error-panel')), findsOneWidget);
    expect(find.text("This file can't be found"), findsOneWidget);
    expect(scene.engine.openCalls, isEmpty);

    await _tap(tester, const Key('player-error-rescan'));
    expect(scene.folderScan.scannedPaths, <String>[scene.anime.folderPath]);
    expect(find.byKey(const Key('player-error-panel')), findsOneWidget);
    expect(scene.engine.openCalls, isEmpty);
    await _disposePlayer(tester);
  });

  testWidgets('going back saves progress, pauses and returns to detail', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      pushFromDetail: true,
    );
    scene.engine.emitDuration(const Duration(minutes: 10));
    scene.engine.emitPlaying(true);
    await tester.pump();
    scene.engine.emitPosition(const Duration(seconds: 75));
    await tester.pump();

    await _tap(tester, const Key('player-back'));
    expect(
      find.byKey(Key('episode-row-${scene.episodes[0].id}')),
      findsOneWidget,
    );
    expect(scene.engine.pauseCalls, 1);
    expect(scene.engine.disposed, isTrue);
    final row = (await _loadEpisodes(scene)).single;
    expect(row.positionMs, 75000);
    expect(row.lastPlayedAt, isNotNull);
    await _disposePlayer(tester);
  });

  testWidgets('saves progress when the window close is requested', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    expect(scene.window.hasCloseListener, isTrue);
    scene.engine.emitDuration(const Duration(minutes: 10));
    await tester.pump();
    scene.engine.emitPosition(const Duration(seconds: 95));
    await tester.pump();

    await scene.window.triggerClose();
    await tester.pumpAndSettle();
    final row = (await _loadEpisodes(scene)).single;
    expect(row.positionMs, 95000);

    await _disposePlayer(tester);
    expect(scene.window.hasCloseListener, isFalse);
  });

  testWidgets('prefers Japanese audio and English subtitles and lists tracks', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    const japanese = AudioTrack('1', 'Japanese', 'jpn');
    const english = AudioTrack('2', 'English', 'eng');
    const englishSubs = SubtitleTrack('3', 'English', 'eng');
    const spanishSubs = SubtitleTrack('4', 'Spanish', 'spa');
    scene.engine.emitTracks(
      Tracks(
        audio: <AudioTrack>[
          AudioTrack.auto(),
          AudioTrack.no(),
          japanese,
          english,
        ],
        subtitle: <SubtitleTrack>[
          SubtitleTrack.auto(),
          SubtitleTrack.no(),
          englishSubs,
          spanishSubs,
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(scene.engine.audioTrackCalls.single.id, '1');
    expect(scene.engine.subtitleTrackCalls.single.id, '3');

    await _tap(tester, const Key('player-tracks-menu'));
    expect(find.byKey(const Key('player-audio-track-2')), findsOneWidget);
    await _tap(tester, const Key('player-audio-track-2'));
    expect(scene.engine.audioTrackCalls.last.id, '2');

    await _tap(tester, const Key('player-tracks-menu'));
    await _tap(tester, const Key('player-subtitle-off'));
    expect(scene.engine.subtitleTrackCalls.last.id, 'no');
    await _disposePlayer(tester);
  });

  testWidgets('opens the player route from an episode row', (tester) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      openIndex: null,
      pushFromDetail: true,
    );

    expect(find.byType(PlayerPage), findsNothing);
    final rowFinder = find.byKey(Key('episode-row-${scene.episodes[0].id}'));
    await tester.ensureVisible(rowFinder);
    await tester.pumpAndSettle();
    await tester.tap(rowFinder);
    await tester.pumpAndSettle();

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(scene.engine.openedPaths, [
      p.join(scene.folder.path, 'episode01.mp4'),
    ]);
    await _disposePlayer(tester);
    expect(scene.engine.disposeCalls, 1);
  });

  testWidgets('shows a dedicated 90-second opening skip control', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );

    expect(find.byKey(const Key('player-skip')), findsOneWidget);
    expect(find.byTooltip('Skip opening (90 seconds)'), findsOneWidget);
    expect(find.byIcon(Icons.fast_forward_rounded), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('player-skip-label'))).data,
      '90s',
    );
    await _disposePlayer(tester);
    expect(scene.engine.disposed, isTrue);
    expect(scene.engine.disposeCalls, 1);
  });

  testWidgets('skips the opening 90 seconds while paused and clamps at end', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitDuration(const Duration(minutes: 5));
    await tester.pump();
    scene.engine.emitPosition(const Duration(seconds: 285));
    await tester.pump();
    // Never emitted playing: the player is paused the whole time.
    expect(scene.engine.playCalls, 0);

    await _tap(tester, const Key('player-skip'));
    expect(scene.engine.seekCalls.last, const Duration(minutes: 5));
    var row = (await _loadEpisodes(scene)).single;
    expect(row.positionMs, 300000);
    expect(row.isWatched, isFalse);

    await _disposePlayer(tester);
    row = (await _loadEpisodes(scene)).single;
    expect(row.positionMs, 300000);
    expect(row.isWatched, isFalse);
  });

  testWidgets('seeks forward 90 seconds when the duration is unavailable', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
    );
    scene.engine.emitPosition(const Duration(seconds: 30));
    await tester.pump();

    await _tap(tester, const Key('player-skip'));
    expect(scene.engine.seekCalls.last, const Duration(seconds: 120));
    final row = (await _loadEpisodes(scene)).single;
    expect(row.positionMs, 0);
    expect(row.isWatched, isFalse);
    await _disposePlayer(tester);
  });

  testWidgets(
    'opening skip does not mark watched but playback still autosaves',
    (tester) async {
      final scene = await _pumpPlayerScene(
        tester,
        files: const <String>['episode01.mp4'],
      );
      scene.engine.emitDuration(const Duration(minutes: 10));
      scene.engine.emitPlaying(true);
      await tester.pump();
      // 7:30 plus 90 seconds lands exactly on the 90% watched threshold.
      scene.engine.emitPosition(const Duration(minutes: 7, seconds: 30));
      await tester.pump();

      await _tap(tester, const Key('player-skip'));
      var row = (await _loadEpisodes(scene)).single;
      expect(scene.engine.seekCalls.last, const Duration(seconds: 540));
      expect(row.positionMs, 540000);
      expect(row.isWatched, isFalse);

      // Pausing right after the skip also keeps it unwatched.
      scene.engine.emitPlaying(false);
      await tester.pumpAndSettle();
      row = (await _loadEpisodes(scene)).single;
      expect(row.positionMs, 540000);
      expect(row.isWatched, isFalse);

      // Normal playback advancing past the skipped point restores the usual
      // watched-threshold autosave behavior.
      scene.engine.emitPlaying(true);
      await tester.pump();
      scene.engine.emitPosition(const Duration(seconds: 545));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      row = (await _loadEpisodes(scene)).single;
      expect(row.isWatched, isTrue);
      await _disposePlayer(tester);
    },
  );

  testWidgets('shows a friendly error when the engine cannot be created', (
    tester,
  ) async {
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4'],
      pushFromDetail: true,
      failEngineCreation: true,
    );

    expect(find.byKey(const Key('player-error-panel')), findsOneWidget);
    expect(find.text("This file can't be played in the app"), findsOneWidget);
    expect(find.byKey(const Key('player-loading')), findsNothing);
    expect(find.byKey(const Key('player-play-pause')), findsNothing);
    expect(scene.engine.openedPaths, isEmpty);

    // A failed initialization must never mark the episode watched.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    final row = (await _loadEpisodes(scene)).single;
    expect(row.isWatched, isFalse);
    expect(row.positionMs, 0);
    expect(row.lastPlayedAt, isNull);

    await _tap(tester, const Key('player-error-back'));
    expect(
      find.byKey(Key('episode-row-${scene.episodes[0].id}')),
      findsOneWidget,
    );
    await _disposePlayer(tester);
  });

  testWidgets('closes the player and opens another episode with one engine', (
    tester,
  ) async {
    final engines = <FakePlayerEngine>[FakePlayerEngine(), FakePlayerEngine()];
    var next = 0;
    final scene = await _pumpPlayerScene(
      tester,
      files: const <String>['episode01.mp4', 'episode02.mp4'],
      pushFromDetail: true,
      engineFactory: () {
        return engines[next++];
      },
    );

    expect(engines[0].openedPaths, [
      p.join(scene.folder.path, 'episode01.mp4'),
    ]);
    expect(next, 1);

    await _tap(tester, const Key('player-back'));
    expect(engines[0].disposeCalls, 1);
    expect(find.byType(PlayerPage), findsNothing);

    final secondRow = find.byKey(Key('episode-row-${scene.episodes[1].id}'));
    await tester.ensureVisible(secondRow);
    await tester.pumpAndSettle();
    await tester.tap(secondRow);
    await tester.pumpAndSettle();

    expect(find.byType(PlayerPage), findsOneWidget);
    expect(next, 2);
    expect(engines[1].openedPaths, [
      p.join(scene.folder.path, 'episode02.mp4'),
    ]);
    expect(engines[1].disposed, isFalse);
    expect(engines[0].disposeCalls, 1);

    await _disposePlayer(tester);
    expect(engines[1].disposeCalls, 1);
  });

  testWidgets('player overlay fits narrow and wide window sizes', (
    tester,
  ) async {
    for (final size in const [Size(800, 600), Size(1920, 1080)]) {
      final scene = await _pumpPlayerScene(
        tester,
        files: const <String>['episode01.mp4'],
        size: size,
      );

      expect(tester.takeException(), isNull, reason: 'size $size');
      for (final key in const [
        'player-back',
        'player-title',
        'player-subtitle',
        'player-previous',
        'player-play-pause',
        'player-next',
        'player-position',
        'player-seek-slider',
        'player-remaining',
        'player-speed-menu',
        'player-aspect-menu',
        'player-mute',
        'player-volume-slider',
        'player-tracks-menu',
        'player-skip',
        'player-fullscreen',
      ]) {
        expect(
          find.byKey(Key(key)),
          findsOneWidget,
          reason: '$key missing at $size',
        );
      }
      expect(find.byTooltip('Back'), findsOneWidget);
      expect(find.byTooltip('Playback speed'), findsOneWidget);
      expect(find.byTooltip('Skip opening (90 seconds)'), findsOneWidget);
      expect(find.byTooltip('Fullscreen'), findsOneWidget);
      expect(
        find.byKey(Key('player-back')),
        findsOneWidget,
        reason: 'player surface loaded at $size',
      );
      expect(scene.engine.openedPaths, isNotEmpty);
      await _disposePlayer(tester);
    }
  });
}

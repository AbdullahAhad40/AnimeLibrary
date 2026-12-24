import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/episode_repository.dart';
import 'package:anime_library/data/services/episode_models.dart';
import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/features/library/library_providers.dart';
import 'package:anime_library/features/scanning/anime_scan_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/fake_folder_scan_service.dart';
import '../../helpers/fake_folder_status_service.dart';
import '../../helpers/test_database.dart';

String animeFolder(String name) {
  return p.join(
    Directory.systemTemp.path,
    'anime-library-controller-tests',
    name,
  );
}

Future<void> waitUntil(bool Function() condition, {String? reason}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail(reason ?? 'Timed out waiting for condition.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

class _ThrowingFolderScanService implements FolderScanService {
  @override
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) {
    throw StateError('scan failed');
  }
}

class _CountingFolderStatusService implements FolderStatusService {
  final FolderAvailability status = FolderAvailability.exists;
  int callCount = 0;

  @override
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  ) async {
    callCount++;
    return <String, FolderAvailability>{
      for (final path in folderPaths) normalizeFolderStatusPath(path): status,
    };
  }
}

void main() {
  late AppDatabase db;
  late AnimeRepository repository;

  setUp(() {
    db = createTestDatabase();
    repository = AnimeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  ProviderContainer createContainer({
    required FolderScanService scanService,
    FolderStatusService? statusService,
  }) {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        folderScanServiceProvider.overrideWithValue(scanService),
        folderStatusServiceProvider.overrideWithValue(
          statusService ?? StaticFolderStatusService(),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(animeScanControllerProvider, (previous, next) {});
    return container;
  }

  test('runs one scan at a time in FIFO order across anime', () async {
    final firstAnime = await repository.insertAnime(
      title: 'First',
      folderPath: animeFolder('queue-first'),
    );
    final secondAnime = await repository.insertAnime(
      title: 'Second',
      folderPath: animeFolder('queue-second'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService: scanService);
    final notifier = container.read(animeScanControllerProvider.notifier);

    final first = notifier.requestScan(
      animeId: firstAnime.id,
      folderPath: firstAnime.folderPath,
    );
    await pumpEventQueue();
    expect(scanService.callCount, 1);
    expect(scanService.scannedPaths, [p.normalize(firstAnime.folderPath)]);
    expect(
      container.read(animeScanControllerProvider)[firstAnime.id]?.phase,
      AnimeScanPhase.scanning,
    );

    final second = notifier.requestScan(
      animeId: secondAnime.id,
      folderPath: secondAnime.folderPath,
    );
    await pumpEventQueue();
    expect(scanService.callCount, 1);
    expect(
      container.read(animeScanControllerProvider)[secondAnime.id]?.phase,
      AnimeScanPhase.scanning,
    );

    scanService.completeAt(0, const FolderScanResult.scanned(2));
    await first;
    await pumpEventQueue();
    expect(scanService.callCount, 2);
    expect(scanService.maxConcurrentScans, 1);
    expect(scanService.scannedPaths, [
      p.normalize(firstAnime.folderPath),
      p.normalize(secondAnime.folderPath),
    ]);

    scanService.completeAt(1, const FolderScanResult.scanned(3));
    await second;
    await pumpEventQueue();
    expect(scanService.maxConcurrentScans, 1);

    final snapshots = container.read(animeScanControllerProvider);
    expect(snapshots[firstAnime.id]?.phase, AnimeScanPhase.scanned);
    expect(snapshots[firstAnime.id]?.videoCount, 2);
    expect(snapshots[firstAnime.id]?.incomplete, isFalse);
    expect(snapshots[secondAnime.id]?.phase, AnimeScanPhase.scanned);
    expect(snapshots[secondAnime.id]?.videoCount, 3);

    final savedFirst = (await repository.getAnimeById(firstAnime.id))!;
    final savedSecond = (await repository.getAnimeById(secondAnime.id))!;
    expect(savedFirst.videoCount, 2);
    expect(savedFirst.lastScannedAt, isNotNull);
    expect(savedFirst.lastScannedAt!.isUtc, isTrue);
    expect(savedFirst.updatedAt, firstAnime.updatedAt);
    expect(savedSecond.videoCount, 3);
    expect(savedSecond.lastScannedAt, isNotNull);
    expect(savedSecond.updatedAt, secondAnime.updatedAt);
  });

  test(
    'coalesces duplicate requests for the same anime and normalized path',
    () async {
      final anime = await repository.insertAnime(
        title: 'Coalesce',
        folderPath: animeFolder('coalesce'),
      );
      final scanService = FakeFolderScanService();
      final container = createContainer(scanService: scanService);
      final notifier = container.read(animeScanControllerProvider.notifier);

      final first = notifier.requestScan(
        animeId: anime.id,
        folderPath: anime.folderPath,
      );
      final second = notifier.requestScan(
        animeId: anime.id,
        folderPath: '  ${p.join(anime.folderPath, 'sub', '..')}  ',
      );
      await pumpEventQueue();
      expect(scanService.callCount, 1);

      scanService.completeAt(0, const FolderScanResult.scanned(4));
      await Future.wait([first, second]);
      await pumpEventQueue();

      expect(scanService.callCount, 1);
      expect((await repository.getAnimeById(anime.id))!.videoCount, 4);
      expect(
        container.read(animeScanControllerProvider)[anime.id]?.videoCount,
        4,
      );
    },
  );

  test('coalesces duplicate queued requests behind an active scan', () async {
    final firstAnime = await repository.insertAnime(
      title: 'Active',
      folderPath: animeFolder('queued-active'),
    );
    final secondAnime = await repository.insertAnime(
      title: 'Queued',
      folderPath: animeFolder('queued-waiting'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService: scanService);
    final notifier = container.read(animeScanControllerProvider.notifier);

    final active = notifier.requestScan(
      animeId: firstAnime.id,
      folderPath: firstAnime.folderPath,
    );
    await pumpEventQueue();
    final queuedFirst = notifier.requestScan(
      animeId: secondAnime.id,
      folderPath: secondAnime.folderPath,
    );
    final queuedSecond = notifier.requestScan(
      animeId: secondAnime.id,
      folderPath: secondAnime.folderPath,
    );
    await pumpEventQueue();
    expect(scanService.callCount, 1);

    scanService.completeAt(0, const FolderScanResult.scanned(1));
    await active;
    await pumpEventQueue();
    expect(scanService.callCount, 2);

    scanService.completeAt(1, const FolderScanResult.scanned(2));
    await Future.wait([queuedFirst, queuedSecond]);
    await pumpEventQueue();
    expect(scanService.callCount, 2);
    expect((await repository.getAnimeById(firstAnime.id))!.videoCount, 1);
    expect((await repository.getAnimeById(secondAnime.id))!.videoCount, 2);
  });

  test(
    'supersedes an active scan when a different path is requested',
    () async {
      final anime = await repository.insertAnime(
        title: 'Supersede',
        folderPath: animeFolder('supersede-old'),
      );
      final oldPath = p.normalize(anime.folderPath);
      final newPath = p.normalize(animeFolder('supersede-new'));
      final scanService = FakeFolderScanService();
      final container = createContainer(scanService: scanService);
      final notifier = container.read(animeScanControllerProvider.notifier);

      final first = notifier.requestScan(
        animeId: anime.id,
        folderPath: oldPath,
      );
      await pumpEventQueue();
      expect(scanService.callCount, 1);
      final firstPending = scanService.pending.single;
      expect(firstPending.cancelToken!.isCancelled, isFalse);

      final second = notifier.requestScan(
        animeId: anime.id,
        folderPath: newPath,
      );
      expect(firstPending.cancelToken!.isCancelled, isTrue);
      await first;
      await pumpEventQueue();
      expect(firstPending.cancelledByToken, isTrue);
      expect(scanService.callCount, 2);
      expect(scanService.scannedPaths, [oldPath, newPath]);
      expect(scanService.maxConcurrentScans, 1);
      expect(
        container.read(animeScanControllerProvider)[anime.id]?.phase,
        AnimeScanPhase.scanning,
      );

      scanService.completeAt(1, const FolderScanResult.scanned(6));
      await second;
      await pumpEventQueue();

      // The database still holds the old folder path, so the result for the new
      // path is rejected by the conditional update and dropped silently.
      final saved = (await repository.getAnimeById(anime.id))!;
      expect(saved.folderPath, oldPath);
      expect(saved.videoCount, isNull);
      expect(saved.lastScannedAt, isNull);
      expect(
        container.read(animeScanControllerProvider).containsKey(anime.id),
        isFalse,
      );
    },
  );

  test(
    'persists completed scans including zero and incomplete lower-bound counts',
    () async {
      final zeroAnime = await repository.insertAnime(
        title: 'Zero',
        folderPath: animeFolder('zero-result'),
      );
      final partialAnime = await repository.insertAnime(
        title: 'Partial',
        folderPath: animeFolder('partial-result'),
      );
      final scanService = FakeFolderScanService(
        queuedResults: const [
          FolderScanResult.scanned(0),
          FolderScanResult.scanned(5, incomplete: true),
        ],
      );
      final container = createContainer(scanService: scanService);
      final notifier = container.read(animeScanControllerProvider.notifier);

      final first = notifier.requestScan(
        animeId: zeroAnime.id,
        folderPath: zeroAnime.folderPath,
      );
      final second = notifier.requestScan(
        animeId: partialAnime.id,
        folderPath: partialAnime.folderPath,
      );
      await Future.wait([first, second]);
      await pumpEventQueue();

      final snapshots = container.read(animeScanControllerProvider);
      expect(snapshots[zeroAnime.id]?.phase, AnimeScanPhase.scanned);
      expect(snapshots[zeroAnime.id]?.videoCount, 0);
      expect(snapshots[zeroAnime.id]?.incomplete, isFalse);
      expect(snapshots[partialAnime.id]?.phase, AnimeScanPhase.scanned);
      expect(snapshots[partialAnime.id]?.videoCount, 5);
      expect(snapshots[partialAnime.id]?.incomplete, isTrue);

      final savedZero = (await repository.getAnimeById(zeroAnime.id))!;
      expect(savedZero.videoCount, 0);
      expect(savedZero.lastScannedAt, isNotNull);
      expect(savedZero.lastScannedAt!.isUtc, isTrue);
      expect(savedZero.updatedAt, zeroAnime.updatedAt);
      final savedPartial = (await repository.getAnimeById(partialAnime.id))!;
      expect(savedPartial.videoCount, 5);
      expect(savedPartial.lastScannedAt, isNotNull);
      expect(savedPartial.updatedAt, partialAnime.updatedAt);
    },
  );

  test(
    'never persists missing, unknown, cancelled, or invalid scan results',
    () async {
      final scanTime = DateTime.utc(2025, 1, 2, 3, 4, 5);
      final anime = await repository.insertAnime(
        title: 'Non Persisted',
        folderPath: animeFolder('non-persisted'),
        videoCount: 3,
        lastScannedAt: scanTime,
      );
      final scanService = FakeFolderScanService(
        queuedResults: const [
          FolderScanResult.missing(),
          FolderScanResult.unknown(reason: 'timeout'),
          FolderScanResult.cancelled(),
          FolderScanResult.unknown(reason: 'incomplete'),
          FolderScanResult.scanned(-1),
        ],
      );
      final container = createContainer(scanService: scanService);
      final notifier = container.read(animeScanControllerProvider.notifier);

      Future<void> scanOnce() async {
        await notifier.requestScan(
          animeId: anime.id,
          folderPath: anime.folderPath,
        );
        await pumpEventQueue();
      }

      await scanOnce();
      var snapshot = container.read(animeScanControllerProvider)[anime.id];
      expect(snapshot?.phase, AnimeScanPhase.missing);
      expect(snapshot?.videoCount, isNull);

      await scanOnce();
      snapshot = container.read(animeScanControllerProvider)[anime.id];
      expect(snapshot?.phase, AnimeScanPhase.unknown);
      expect(snapshot?.reason, 'timeout');
      expect(snapshot?.videoCount, isNull);

      await scanOnce();
      expect(
        container.read(animeScanControllerProvider).containsKey(anime.id),
        isFalse,
      );

      await scanOnce();
      snapshot = container.read(animeScanControllerProvider)[anime.id];
      expect(snapshot?.phase, AnimeScanPhase.unknown);
      expect(snapshot?.reason, 'incomplete');
      expect(snapshot?.videoCount, isNull);

      await scanOnce();
      snapshot = container.read(animeScanControllerProvider)[anime.id];
      expect(snapshot?.phase, AnimeScanPhase.unknown);
      expect(snapshot?.videoCount, isNull);

      final saved = (await repository.getAnimeById(anime.id))!;
      expect(saved.videoCount, 3);
      expect(saved.lastScannedAt, scanTime);
      expect(saved.updatedAt, anime.updatedAt);
    },
  );

  test('treats thrown scan failures as unknown without persisting', () async {
    final anime = await repository.insertAnime(
      title: 'Throwing',
      folderPath: animeFolder('throwing'),
    );
    final container = createContainer(
      scanService: _ThrowingFolderScanService(),
    );
    final notifier = container.read(animeScanControllerProvider.notifier);

    await notifier.requestScan(animeId: anime.id, folderPath: anime.folderPath);
    await pumpEventQueue();

    final snapshot = container.read(animeScanControllerProvider)[anime.id];
    expect(snapshot?.phase, AnimeScanPhase.unknown);
    expect(snapshot?.reason, 'scan-error');
    final saved = (await repository.getAnimeById(anime.id))!;
    expect(saved.videoCount, isNull);
    expect(saved.lastScannedAt, isNull);
  });

  test(
    'cancels and drops a scan when the stored folder changes mid-scan',
    () async {
      final anime = await repository.insertAnime(
        title: 'Relinked',
        folderPath: animeFolder('mid-scan-old'),
      );
      final newPath = p.normalize(animeFolder('mid-scan-new'));
      final scanService = FakeFolderScanService();
      final container = createContainer(scanService: scanService);
      final entriesSubscription = container.listen(
        libraryEntriesProvider,
        (previous, next) {},
      );
      addTearDown(entriesSubscription.close);
      await waitUntil(
        () => container.read(libraryEntriesProvider).value != null,
      );
      final notifier = container.read(animeScanControllerProvider.notifier);

      final scan = notifier.requestScan(
        animeId: anime.id,
        folderPath: anime.folderPath,
      );
      await pumpEventQueue();
      expect(scanService.callCount, 1);
      final pending = scanService.pending.single;
      expect(
        container.read(animeScanControllerProvider)[anime.id]?.phase,
        AnimeScanPhase.scanning,
      );

      await repository.updateAnimeFolderPath(
        animeId: anime.id,
        folderPath: newPath,
      );
      await waitUntil(() => pending.cancelledByToken);
      await scan;
      await pumpEventQueue();

      expect(pending.cancelToken!.isCancelled, isTrue);
      expect(
        container.read(animeScanControllerProvider).containsKey(anime.id),
        isFalse,
      );
      final saved = (await repository.getAnimeById(anime.id))!;
      expect(saved.folderPath, newPath);
      expect(saved.videoCount, isNull);
      expect(saved.lastScannedAt, isNull);

      final rescan = notifier.requestScan(
        animeId: anime.id,
        folderPath: newPath,
      );
      await pumpEventQueue();
      expect(scanService.callCount, 2);
      scanService.completeAt(1, const FolderScanResult.scanned(8));
      await rescan;
      await pumpEventQueue();

      final rescanned = (await repository.getAnimeById(anime.id))!;
      expect(rescanned.videoCount, 8);
      expect(
        container.read(animeScanControllerProvider)[anime.id]?.videoCount,
        8,
      );
    },
  );

  test('cancels and drops a scan when the anime is deleted mid-scan', () async {
    final anime = await repository.insertAnime(
      title: 'Deleted',
      folderPath: animeFolder('mid-scan-deleted'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService: scanService);
    final entriesSubscription = container.listen(
      libraryEntriesProvider,
      (previous, next) {},
    );
    addTearDown(entriesSubscription.close);
    await waitUntil(() => container.read(libraryEntriesProvider).value != null);
    final notifier = container.read(animeScanControllerProvider.notifier);

    final scan = notifier.requestScan(
      animeId: anime.id,
      folderPath: anime.folderPath,
    );
    await pumpEventQueue();
    final pending = scanService.pending.single;

    await repository.deleteAnime(anime.id);
    await waitUntil(() => pending.cancelledByToken);
    await scan;
    await pumpEventQueue();

    expect(pending.cancelToken!.isCancelled, isTrue);
    expect(
      container.read(animeScanControllerProvider).containsKey(anime.id),
      isFalse,
    );
    expect(await repository.getAnimeById(anime.id), isNull);
  });

  test('reports persistence failures with increasing error revisions and no partial writes', () async {
    final anime = await repository.insertAnime(
      title: 'Blocked',
      folderPath: animeFolder('blocked-write'),
    );
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService: scanService);
    final notifier = container.read(animeScanControllerProvider.notifier);
    addTearDown(() async {
      await db.customStatement('DROP TRIGGER IF EXISTS block_anime_update');
    });

    Future<void> runScan(int count) async {
      final future = notifier.requestScan(
        animeId: anime.id,
        folderPath: anime.folderPath,
      );
      await pumpEventQueue();
      scanService.completeAt(
        scanService.pending.length - 1,
        FolderScanResult.scanned(count),
      );
      await future;
      await pumpEventQueue();
    }

    await db.customStatement(
      "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );
    await runScan(4);

    var snapshot = container.read(animeScanControllerProvider)[anime.id];
    expect(snapshot?.phase, AnimeScanPhase.failed);
    expect(snapshot?.errorMessage, 'Could not save the scan result.');
    final firstRevision = snapshot!.errorRevision;
    expect(firstRevision, greaterThan(0));
    var saved = (await repository.getAnimeById(anime.id))!;
    expect(saved.videoCount, isNull);
    expect(saved.lastScannedAt, isNull);

    await db.customStatement('DROP TRIGGER block_anime_update');
    await runScan(4);

    snapshot = container.read(animeScanControllerProvider)[anime.id];
    expect(snapshot?.phase, AnimeScanPhase.scanned);
    expect(snapshot?.videoCount, 4);
    saved = (await repository.getAnimeById(anime.id))!;
    expect(saved.videoCount, 4);

    await db.customStatement(
      "CREATE TRIGGER block_anime_update BEFORE UPDATE ON anime "
      "BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
    );
    await runScan(9);

    snapshot = container.read(animeScanControllerProvider)[anime.id];
    expect(snapshot?.phase, AnimeScanPhase.failed);
    expect(snapshot?.errorRevision, firstRevision + 1);
    saved = (await repository.getAnimeById(anime.id))!;
    expect(saved.videoCount, 4);
  });

  test('keeps a pending scan alive after listeners detach', () async {
    final anime = await repository.insertAnime(
      title: 'Keep Alive',
      folderPath: animeFolder('keep-alive'),
    );
    final scanService = FakeFolderScanService();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        folderScanServiceProvider.overrideWithValue(scanService),
        folderStatusServiceProvider.overrideWithValue(
          StaticFolderStatusService(),
        ),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(
      animeScanControllerProvider,
      (previous, next) {},
    );
    final notifier = container.read(animeScanControllerProvider.notifier);

    final scan = notifier.requestScan(
      animeId: anime.id,
      folderPath: anime.folderPath,
    );
    await pumpEventQueue();
    expect(scanService.callCount, 1);

    subscription.close();
    await pumpEventQueue();

    scanService.completeAt(0, const FolderScanResult.scanned(2));
    await scan;
    await pumpEventQueue();

    expect((await repository.getAnimeById(anime.id))!.videoCount, 2);
  });

  test('disposing the container cancels active and queued scans and ignores late results', () async {
    final firstAnime = await repository.insertAnime(
      title: 'Dispose Active',
      folderPath: animeFolder('dispose-active'),
    );
    final secondAnime = await repository.insertAnime(
      title: 'Dispose Queued',
      folderPath: animeFolder('dispose-queued'),
    );
    final scanService = FakeFolderScanService();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        folderScanServiceProvider.overrideWithValue(scanService),
        folderStatusServiceProvider.overrideWithValue(
          StaticFolderStatusService(),
        ),
      ],
    );
    container.listen(animeScanControllerProvider, (previous, next) {});
    final notifier = container.read(animeScanControllerProvider.notifier);

    final active = notifier.requestScan(
      animeId: firstAnime.id,
      folderPath: firstAnime.folderPath,
    );
    await pumpEventQueue();
    final queued = notifier.requestScan(
      animeId: secondAnime.id,
      folderPath: secondAnime.folderPath,
    );
    await pumpEventQueue();
    expect(scanService.callCount, 1);
    final activePending = scanService.pending.single;

    container.dispose();
    await Future.wait([active, queued]);
    await pumpEventQueue();

    expect(activePending.cancelToken!.isCancelled, isTrue);
    expect(activePending.cancelledByToken, isTrue);
    expect(scanService.callCount, 1);
    expect((await repository.getAnimeById(firstAnime.id))!.videoCount, isNull);
    expect((await repository.getAnimeById(secondAnime.id))!.videoCount, isNull);
  });

  test(
    'requests a folder availability refresh after scanned and missing results',
    () async {
      final anime = await repository.insertAnime(
        title: 'Refresh',
        folderPath: animeFolder('refresh-availability'),
      );
      final scanService = FakeFolderScanService();
      final statusService = _CountingFolderStatusService();
      final container = createContainer(
        scanService: scanService,
        statusService: statusService,
      );
      final availabilitySubscription = container.listen(
        folderAvailabilityProvider,
        (previous, next) {},
      );
      addTearDown(availabilitySubscription.close);
      await waitUntil(
        () => container.read(folderAvailabilityProvider).hasCompletedCheck,
      );
      final initialChecks = statusService.callCount;
      expect(initialChecks, greaterThan(0));
      final notifier = container.read(animeScanControllerProvider.notifier);

      Future<void> runScan(FolderScanResult result) async {
        final future = notifier.requestScan(
          animeId: anime.id,
          folderPath: anime.folderPath,
        );
        await pumpEventQueue();
        scanService.completeAt(scanService.pending.length - 1, result);
        await future;
        await pumpEventQueue();
      }

      await runScan(const FolderScanResult.scanned(3));
      await waitUntil(() => statusService.callCount > initialChecks);
      final afterScanned = statusService.callCount;
      expect(afterScanned, initialChecks + 1);

      await runScan(const FolderScanResult.missing());
      await waitUntil(() => statusService.callCount > afterScanned);
      final afterMissing = statusService.callCount;

      await runScan(const FolderScanResult.unknown(reason: 'timeout'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(statusService.callCount, afterMissing);
    },
  );

  test('persists episode files from a scanned result and snapshots the persisted count', () async {
    final anime = await repository.insertAnime(
      title: 'Episodes',
      folderPath: animeFolder('episode-files'),
    );
    final scanService = FakeFolderScanService(
      queuedResults: [
        FolderScanResult.scanned(
          3,
          files: const [
            ScannedEpisodeFile(
              relPath: 'episode01.mp4',
              fileName: 'episode01.mp4',
              fileSize: 100,
              groupKey: '',
            ),
            ScannedEpisodeFile(
              relPath: 'Season 1/episode02.mkv',
              fileName: 'episode02.mkv',
              fileSize: 200,
              groupKey: 'Season 1',
            ),
            ScannedEpisodeFile(
              relPath: 'Season 1/NCOP1.mp4',
              fileName: 'NCOP1.mp4',
              fileSize: 50,
              groupKey: 'Season 1',
            ),
          ],
        ),
      ],
    );
    final container = createContainer(scanService: scanService);
    final notifier = container.read(animeScanControllerProvider.notifier);

    await notifier.requestScan(animeId: anime.id, folderPath: anime.folderPath);
    await pumpEventQueue();

    // Extras are stored but excluded from the anime video count (2 of 3).
    final snapshot = container.read(animeScanControllerProvider)[anime.id];
    expect(snapshot?.phase, AnimeScanPhase.scanned);
    expect(snapshot?.videoCount, 2);
    final episodes = await EpisodeRepository(db).getOrderedEpisodes(anime.id);
    expect(episodes, hasLength(3));
    expect(episodes.where((row) => row.isExtra), hasLength(1));
    final saved = (await repository.getAnimeById(anime.id))!;
    expect(saved.videoCount, 2);
    expect(saved.lastScannedAt, isNotNull);
    expect(saved.updatedAt, anime.updatedAt);
    final groups = await EpisodeRepository(db).getEpisodeGroups(anime.id);
    expect(groups.map((group) => group.groupKey), ['', 'Season 1']);
  });

  test(
    'drops stale episode scan results when the stored folder path differs',
    () async {
      final anime = await repository.insertAnime(
        title: 'Stale Episodes',
        folderPath: animeFolder('episode-stale-old'),
      );
      final requestedPath = p.normalize(animeFolder('episode-stale-new'));
      final scanService = FakeFolderScanService(
        queuedResults: [
          FolderScanResult.scanned(
            1,
            files: const [
              ScannedEpisodeFile(
                relPath: 'episode01.mp4',
                fileName: 'episode01.mp4',
                fileSize: 100,
                groupKey: '',
              ),
            ],
          ),
        ],
      );
      final container = createContainer(scanService: scanService);
      final notifier = container.read(animeScanControllerProvider.notifier);

      await notifier.requestScan(animeId: anime.id, folderPath: requestedPath);
      await pumpEventQueue();

      expect(
        container.read(animeScanControllerProvider).containsKey(anime.id),
        isFalse,
      );
      expect(await EpisodeRepository(db).getOrderedEpisodes(anime.id), isEmpty);
      expect(await db.select(db.episodeGroupTable).get(), isEmpty);
      final saved = (await repository.getAnimeById(anime.id))!;
      expect(saved.folderPath, anime.folderPath);
      expect(saved.videoCount, isNull);
      expect(saved.lastScannedAt, isNull);
    },
  );

  test('ignores blank folder paths without scanning', () async {
    final scanService = FakeFolderScanService();
    final container = createContainer(scanService: scanService);
    final notifier = container.read(animeScanControllerProvider.notifier);

    await notifier.requestScan(animeId: 1, folderPath: '   ');
    await pumpEventQueue();

    expect(scanService.callCount, 0);
    expect(container.read(animeScanControllerProvider), isEmpty);
  });
}

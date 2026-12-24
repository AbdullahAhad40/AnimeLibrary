import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart' show AnimeRecord;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/episode_repository.dart';
import '../../data/services/folder_scan_service.dart';
import '../../data/services/folder_status_service.dart';
import '../library/library_providers.dart';

/// Progress of the "Scan all library" action in Settings.
@immutable
class LibraryScanState {
  const LibraryScanState({
    this.isRunning = false,
    this.total = 0,
    this.completed = 0,
    this.message,
  });

  final bool isRunning;
  final int total;
  final int completed;

  /// Short result line shown after a run finishes or is cancelled.
  final String? message;

  double? get progress => total == 0 ? null : completed / total;
}

/// Scans every anime folder two at a time and applies the results.
///
/// Each folder uses the same scanner and the same stale-safe persistence as
/// the per-anime scan controller: [EpisodeRepository.applyScanResult] checks
/// that the stored folder path still matches before writing, and missing or
/// unknown folders are left untouched so no progress is ever lost.
class LibraryScanController extends Notifier<LibraryScanState> {
  static const int maxConcurrentScans = 2;

  ScanCancellationToken? _runToken;
  int _runId = 0;
  bool _disposed = false;

  @override
  LibraryScanState build() {
    ref.onDispose(() {
      _disposed = true;
      _runToken?.cancel();
      _runToken = null;
    });
    return const LibraryScanState();
  }

  Future<void> start() async {
    if (_disposed || state.isRunning) {
      return;
    }
    final List<AnimeRecord> anime;
    try {
      anime = await ref.read(animeRepositoryProvider).getAllAnime();
    } catch (_) {
      if (!_disposed) {
        state = const LibraryScanState(
          message: 'Could not start the scan. Please try again.',
        );
      }
      return;
    }
    if (_disposed) {
      return;
    }
    if (anime.isEmpty) {
      state = const LibraryScanState(
        message: 'There are no anime folders to scan yet.',
      );
      return;
    }

    final runId = ++_runId;
    final token = ScanCancellationToken();
    _runToken = token;
    final total = anime.length;
    state = LibraryScanState(isRunning: true, total: total, completed: 0);

    final queue = List<AnimeRecord>.of(anime);
    var completed = 0;

    Future<void> worker() async {
      while (true) {
        if (_disposed ||
            runId != _runId ||
            token.isCancelled ||
            queue.isEmpty) {
          return;
        }
        final record = queue.removeAt(0);
        FolderScanResult result;
        try {
          result = await ref
              .read(folderScanServiceProvider)
              .scanFolder(record.folderPath, cancelToken: token);
        } catch (_) {
          result = const FolderScanResult.unknown(reason: 'scan-error');
        }
        if (_disposed || runId != _runId || token.isCancelled) {
          return;
        }
        if (result.status == FolderScanStatus.cancelled) {
          return;
        }
        try {
          await _applyResult(record, result);
        } catch (_) {
          // One failing folder must not stop the rest of the scan.
        }
        if (_disposed || runId != _runId || token.isCancelled) {
          return;
        }
        completed++;
        state = LibraryScanState(
          isRunning: true,
          total: total,
          completed: completed,
        );
      }
    }

    final workerCount = total < maxConcurrentScans ? total : maxConcurrentScans;
    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);

    if (_disposed || runId != _runId) {
      return;
    }
    _runToken = null;
    state = LibraryScanState(
      isRunning: false,
      total: total,
      completed: completed,
      message: token.isCancelled
          ? 'Scan cancelled.'
          : 'Scanned $completed of $total folders.',
    );

    // Deferred so the folder availability provider is not mutated while this
    // provider is still settling its state.
    Future<void>(() {
      if (_disposed) {
        return;
      }
      unawaited(ref.read(folderAvailabilityProvider.notifier).refresh());
    });
  }

  Future<void> _applyResult(AnimeRecord record, FolderScanResult result) async {
    if (result.status != FolderScanStatus.scanned) {
      // Missing and unknown folders are never written here: episode rows and
      // progress stay intact and the folder-availability check shows the state.
      return;
    }
    final expectedPath = normalizeFolderStatusPath(record.folderPath);
    if (expectedPath.isEmpty) {
      return;
    }
    final scannedAt = DateTime.now().toUtc();
    final files = result.files;
    if (files != null) {
      await ref
          .read(episodeRepositoryProvider)
          .applyScanResult(
            animeId: record.id,
            expectedFolderPath: expectedPath,
            files: files,
            scannedAt: scannedAt,
          );
      return;
    }
    final count = result.videoCount;
    if (count == null || count < 0) {
      return;
    }
    await ref
        .read(animeRepositoryProvider)
        .updateAnimeScanResult(
          animeId: record.id,
          expectedFolderPath: expectedPath,
          videoCount: count,
          scannedAt: scannedAt,
        );
  }

  /// Stops the queue and cancels the scans currently running.
  void cancel() {
    final token = _runToken;
    if (token == null) {
      return;
    }
    _runId++;
    _runToken = null;
    token.cancel();
    if (!_disposed) {
      state = LibraryScanState(
        isRunning: false,
        total: state.total,
        completed: state.completed,
        message: 'Scan cancelled.',
      );
    }
  }
}

final libraryScanControllerProvider =
    NotifierProvider<LibraryScanController, LibraryScanState>(
      LibraryScanController.new,
    );

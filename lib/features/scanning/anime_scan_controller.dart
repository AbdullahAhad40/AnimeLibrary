import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;

import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/episode_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/folder_scan_service.dart';
import '../../data/services/folder_status_service.dart';
import '../library/library_providers.dart';

/// UI-facing phase of the latest scan request for one anime.
enum AnimeScanPhase { scanning, scanned, missing, unknown, failed }

/// Latest scan state for one anime, keyed by anime id in
/// [AnimeScanController]'s state map.
@immutable
class AnimeScanSnapshot {
  const AnimeScanSnapshot({
    required this.phase,
    this.incomplete = false,
    this.videoCount,
    this.reason,
    this.errorRevision = 0,
    this.errorMessage,
  });

  final AnimeScanPhase phase;

  /// `true` when a completed scan persisted a lower-bound count because some
  /// subfolders were unreadable.
  final bool incomplete;

  /// Count returned by the latest completed scan, when available.
  final int? videoCount;

  /// Diagnostic detail from the scan result such as `timeout` or
  /// `incomplete`.
  final String? reason;

  /// Monotonically increasing identifier of a persistence failure. The detail
  /// page shows one snackbar per new revision.
  final int errorRevision;

  final String? errorMessage;
}

class _ScanRequest {
  _ScanRequest({
    required this.animeId,
    required this.folderPath,
    required this.generation,
  });

  final int animeId;

  /// Normalized folder path captured when the request was created.
  final String folderPath;
  final int generation;
  final ScanCancellationToken cancelToken = ScanCancellationToken();
  final Completer<void> completer = Completer<void>();
  bool superseded = false;
}

/// Coordinates background folder scans across the app.
///
/// A single worker scan runs at a time; further requests wait in a FIFO queue
/// with at most one entry per anime (latest path wins). Requests for the same
/// anime and path are coalesced. Requests are pinned with `ref.keepAlive()`
/// while work is pending, so navigating away from the detail page or leaving
/// the form does not cancel an in-flight scan.
///
/// Results are applied through [AnimeRepository.updateAnimeScanResult], which
/// only writes while `folder_path` still exactly matches the path that was
/// scanned, so stale results can never overwrite newer data or resurrect a
/// deleted record.
class AnimeScanController extends Notifier<Map<int, AnimeScanSnapshot>> {
  _ScanRequest? _activeRequest;
  final List<_ScanRequest> _queue = <_ScanRequest>[];
  final Map<int, int> _currentTokens = <int, int>{};
  int _nextToken = 1;
  int _errorRevisionCounter = 0;
  bool _isProcessing = false;
  bool _disposed = false;
  KeepAliveLink? _keepAlive;

  @override
  Map<int, AnimeScanSnapshot> build() {
    ref.onDispose(() {
      _disposed = true;
      _keepAlive?.close();
      _keepAlive = null;
      final active = _activeRequest;
      if (active != null) {
        active.superseded = true;
        active.cancelToken.cancel();
        _completeRequest(active);
      }
      for (final request in List<_ScanRequest>.of(_queue)) {
        request.superseded = true;
        request.cancelToken.cancel();
        _completeRequest(request);
      }
      _queue.clear();
      _currentTokens.clear();
    });
    ref.listen<AsyncValue<List<AnimeLibraryEntry>>>(
      libraryEntriesProvider,
      (previous, next) => _onEntriesChanged(next.value),
    );
    return const <int, AnimeScanSnapshot>{};
  }

  /// Requests a scan of [folderPath] for [animeId].
  ///
  /// Joins an existing active/queued request when the anime and normalized
  /// path match, supersedes requests for the same anime with a different path,
  /// and otherwise enqueues a new request. The returned future completes when
  /// this request is processed, superseded, or cancelled.
  Future<void> requestScan({required int animeId, required String folderPath}) {
    if (_disposed) {
      return Future<void>.value();
    }
    final normalized = normalizeFolderStatusPath(folderPath);
    if (normalized.isEmpty) {
      return Future<void>.value();
    }

    final active = _activeRequest;
    if (active != null &&
        !active.superseded &&
        active.animeId == animeId &&
        active.folderPath == normalized) {
      return active.completer.future;
    }
    for (final queued in _queue) {
      if (!queued.superseded &&
          queued.animeId == animeId &&
          queued.folderPath == normalized) {
        return queued.completer.future;
      }
    }

    _cancelRequestsFor(animeId);

    final request = _ScanRequest(
      animeId: animeId,
      folderPath: normalized,
      generation: _nextToken++,
    );
    _currentTokens[animeId] = request.generation;
    _queue.add(request);
    _acquireKeepAlive();
    _setSnapshot(
      animeId,
      const AnimeScanSnapshot(phase: AnimeScanPhase.scanning),
    );
    _scheduleProcessing();
    return request.completer.future;
  }

  void _scheduleProcessing() {
    if (_isProcessing || _disposed) {
      return;
    }
    _isProcessing = true;
    unawaited(_processQueue());
  }

  Future<void> _processQueue() async {
    try {
      while (!_disposed && _queue.isNotEmpty) {
        final request = _queue.removeAt(0);
        if (request.superseded) {
          _completeRequest(request);
          continue;
        }
        _activeRequest = request;
        FolderScanResult result;
        try {
          result = await ref
              .read(folderScanServiceProvider)
              .scanFolder(request.folderPath, cancelToken: request.cancelToken);
        } catch (_) {
          result = const FolderScanResult.unknown(reason: 'scan-error');
        }
        if (_activeRequest == request) {
          _activeRequest = null;
        }
        await _handleResult(request, result);
        _completeRequest(request);
      }
    } finally {
      _isProcessing = false;
      if (!_disposed && _queue.isNotEmpty) {
        _scheduleProcessing();
      }
      _releaseKeepAliveIfIdle();
    }
  }

  Future<void> _handleResult(
    _ScanRequest request,
    FolderScanResult result,
  ) async {
    if (_disposed) {
      return;
    }
    if (request.superseded ||
        _currentTokens[request.animeId] != request.generation) {
      return;
    }

    switch (result.status) {
      case FolderScanStatus.cancelled:
        if (_currentTokens[request.animeId] == request.generation) {
          _currentTokens.remove(request.animeId);
          _removeSnapshot(request.animeId);
        }
        return;
      case FolderScanStatus.missing:
        _clearOwnedState(request);
        _setSnapshot(
          request.animeId,
          const AnimeScanSnapshot(phase: AnimeScanPhase.missing),
        );
        _refreshFolderAvailability();
        return;
      case FolderScanStatus.unknown:
        _clearOwnedState(request);
        _setSnapshot(
          request.animeId,
          AnimeScanSnapshot(
            phase: AnimeScanPhase.unknown,
            reason: result.reason,
          ),
        );
        return;
      case FolderScanStatus.scanned:
        final count = result.videoCount;
        if (count == null || count < 0) {
          _clearOwnedState(request);
          _setSnapshot(
            request.animeId,
            const AnimeScanSnapshot(phase: AnimeScanPhase.unknown),
          );
          return;
        }
        bool persisted;
        var persistedCount = count;
        try {
          final files = result.files;
          if (files != null) {
            // The scanner collected individual files: synchronize episode
            // rows, groups, and the anime scan fields in one transaction.
            final outcome = await ref
                .read(episodeRepositoryProvider)
                .applyScanResult(
                  animeId: request.animeId,
                  expectedFolderPath: request.folderPath,
                  files: files,
                  scannedAt: DateTime.now().toUtc(),
                );
            persisted = outcome.applied;
            persistedCount = outcome.videoCount;
          } else {
            persisted = await ref
                .read(animeRepositoryProvider)
                .updateAnimeScanResult(
                  animeId: request.animeId,
                  expectedFolderPath: request.folderPath,
                  videoCount: count,
                  scannedAt: DateTime.now().toUtc(),
                );
          }
        } on RepositoryException catch (error) {
          _recordFailure(request, error.message);
          return;
        } catch (_) {
          _recordFailure(
            request,
            'Could not save the scan result. Please try again.',
          );
          return;
        }
        if (_disposed) {
          return;
        }
        if (!persisted) {
          // Stale result: the anime was deleted or its folder changed while
          // the scan was running. Drop silently and stop showing progress.
          _clearOwnedState(request);
          _removeSnapshot(request.animeId);
          return;
        }
        if (_currentTokens[request.animeId] != request.generation) {
          return;
        }
        _clearOwnedState(request);
        _setSnapshot(
          request.animeId,
          AnimeScanSnapshot(
            phase: AnimeScanPhase.scanned,
            videoCount: persistedCount,
            incomplete: result.incomplete,
          ),
        );
        _refreshFolderAvailability();
        return;
    }
  }

  void _recordFailure(_ScanRequest request, String message) {
    if (_disposed) {
      return;
    }
    if (request.superseded ||
        _currentTokens[request.animeId] != request.generation) {
      return;
    }
    _clearOwnedState(request);
    _setSnapshot(
      request.animeId,
      AnimeScanSnapshot(
        phase: AnimeScanPhase.failed,
        errorRevision: ++_errorRevisionCounter,
        errorMessage: message,
      ),
    );
  }

  void _clearOwnedState(_ScanRequest request) {
    if (_currentTokens[request.animeId] == request.generation) {
      _currentTokens.remove(request.animeId);
    }
  }

  void _cancelRequestsFor(int animeId) {
    final active = _activeRequest;
    if (active != null && active.animeId == animeId && !active.superseded) {
      active.superseded = true;
      active.cancelToken.cancel();
      // The processing loop observes the cancelled result and skips it; the
      // newer request owns the snapshot from here on.
    }
    final removed = _queue
        .where((request) => request.animeId == animeId)
        .toList(growable: false);
    for (final request in removed) {
      request.superseded = true;
      request.cancelToken.cancel();
      _queue.remove(request);
      _completeRequest(request);
    }
  }

  void _onEntriesChanged(List<AnimeLibraryEntry>? entries) {
    if (_disposed || entries == null) {
      return;
    }
    final pathById = <int, String>{
      for (final entry in entries)
        entry.anime.id: normalizeFolderStatusPath(entry.anime.folderPath),
    };

    final active = _activeRequest;
    if (active != null && !active.superseded) {
      final currentPath = pathById[active.animeId];
      if (currentPath == null || currentPath != active.folderPath) {
        active.superseded = true;
        active.cancelToken.cancel();
        if (_currentTokens[active.animeId] == active.generation) {
          _currentTokens.remove(active.animeId);
          _removeSnapshot(active.animeId);
        }
      }
    }

    final staleQueued = <_ScanRequest>[];
    for (final request in _queue) {
      final currentPath = pathById[request.animeId];
      if (currentPath == null || currentPath != request.folderPath) {
        staleQueued.add(request);
      }
    }
    for (final request in staleQueued) {
      request.superseded = true;
      request.cancelToken.cancel();
      _queue.remove(request);
      if (_currentTokens[request.animeId] == request.generation) {
        _currentTokens.remove(request.animeId);
        _removeSnapshot(request.animeId);
      }
      _completeRequest(request);
    }
  }

  void _refreshFolderAvailability() {
    if (_disposed) {
      return;
    }
    // Deferred so another provider is never mutated during a listener call.
    Future<void>(() {
      if (_disposed) {
        return;
      }
      unawaited(ref.read(folderAvailabilityProvider.notifier).refresh());
    });
  }

  void _setSnapshot(int animeId, AnimeScanSnapshot snapshot) {
    if (_disposed) {
      return;
    }
    state = <int, AnimeScanSnapshot>{...state, animeId: snapshot};
  }

  void _removeSnapshot(int animeId) {
    if (_disposed || !state.containsKey(animeId)) {
      return;
    }
    final next = Map<int, AnimeScanSnapshot>.of(state)..remove(animeId);
    state = next;
  }

  void _acquireKeepAlive() {
    _keepAlive ??= ref.keepAlive();
  }

  void _releaseKeepAliveIfIdle() {
    if (_activeRequest == null && _queue.isEmpty) {
      _keepAlive?.close();
      _keepAlive = null;
    }
  }

  void _completeRequest(_ScanRequest request) {
    if (!request.completer.isCompleted) {
      request.completer.complete();
    }
  }
}

final animeScanControllerProvider =
    NotifierProvider<AnimeScanController, Map<int, AnimeScanSnapshot>>(
      AnimeScanController.new,
    );

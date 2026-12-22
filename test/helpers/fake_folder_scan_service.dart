import 'dart:async';

import 'package:anime_library/data/services/folder_scan_service.dart';

/// One in-flight scan recorded by [FakeFolderScanService].
class PendingFolderScan {
  PendingFolderScan(this.folderPath, this.cancelToken);

  final String folderPath;
  final ScanCancellationToken? cancelToken;
  final Completer<FolderScanResult> completer = Completer<FolderScanResult>();
  bool completed = false;
  bool cancelledByToken = false;
}

/// Scriptable [FolderScanService] for controller and widget tests.
///
/// Every call is recorded in [scannedPaths]. Results are resolved in order:
/// 1. [queuedResults] entries are consumed one per call;
/// 2. otherwise [defaultResult], when non-null, completes the scan
///    asynchronously;
/// 3. otherwise the scan stays pending until [completeNext], [completeAt],
///    [completeForPath], or [completeAll] is called.
///
/// Cancelling a scan's token always completes its future with
/// [FolderScanResult.cancelled] (unless it already completed) so the
/// controller queue can move on to the next request.
class FakeFolderScanService implements FolderScanService {
  FakeFolderScanService({
    this.defaultResult,
    List<FolderScanResult>? queuedResults,
    this.onScan,
  }) : queuedResults = List<FolderScanResult>.of(
         queuedResults ?? const <FolderScanResult>[],
       );

  FolderScanResult? defaultResult;
  final List<FolderScanResult> queuedResults;

  /// Optional hook invoked synchronously whenever [scanFolder] is called.
  void Function(String folderPath, ScanCancellationToken? cancelToken)? onScan;

  final List<String> scannedPaths = <String>[];
  final List<PendingFolderScan> pending = <PendingFolderScan>[];
  int _activeScans = 0;
  int maxConcurrentScans = 0;

  int get callCount => scannedPaths.length;

  bool get hasPendingScan => pending.any((scan) => !scan.completed);

  List<PendingFolderScan> get activeScans => [
    for (final scan in pending)
      if (!scan.completed) scan,
  ];

  @override
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) {
    _activeScans++;
    if (_activeScans > maxConcurrentScans) {
      maxConcurrentScans = _activeScans;
    }
    scannedPaths.add(folderPath);
    final scan = PendingFolderScan(folderPath, cancelToken);
    pending.add(scan);

    cancelToken?.addListener(() {
      if (scan.completer.isCompleted) {
        return;
      }
      scan.cancelledByToken = true;
      _complete(scan, const FolderScanResult.cancelled());
    });
    onScan?.call(folderPath, cancelToken);

    if (queuedResults.isNotEmpty) {
      final result = queuedResults.removeAt(0);
      scheduleMicrotask(() => _complete(scan, result));
    } else if (defaultResult != null) {
      final result = defaultResult!;
      scheduleMicrotask(() => _complete(scan, result));
    }
    return scan.completer.future;
  }

  /// Completes the oldest scan that has not finished yet.
  void completeNext(FolderScanResult result) {
    _complete(_firstPending(), result);
  }

  /// Completes the pending scan at [index] in call order.
  void completeAt(int index, FolderScanResult result) {
    _complete(pending[index], result);
  }

  /// Completes the first pending scan whose path equals [folderPath].
  void completeForPath(String folderPath, FolderScanResult result) {
    final scan = pending.firstWhere(
      (candidate) => !candidate.completed && candidate.folderPath == folderPath,
    );
    _complete(scan, result);
  }

  /// Completes every still-pending scan with [result].
  void completeAll(FolderScanResult result) {
    for (final scan in List<PendingFolderScan>.of(pending)) {
      if (!scan.completer.isCompleted) {
        _complete(scan, result);
      }
    }
  }

  PendingFolderScan _firstPending() {
    return pending.firstWhere((scan) => !scan.completer.isCompleted);
  }

  void _complete(PendingFolderScan scan, FolderScanResult result) {
    if (scan.completer.isCompleted) {
      return;
    }
    scan.completed = true;
    _activeScans--;
    scan.completer.complete(result);
  }
}

/// Inert default used by widget tests: every scan resolves to `unknown`
/// without touching the filesystem or persisting a result.
FakeFolderScanService createDefaultTestFolderScanService() {
  return FakeFolderScanService(
    defaultResult: const FolderScanResult.unknown(reason: 'test-default'),
  );
}

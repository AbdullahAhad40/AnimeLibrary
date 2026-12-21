import 'dart:async';

import 'package:anime_library/data/services/folder_status_service.dart';

/// Returns the configured status for every requested folder.
///
/// Widget tests never touch real drives; [statusByPath] takes precedence over
/// [defaultStatus] for matching normalized paths.
class StaticFolderStatusService implements FolderStatusService {
  StaticFolderStatusService({
    this.defaultStatus = FolderAvailability.exists,
    this.statusByPath = const <String, FolderAvailability>{},
  });

  final FolderAvailability defaultStatus;
  final Map<String, FolderAvailability> statusByPath;

  @override
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  ) async {
    return <String, FolderAvailability>{
      for (final path in folderPaths)
        normalizeFolderStatusPath(path):
            statusByPath[normalizeFolderStatusPath(path)] ?? defaultStatus,
    };
  }
}

class PendingFolderCheck {
  PendingFolderCheck(this.paths, this.completer);

  final List<String> paths;
  final Completer<Map<String, FolderAvailability>> completer;
}

/// A controllable fake for single-flight, snapshot, and UI-state tests.
class ControlledFolderStatusService implements FolderStatusService {
  ControlledFolderStatusService({
    this.defaultStatus = FolderAvailability.exists,
    this.statusByPath = const <String, FolderAvailability>{},
  });

  final FolderAvailability defaultStatus;
  final Map<String, FolderAvailability> statusByPath;

  final List<PendingFolderCheck> _pending = [];
  int callCount = 0;
  int _activeChecks = 0;
  int maxConcurrentChecks = 0;

  bool get hasPendingCheck => _pending.isNotEmpty;

  @override
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  ) {
    callCount++;
    _activeChecks++;
    if (_activeChecks > maxConcurrentChecks) {
      maxConcurrentChecks = _activeChecks;
    }

    final paths = [
      for (final path in folderPaths) normalizeFolderStatusPath(path),
    ];
    final completer = Completer<Map<String, FolderAvailability>>();
    _pending.add(PendingFolderCheck(paths, completer));
    return completer.future.whenComplete(() => _activeChecks--);
  }

  /// Completes the oldest pending batch.
  void completeNext({FolderAvailability? status}) {
    final check = _pending.removeAt(0);
    check.completer.complete(_resultFor(check.paths, status));
  }

  /// Completes every pending batch, oldest first.
  void completeAll({FolderAvailability? status}) {
    while (_pending.isNotEmpty) {
      completeNext(status: status);
    }
  }

  Map<String, FolderAvailability> _resultFor(
    List<String> paths,
    FolderAvailability? status,
  ) {
    return <String, FolderAvailability>{
      for (final path in paths)
        path: statusByPath[path] ?? status ?? defaultStatus,
    };
  }
}

/// Default fake used by widget tests so no test touches real drives.
final FolderStatusService defaultTestFolderStatusService =
    StaticFolderStatusService();

import 'dart:async';
import 'dart:isolate';

import 'package:ffi/ffi.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

/// Result of a read-only folder availability check.
enum FolderAvailability { exists, missing, unknown }

/// Normalizes a folder path into the key used by the availability map.
String normalizeFolderStatusPath(String path) {
  final trimmed = path.trim();
  if (trimmed.isEmpty) {
    return '';
  }
  try {
    return p.normalize(trimmed);
  } catch (_) {
    return trimmed;
  }
}

/// Read-only, three-state folder availability checking.
///
/// A path is only [FolderAvailability.missing] when a completed probe
/// definitively established that it is not a directory. Permission failures,
/// I/O errors, disconnected roots, timeouts, and incomplete checks are
/// [FolderAvailability.unknown].
abstract interface class FolderStatusService {
  /// Returns one entry for every unique normalized path.
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  );
}

/// Runs a batch of normalized paths and returns the results that completed.
///
/// Paths absent from the returned map (including when the deadline expires)
/// are treated as unknown by [WindowsFolderStatusService].
abstract interface class FolderStatusBatchRunner {
  Future<Map<String, FolderAvailability>> run(List<String> normalizedPaths);
}

/// Production service. It normalizes/deduplicates paths, delegates the
/// bounded batch to an isolate, and fills every unchecked path with unknown.
class WindowsFolderStatusService implements FolderStatusService {
  WindowsFolderStatusService({FolderStatusBatchRunner? runner})
    : _runner = runner ?? IsolateFolderStatusBatchRunner();

  final FolderStatusBatchRunner _runner;

  @override
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  ) async {
    final invalid = <String, FolderAvailability>{};
    final paths = <String>[];
    final seen = <String>{};

    for (final rawPath in folderPaths) {
      final normalized = normalizeFolderStatusPath(rawPath);
      if (normalized.isEmpty || !p.isAbsolute(normalized)) {
        invalid[normalized] = FolderAvailability.unknown;
        continue;
      }
      if (seen.add(normalized)) {
        paths.add(normalized);
      }
    }

    Map<String, FolderAvailability> checked;
    try {
      checked = await _runner.run(paths);
    } catch (_) {
      checked = const <String, FolderAvailability>{};
    }

    final result = <String, FolderAvailability>{...invalid};
    for (final path in paths) {
      result[path] = checked[path] ?? FolderAvailability.unknown;
    }
    return Map<String, FolderAvailability>.unmodifiable(result);
  }
}

/// Signature for an isolate worker. Tests inject a top-level worker to
/// exercise timeout/teardown behavior without touching real drives.
typedef FolderWorkerEntry = void Function(Map<String, Object?> message);

/// Runs all folder probes in one background isolate, one path at a time.
///
/// The worker is killed at [deadline] and awaited before this method returns,
/// so timed-out or disconnected paths cannot leave accumulating work behind.
class IsolateFolderStatusBatchRunner implements FolderStatusBatchRunner {
  IsolateFolderStatusBatchRunner({
    this.deadline = const Duration(seconds: 10),
    FolderWorkerEntry? workerEntry,
  }) : _workerEntry = workerEntry ?? folderStatusWorkerMain;

  final Duration deadline;
  final FolderWorkerEntry _workerEntry;

  @override
  Future<Map<String, FolderAvailability>> run(
    List<String> normalizedPaths,
  ) async {
    if (normalizedPaths.isEmpty) {
      return const <String, FolderAvailability>{};
    }

    final results = <String, FolderAvailability>{};
    final receivePort = ReceivePort();
    final exitPort = ReceivePort();
    final done = Completer<Map<String, FolderAvailability>>();
    final exited = Completer<void>();
    Isolate? isolate;
    Timer? timer;
    Timer? exitGraceTimer;
    StreamSubscription<Object?>? messageSubscription;
    StreamSubscription<Object?>? exitSubscription;

    void finish() {
      if (!done.isCompleted) {
        done.complete(Map<String, FolderAvailability>.of(results));
      }
    }

    exitSubscription = exitPort.listen((_) {
      if (!exited.isCompleted) {
        exited.complete();
      }
      if (done.isCompleted) {
        return;
      }
      // The worker normally sends a final 'done' message on the result port.
      // An exit notification can arrive on a separate port before queued
      // results are delivered, so allow the event loop to drain those messages
      // before falling back to a partial snapshot (for example, a crash).
      exitGraceTimer?.cancel();
      exitGraceTimer = Timer(const Duration(milliseconds: 20), finish);
    });

    messageSubscription = receivePort.listen((message) {
      if (message is! Map) {
        return;
      }
      if (message['type'] == 'result') {
        final path = message['path'];
        final status = message['status'];
        if (path is String && status is String) {
          results[path] = FolderAvailability.values.firstWhere(
            (value) => value.name == status,
            orElse: () => FolderAvailability.unknown,
          );
        }
      } else if (message['type'] == 'done') {
        finish();
      }
    });

    try {
      isolate = await Isolate.spawn<Map<String, Object?>>(
        _workerEntry,
        <String, Object?>{
          'paths': normalizedPaths,
          'sendPort': receivePort.sendPort,
        },
        onExit: exitPort.sendPort,
        errorsAreFatal: true,
      );

      timer = Timer(deadline, () {
        if (done.isCompleted) {
          return;
        }
        isolate?.kill(priority: Isolate.immediate);
        finish();
      });

      final partial = await done.future;
      timer.cancel();

      // Do not allow a new batch to overlap a worker that is still tearing
      // down. kill() normally completes this promptly.
      await exited.future;
      return Map<String, FolderAvailability>.unmodifiable(partial);
    } catch (_) {
      isolate?.kill(priority: Isolate.immediate);
      finish();
      if (isolate != null) {
        await exited.future;
      }
      return Map<String, FolderAvailability>.unmodifiable(results);
    } finally {
      timer?.cancel();
      exitGraceTimer?.cancel();
      await messageSubscription.cancel();
      await exitSubscription.cancel();
      receivePort.close();
      exitPort.close();
    }
  }
}

/// Default worker entry point.
void folderStatusWorkerMain(Map<String, Object?> message) {
  final paths = (message['paths'] as List<Object?>).cast<String>();
  final sendPort = message['sendPort']! as SendPort;
  final probe = WindowsFolderStatusProbe();

  for (final path in paths) {
    FolderAvailability status;
    try {
      status = probe.check(path);
    } catch (_) {
      status = FolderAvailability.unknown;
    }
    sendPort.send(<String, Object?>{
      'type': 'result',
      'path': path,
      'status': status.name,
    });
  }
  sendPort.send(const <String, Object?>{'type': 'done'});
}

/// Reads attributes and error code without changing the path case or content.
typedef FolderAttributesReader = ({int attributes, int error}) Function(
  String path,
);

/// Windows metadata probe with the three-state semantics.
///
/// A not-found result is only accepted as missing after the volume root is
/// confirmed to be an accessible directory. This prevents a disconnected
/// drive from being reported as a missing anime folder.
class WindowsFolderStatusProbe {
  WindowsFolderStatusProbe({FolderAttributesReader? readAttributes})
    : _readAttributes = readAttributes ?? _readWindowsAttributes;

  static const int _invalidFileAttributes = 0xFFFFFFFF;
  static const int _fileAttributeDirectory = 0x10;

  final FolderAttributesReader _readAttributes;
  final Map<String, FolderAvailability> _rootCache = {};

  FolderAvailability check(String path) {
    final target = _readAttributes(path);
    final attributes = target.attributes;

    if (_isValidAttributes(attributes)) {
      return attributes & _fileAttributeDirectory != 0
          ? FolderAvailability.exists
          : FolderAvailability.missing;
    }

    if (target.error != ERROR_FILE_NOT_FOUND &&
        target.error != ERROR_PATH_NOT_FOUND) {
      return FolderAvailability.unknown;
    }

    final root = _volumeRoot(path);
    if (root == null) {
      return FolderAvailability.unknown;
    }

    final rootStatus = _rootCache.putIfAbsent(root, () {
      final rootResult = _readAttributes(root);
      if (_isValidAttributes(rootResult.attributes) &&
          rootResult.attributes & _fileAttributeDirectory != 0) {
        return FolderAvailability.exists;
      }
      return FolderAvailability.unknown;
    });

    return rootStatus == FolderAvailability.exists
        ? FolderAvailability.missing
        : FolderAvailability.unknown;
  }

  String? _volumeRoot(String path) {
    try {
      final root = p.rootPrefix(path);
      return root.isEmpty ? null : root;
    } catch (_) {
      return null;
    }
  }

  bool _isValidAttributes(int attributes) {
    return attributes != _invalidFileAttributes && attributes != -1;
  }
}

({int attributes, int error}) _readWindowsAttributes(String path) {
  return using((arena) {
    final result = GetFileAttributes(arena.pcwstr(path));
    return (attributes: result.value, error: result.error as int);
  });
}

final folderStatusServiceProvider = Provider<FolderStatusService>((ref) {
  return WindowsFolderStatusService();
});

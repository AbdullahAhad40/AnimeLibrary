import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/constants/video_extensions.dart';
import 'episode_models.dart';
import 'folder_status_service.dart';

/// Outcome category of one folder scan.
enum FolderScanStatus { scanned, missing, unknown, cancelled }

/// Result of scanning one anime folder.
///
/// [missing] is only produced when [WindowsFolderStatusProbe] definitively
/// reported [FolderAvailability.missing]. Disconnected drives, access-denied
/// errors, timeouts, and incomplete checks are [unknown].
class FolderScanResult {
  const FolderScanResult._({
    required this.status,
    this.videoCount,
    this.files,
    this.incomplete = false,
    this.reason,
  });

  /// A completed scan.
  ///
  /// [files] carries the discovered video files when the worker collected
  /// them. Results without [files] are count-only results used by tests and
  /// older workers.
  const FolderScanResult.scanned(
    int count, {
    bool incomplete = false,
    List<ScannedEpisodeFile>? files,
  }) : this._(
         status: FolderScanStatus.scanned,
         videoCount: count,
         files: files,
         incomplete: incomplete,
       );

  const FolderScanResult.missing() : this._(status: FolderScanStatus.missing);

  const FolderScanResult.unknown({String? reason})
    : this._(status: FolderScanStatus.unknown, reason: reason);

  const FolderScanResult.cancelled()
    : this._(status: FolderScanStatus.cancelled);

  final FolderScanStatus status;

  /// Recursive video file count; only set for [FolderScanStatus.scanned].
  final int? videoCount;

  /// Video files discovered by the scan, or `null` for count-only results.
  final List<ScannedEpisodeFile>? files;

  /// `true` when the scan finished but at least one subfolder was unreadable,
  /// so [videoCount] is a lower bound.
  final bool incomplete;

  /// Diagnostic detail such as `timeout` or `incomplete`.
  final String? reason;

  @override
  String toString() {
    return 'FolderScanResult('
        'status: ${status.name}'
        '${videoCount != null ? ', videoCount: $videoCount' : ''}'
        '${files != null ? ', files: ${files!.length}' : ''}'
        '${incomplete ? ', incomplete: true' : ''}'
        '${reason != null ? ', reason: $reason' : ''})';
  }
}

/// Cooperative cancellation for an in-flight folder scan.
///
/// The isolate runner kills the worker immediately when cancelled and awaits
/// its exit before completing with [FolderScanResult.cancelled].
class ScanCancellationToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = <void Function()>[];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    final listeners = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      try {
        listener();
      } catch (_) {
        // A failing listener must not prevent other teardown callbacks.
      }
    }
  }

  void addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return;
    }
    _listeners.add(listener);
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// Read-only recursive video counting for anime folders.
abstract interface class FolderScanService {
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  });
}

/// Signature for an isolate scan worker. Tests inject a top-level worker to
/// exercise timeout/cancellation/teardown behavior without touching disks.
typedef FolderScanWorkerEntry = void Function(Map<String, Object?> message);

/// Lists one directory without following links. Injectable for tests.
typedef FolderDirectoryLister = Stream<FileSystemEntity> Function(
  String directoryPath,
);

/// Production scan service.
///
/// Delegates the filesystem work to a bounded worker isolate (default
/// [IsolateFolderScanRunner]) and converts unexpected failures into
/// [FolderScanStatus.unknown] results so callers never crash.
class WindowsFolderScanService implements FolderScanService {
  WindowsFolderScanService({FolderScanService? runner})
    : _runner = runner ?? IsolateFolderScanRunner();

  final FolderScanService _runner;

  @override
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) async {
    try {
      return await _runner.scanFolder(folderPath, cancelToken: cancelToken);
    } catch (_) {
      return const FolderScanResult.unknown(reason: 'scan-error');
    }
  }
}

/// Performs the recursive scan in the worker isolate.
///
/// The probe (three-state availability) runs first. Traversal uses an
/// explicit stack and `Directory.list(followLinks: false)` per directory;
/// symlinks/junctions are skipped and never followed. Only `File` entities
/// with a supported video extension are collected, together with their path
/// relative to the scanned folder, first-level group key, and file size.
class FolderScanWorker {
  FolderScanWorker({
    WindowsFolderStatusProbe? probe,
    FolderDirectoryLister? listDirectory,
  }) : _probe = probe ?? WindowsFolderStatusProbe(),
       _listDirectory = listDirectory ?? _listDirectoryOnDisk;

  final WindowsFolderStatusProbe _probe;
  final FolderDirectoryLister _listDirectory;

  Future<FolderScanResult> scanFolder(String rawPath) async {
    final normalized = normalizeFolderStatusPath(rawPath);
    if (normalized.isEmpty || !p.isAbsolute(normalized)) {
      return const FolderScanResult.unknown(reason: 'invalid-path');
    }

    FolderAvailability availability;
    try {
      availability = _probe.check(normalized);
    } catch (_) {
      return const FolderScanResult.unknown(reason: 'probe-error');
    }
    switch (availability) {
      case FolderAvailability.missing:
        return const FolderScanResult.missing();
      case FolderAvailability.unknown:
        return const FolderScanResult.unknown(reason: 'unavailable');
      case FolderAvailability.exists:
        break;
    }

    final files = <ScannedEpisodeFile>[];
    var inaccessibleDirectories = 0;
    final stack = <_PendingScanDirectory>[
      _PendingScanDirectory(
        path: normalized,
        relativeSegments: const <String>[],
      ),
    ];

    while (stack.isNotEmpty) {
      final task = stack.removeLast();
      final listingRoot = task.relativeSegments.isEmpty;
      try {
        await for (final entity in _listDirectory(task.path)) {
          if (entity is File) {
            final fileName = p.basename(entity.path);
            if (isSupportedVideoFileName(fileName)) {
              final relativeSegments = <String>[
                ...task.relativeSegments,
                fileName,
              ];
              files.add(
                ScannedEpisodeFile(
                  relPath: relativeSegments.join('/'),
                  fileName: fileName,
                  fileSize: await _readFileSize(entity),
                  groupKey: task.relativeSegments.isEmpty
                      ? ''
                      : task.relativeSegments.first,
                ),
              );
            }
          } else if (entity is Directory) {
            final directoryName = p.basename(entity.path);
            stack.add(
              _PendingScanDirectory(
                path: entity.path,
                relativeSegments: <String>[
                  ...task.relativeSegments,
                  directoryName,
                ],
              ),
            );
          }
          // Link entities (symlinks, junctions) and anything else are skipped.
        }
      } catch (_) {
        if (listingRoot) {
          // The probe said the root exists but it could not be listed.
          // Re-probe to detect a folder that vanished mid-scan.
          FolderAvailability recheck;
          try {
            recheck = _probe.check(normalized);
          } catch (_) {
            recheck = FolderAvailability.unknown;
          }
          if (recheck == FolderAvailability.missing) {
            return const FolderScanResult.missing();
          }
          return const FolderScanResult.unknown(reason: 'root-unreadable');
        }
        inaccessibleDirectories++;
      }
    }

    final videoCount = files.length;
    if (inaccessibleDirectories == 0) {
      return FolderScanResult.scanned(videoCount, files: files);
    }
    if (videoCount > 0) {
      return FolderScanResult.scanned(
        videoCount,
        incomplete: true,
        files: files,
      );
    }
    // Never persist a zero count for a partially unreadable tree.
    return const FolderScanResult.unknown(reason: 'incomplete');
  }

  Future<int> _readFileSize(File file) async {
    try {
      final length = await file.length();
      return length < 0 ? 0 : length;
    } catch (_) {
      // A file that disappears mid-scan or cannot be stat'ed keeps the scan
      // usable; the next scan can correct the size.
      return 0;
    }
  }

  static Stream<FileSystemEntity> _listDirectoryOnDisk(String path) {
    return Directory(path).list(followLinks: false);
  }
}

class _PendingScanDirectory {
  const _PendingScanDirectory({
    required this.path,
    required this.relativeSegments,
  });

  final String path;
  final List<String> relativeSegments;
}

/// Runs one folder scan in a short-lived background isolate.
///
/// The worker is killed at [deadline] or when [ScanCancellationToken] is
/// cancelled and is awaited before this method returns, so no worker can
/// outlive its scan.
class IsolateFolderScanRunner implements FolderScanService {
  IsolateFolderScanRunner({
    this.deadline = const Duration(seconds: 30),
    FolderScanWorkerEntry? workerEntry,
  }) : _workerEntry = workerEntry ?? folderScanWorkerMain;

  final Duration deadline;
  final FolderScanWorkerEntry _workerEntry;

  @override
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      return const FolderScanResult.cancelled();
    }
    final normalized = normalizeFolderStatusPath(folderPath);
    if (normalized.isEmpty || !p.isAbsolute(normalized)) {
      return const FolderScanResult.unknown(reason: 'invalid-path');
    }

    final receivePort = ReceivePort();
    final exitPort = ReceivePort();
    final done = Completer<FolderScanResult>();
    final exited = Completer<void>();
    Isolate? isolate;
    Timer? timer;
    Timer? exitGraceTimer;
    StreamSubscription<Object?>? messageSubscription;
    StreamSubscription<Object?>? exitSubscription;
    var killedForCancellation = false;
    var killedForTimeout = false;
    void Function()? cancelListener;

    void finish(FolderScanResult result) {
      if (!done.isCompleted) {
        done.complete(result);
      }
    }

    exitSubscription = exitPort.listen((_) {
      if (!exited.isCompleted) {
        exited.complete();
      }
      if (done.isCompleted) {
        return;
      }
      // The worker normally sends a 'result' message before exiting. Allow
      // queued port messages to drain before falling back to a teardown result.
      exitGraceTimer?.cancel();
      exitGraceTimer = Timer(const Duration(milliseconds: 20), () {
        if (killedForCancellation) {
          finish(const FolderScanResult.cancelled());
        } else if (killedForTimeout) {
          finish(const FolderScanResult.unknown(reason: 'timeout'));
        } else {
          finish(const FolderScanResult.unknown(reason: 'isolate-exited'));
        }
      });
    });

    messageSubscription = receivePort.listen((message) {
      if (message is! Map) {
        return;
      }
      if (message['type'] == 'result') {
        finish(_resultFromMessage(message));
      }
    });

    cancelListener = () {
      if (done.isCompleted) {
        return;
      }
      killedForCancellation = true;
      isolate?.kill(priority: Isolate.immediate);
      // The exit listener completes with cancelled once the worker has exited.
    };
    cancelToken?.addListener(cancelListener);

    try {
      isolate = await Isolate.spawn<Map<String, Object?>>(
        _workerEntry,
        <String, Object?>{'path': normalized, 'sendPort': receivePort.sendPort},
        onExit: exitPort.sendPort,
        errorsAreFatal: true,
      );

      if (cancelToken?.isCancelled ?? false) {
        // Cancelled while the isolate was still spawning.
        killedForCancellation = true;
        isolate.kill(priority: Isolate.immediate);
      }

      timer = Timer(deadline, () {
        if (done.isCompleted) {
          return;
        }
        killedForTimeout = true;
        isolate?.kill(priority: Isolate.immediate);
      });

      final result = await done.future;
      timer.cancel();
      await exited.future;
      return result;
    } catch (_) {
      isolate?.kill(priority: Isolate.immediate);
      finish(const FolderScanResult.unknown(reason: 'isolate-error'));
      final result = await done.future;
      if (isolate != null) {
        await exited.future;
      }
      return result;
    } finally {
      timer?.cancel();
      exitGraceTimer?.cancel();
      cancelToken?.removeListener(cancelListener);
      await messageSubscription.cancel();
      await exitSubscription.cancel();
      receivePort.close();
      exitPort.close();
    }
  }

  static FolderScanResult _resultFromMessage(Map<Object?, Object?> message) {
    final statusName = message['status'];
    final status = FolderScanStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => FolderScanStatus.unknown,
    );
    switch (status) {
      case FolderScanStatus.scanned:
        final count = message['videoCount'];
        if (count is int && count >= 0) {
          final parsedFiles = _filesFromMessage(message['files']);
          if (!parsedFiles.valid) {
            return const FolderScanResult.unknown(reason: 'invalid-result');
          }
          final files = parsedFiles.files;
          if (files != null && files.length != count) {
            return const FolderScanResult.unknown(reason: 'invalid-result');
          }
          return FolderScanResult.scanned(
            count,
            incomplete: message['incomplete'] == true,
            files: files,
          );
        }
        return const FolderScanResult.unknown(reason: 'invalid-result');
      case FolderScanStatus.missing:
        return const FolderScanResult.missing();
      case FolderScanStatus.cancelled:
        return const FolderScanResult.cancelled();
      case FolderScanStatus.unknown:
        final reason = message['reason'];
        return FolderScanResult.unknown(
          reason: reason is String ? reason : null,
        );
    }
  }

  /// Parses the optional `files` payload of a worker message.
  static _ParsedScanFiles _filesFromMessage(Object? rawFiles) {
    if (rawFiles == null) {
      return const _ParsedScanFiles.valid(null);
    }
    if (rawFiles is! List) {
      return const _ParsedScanFiles.invalid();
    }
    final files = <ScannedEpisodeFile>[];
    for (final raw in rawFiles) {
      if (raw is! Map) {
        return const _ParsedScanFiles.invalid();
      }
      final relPath = raw['relPath'];
      final fileName = raw['fileName'];
      final fileSize = raw['fileSize'];
      final groupKey = raw['groupKey'];
      if (relPath is! String ||
          relPath.isEmpty ||
          fileName is! String ||
          fileName.isEmpty ||
          fileSize is! int ||
          fileSize < 0 ||
          groupKey is! String) {
        return const _ParsedScanFiles.invalid();
      }
      files.add(
        ScannedEpisodeFile(
          relPath: relPath,
          fileName: fileName,
          fileSize: fileSize,
          groupKey: groupKey,
        ),
      );
    }
    return _ParsedScanFiles.valid(List<ScannedEpisodeFile>.unmodifiable(files));
  }
}

class _ParsedScanFiles {
  const _ParsedScanFiles.valid(this.files) : valid = true;
  const _ParsedScanFiles.invalid() : files = null, valid = false;

  final List<ScannedEpisodeFile>? files;
  final bool valid;
}

/// Default worker entry point for one folder scan.
void folderScanWorkerMain(Map<String, Object?> message) {
  final path = message['path']! as String;
  final sendPort = message['sendPort']! as SendPort;
  unawaited(_runFolderScanWorker(path, sendPort));
}

Future<void> _runFolderScanWorker(String path, SendPort sendPort) async {
  FolderScanResult result;
  try {
    result = await FolderScanWorker().scanFolder(path);
  } catch (_) {
    result = const FolderScanResult.unknown(reason: 'worker-error');
  }
  sendPort.send(<String, Object?>{
    'type': 'result',
    'status': result.status.name,
    'videoCount': result.videoCount,
    'incomplete': result.incomplete,
    'files': result.files == null
        ? null
        : <Map<String, Object?>>[
            for (final file in result.files!)
              <String, Object?>{
                'relPath': file.relPath,
                'fileName': file.fileName,
                'fileSize': file.fileSize,
                'groupKey': file.groupKey,
              },
          ],
    'reason': result.reason,
  });
}

final folderScanServiceProvider = Provider<FolderScanService>((ref) {
  return WindowsFolderScanService();
});

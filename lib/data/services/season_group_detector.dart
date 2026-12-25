import 'dart:async';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import 'folder_scan_service.dart';
import 'folder_status_service.dart';
import 'natural_sort.dart';

/// One season group found under an anime folder before it is saved.
class DetectedGroup {
  const DetectedGroup({required this.groupKey, required this.videoCount});

  /// First-level subfolder name, or `''` for files directly in the folder
  /// (shown as "Main").
  final String groupKey;

  /// Number of supported video files assigned to the group.
  final int videoCount;

  @override
  bool operator ==(Object other) {
    return other is DetectedGroup &&
        other.groupKey == groupKey &&
        other.videoCount == videoCount;
  }

  @override
  int get hashCode => Object.hash(groupKey, videoCount);

  @override
  String toString() => 'DetectedGroup($groupKey, videos: $videoCount)';
}

/// Read-only season group detection for the Add/Edit form.
abstract interface class SeasonGroupDetector {
  Future<List<DetectedGroup>> detectGroups(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  });
}

/// Detects the season groups of [folderPath] using the production isolate
/// detector.
Future<List<DetectedGroup>> detectGroups(
  String folderPath, {
  ScanCancellationToken? cancelToken,
}) {
  return IsolateSeasonGroupDetector().detectGroups(
    folderPath,
    cancelToken: cancelToken,
  );
}

/// Signature for an isolate detection worker. Tests inject a top-level worker
/// to exercise timeout, error, and teardown behavior without touching disks.
typedef SeasonGroupWorkerEntry = void Function(Map<String, Object?> message);

/// Builds the ordered group list from a completed scanner result.
///
/// Group keys are the ones assigned by [FolderScanWorker] so the scanner
/// remains the single implementation of the grouping rule. Main (`''`) is
/// first, then groups in natural order, matching the season chips.
List<DetectedGroup> detectedGroupsFromScan(FolderScanResult result) {
  if (result.status != FolderScanStatus.scanned) {
    return const <DetectedGroup>[];
  }
  final files = result.files;
  if (files == null || files.isEmpty) {
    return const <DetectedGroup>[];
  }
  final counts = <String, int>{};
  for (final file in files) {
    counts.update(file.groupKey, (count) => count + 1, ifAbsent: () => 1);
  }
  final keys = counts.keys.toList()..sort(compareEpisodeGroupKeys);
  return List<DetectedGroup>.unmodifiable([
    for (final key in keys)
      DetectedGroup(groupKey: key, videoCount: counts[key]!),
  ]);
}

/// Runs one season group detection in a short-lived background isolate.
///
/// The worker is killed at [deadline] or when the [ScanCancellationToken] is
/// cancelled and is awaited before this method returns. Failures and
/// cancellations resolve to an empty list so the form simply hides the season
/// section.
class IsolateSeasonGroupDetector implements SeasonGroupDetector {
  IsolateSeasonGroupDetector({
    this.deadline = const Duration(seconds: 30),
    SeasonGroupWorkerEntry? workerEntry,
  }) : _workerEntry = workerEntry ?? seasonGroupWorkerMain;

  final Duration deadline;
  final SeasonGroupWorkerEntry _workerEntry;

  @override
  Future<List<DetectedGroup>> detectGroups(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      return const <DetectedGroup>[];
    }
    final normalized = normalizeFolderStatusPath(folderPath);
    if (normalized.isEmpty || !p.isAbsolute(normalized)) {
      return const <DetectedGroup>[];
    }

    final receivePort = ReceivePort();
    final exitPort = ReceivePort();
    final done = Completer<List<DetectedGroup>>();
    final exited = Completer<void>();
    Isolate? isolate;
    Timer? timer;
    Timer? exitGraceTimer;
    StreamSubscription<Object?>? messageSubscription;
    StreamSubscription<Object?>? exitSubscription;
    void Function()? cancelListener;

    void finish(List<DetectedGroup> groups) {
      if (!done.isCompleted) {
        done.complete(groups);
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
      // queued port messages to drain before falling back to an empty result.
      exitGraceTimer?.cancel();
      exitGraceTimer = Timer(
        const Duration(milliseconds: 20),
        () => finish(const <DetectedGroup>[]),
      );
    });

    messageSubscription = receivePort.listen((message) {
      if (message is! Map) {
        return;
      }
      if (message['type'] == 'result') {
        finish(_groupsFromMessage(message));
      }
    });

    cancelListener = () {
      if (done.isCompleted) {
        return;
      }
      isolate?.kill(priority: Isolate.immediate);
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
        isolate.kill(priority: Isolate.immediate);
      }

      timer = Timer(deadline, () {
        if (done.isCompleted) {
          return;
        }
        isolate?.kill(priority: Isolate.immediate);
      });

      final groups = await done.future;
      timer.cancel();
      await exited.future;
      return groups;
    } catch (_) {
      isolate?.kill(priority: Isolate.immediate);
      finish(const <DetectedGroup>[]);
      final groups = await done.future;
      if (isolate != null) {
        await exited.future;
      }
      return groups;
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

  static List<DetectedGroup> _groupsFromMessage(Map<Object?, Object?> message) {
    final rawGroups = message['groups'];
    if (rawGroups is! List) {
      return const <DetectedGroup>[];
    }
    final groups = <DetectedGroup>[];
    for (final raw in rawGroups) {
      if (raw is! Map) {
        return const <DetectedGroup>[];
      }
      final groupKey = raw['groupKey'];
      final videoCount = raw['videoCount'];
      if (groupKey is! String || videoCount is! int || videoCount < 0) {
        return const <DetectedGroup>[];
      }
      groups.add(DetectedGroup(groupKey: groupKey, videoCount: videoCount));
    }
    return List<DetectedGroup>.unmodifiable(groups);
  }
}

/// Default worker entry point for one season group detection.
void seasonGroupWorkerMain(Map<String, Object?> message) {
  final path = message['path']! as String;
  final sendPort = message['sendPort']! as SendPort;
  unawaited(_runSeasonGroupWorker(path, sendPort));
}

Future<void> _runSeasonGroupWorker(String path, SendPort sendPort) async {
  List<DetectedGroup> groups;
  try {
    final result = await FolderScanWorker().scanFolder(path);
    groups = detectedGroupsFromScan(result);
  } catch (_) {
    groups = const <DetectedGroup>[];
  }
  sendPort.send(<String, Object?>{
    'type': 'result',
    'groups': <Map<String, Object?>>[
      for (final group in groups)
        <String, Object?>{
          'groupKey': group.groupKey,
          'videoCount': group.videoCount,
        },
    ],
  });
}

final seasonGroupDetectorProvider = Provider<SeasonGroupDetector>((ref) {
  return IsolateSeasonGroupDetector();
});

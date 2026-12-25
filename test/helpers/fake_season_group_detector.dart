import 'package:anime_library/data/services/folder_scan_service.dart';
import 'package:anime_library/data/services/season_group_detector.dart';

/// Controllable in-memory season group detector for widget tests.
///
/// Returns the groups registered for the requested path, or [defaultGroups]
/// when the path has no entry.
class FakeSeasonGroupDetector implements SeasonGroupDetector {
  FakeSeasonGroupDetector({
    Map<String, List<DetectedGroup>>? groupsByPath,
    this.defaultGroups = const <DetectedGroup>[],
  }) : groupsByPath = <String, List<DetectedGroup>>{...?groupsByPath};

  final Map<String, List<DetectedGroup>> groupsByPath;
  final List<DetectedGroup> defaultGroups;

  /// When set, detection waits for this future before returning its groups.
  Future<List<DetectedGroup>>? pending;

  final List<String> requestedPaths = <String>[];
  final List<ScanCancellationToken?> cancelTokens = <ScanCancellationToken?>[];

  int get callCount => requestedPaths.length;

  @override
  Future<List<DetectedGroup>> detectGroups(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  }) async {
    requestedPaths.add(folderPath);
    cancelTokens.add(cancelToken);
    final blocker = pending;
    if (blocker != null) {
      return blocker;
    }
    return groupsByPath[folderPath] ?? defaultGroups;
  }
}

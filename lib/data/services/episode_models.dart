/// One video file discovered during a folder scan.
///
/// Paths are relative to the anime folder and always use forward slashes so
/// stored values are identical on every platform and remain valid when the
/// anime folder is re-linked.
class ScannedEpisodeFile {
  const ScannedEpisodeFile({
    required this.relPath,
    required this.fileName,
    required this.fileSize,
    required this.groupKey,
  });

  /// Path relative to the anime folder, using forward slashes.
  final String relPath;

  /// File name including extension.
  final String fileName;

  /// File size in bytes, or `0` when the size could not be read.
  final int fileSize;

  /// First-level subfolder name, or `''` for files directly in the root.
  final String groupKey;

  /// Key used for case-insensitive matching of relative paths.
  String get relPathKey => normalizeEpisodeRelPathKey(relPath);

  @override
  String toString() {
    return 'ScannedEpisodeFile($relPath, size: $fileSize, group: $groupKey)';
  }
}

/// Normalizes a relative path for comparisons: forward slashes, lower case.
String normalizeEpisodeRelPathKey(String relPath) {
  return relPath.replaceAll('\\', '/').toLowerCase();
}

/// Summary of one episode synchronization pass.
class EpisodeSyncOutcome {
  const EpisodeSyncOutcome({
    required this.applied,
    this.videoCount = 0,
    this.added = 0,
    this.renamed = 0,
    this.markedMissing = 0,
    this.restored = 0,
  });

  /// `false` when the anime was deleted or its folder changed while the scan
  /// was running. Nothing is written in that case.
  const EpisodeSyncOutcome.stale()
    : applied = false,
      videoCount = 0,
      added = 0,
      renamed = 0,
      markedMissing = 0,
      restored = 0;

  final bool applied;

  /// Number of episodes that exist on disk and are not extras.
  final int videoCount;
  final int added;
  final int renamed;
  final int markedMissing;
  final int restored;

  @override
  String toString() {
    return 'EpisodeSyncOutcome(applied: $applied, videoCount: $videoCount, '
        'added: $added, renamed: $renamed, markedMissing: $markedMissing, '
        'restored: $restored)';
  }
}

/// In-memory copy of one episode's watch state, used to undo bulk actions.
class EpisodeProgressSnapshot {
  const EpisodeProgressSnapshot({
    required this.episodeId,
    required this.animeId,
    required this.isWatched,
    required this.positionMs,
  });

  final int episodeId;
  final int animeId;
  final bool isWatched;
  final int positionMs;
}

/// Summary of one transactional episode watch-state operation.
class EpisodeBulkResult {
  const EpisodeBulkResult({
    required this.changedCount,
    this.previousStates = const <EpisodeProgressSnapshot>[],
    this.animeWatchStatus,
  });

  /// Number of episode rows that actually changed.
  final int changedCount;

  /// States captured before the change so the UI can restore them for Undo.
  final List<EpisodeProgressSnapshot> previousStates;

  /// New automatic watch status of the anime, or `null` when it did not change.
  final String? animeWatchStatus;
}

/// Result of persisting one player progress save.
class EpisodeProgressResult {
  const EpisodeProgressResult({
    required this.episodeId,
    required this.isWatched,
    required this.becameWatched,
    this.animeWatchStatus,
  });

  final int episodeId;
  final bool isWatched;

  /// `true` exactly on the save that flipped the episode to watched.
  final bool becameWatched;

  /// New automatic watch status of the anime, or `null` when unchanged.
  final String? animeWatchStatus;
}

/// Watched and total episode counts for one anime.
///
/// Only available (non-missing, non-extra) episodes are counted so progress
/// chips and headers always agree.
class EpisodeCounts {
  const EpisodeCounts({required this.watched, required this.total});

  static const EpisodeCounts empty = EpisodeCounts(watched: 0, total: 0);

  final int watched;
  final int total;

  bool get hasEpisodes => total > 0;

  @override
  bool operator ==(Object other) {
    return other is EpisodeCounts &&
        other.watched == watched &&
        other.total == total;
  }

  @override
  int get hashCode => Object.hash(watched, total);

  @override
  String toString() => 'EpisodeCounts($watched/$total)';
}

import 'package:flutter/painting.dart' show BoxFit;
import 'package:path/path.dart' as p;

/// Player rules that do not depend on the UI or on the playback engine.
///
/// Keeping them as plain functions makes them easy to test and easy to read.

/// How long an in-progress episode must have been played before it resumes.
const Duration resumeMinimumPosition = Duration(seconds: 5);

/// How often the player saves progress while playing.
const Duration progressAutosaveInterval = Duration(seconds: 5);

/// How long the player controls stay visible without mouse movement.
const Duration controlsHideDelay = Duration(seconds: 3);

/// How long the automatic "Next episode" countdown waits.
const Duration autoplayCountdownDuration = Duration(seconds: 5);

/// Playback speeds offered in the speed menu.
const List<double> playbackSpeeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

/// Why the player could not show an episode.
enum PlayerFailureKind {
  /// The episode row or its anime is no longer in the database.
  episodeMissing,

  /// The video file does not exist on disk any more.
  notFound,

  /// The engine could not open or decode the file.
  unplayable,
}

/// How the video is fitted into the window.
enum PlayerAspectMode {
  /// Show the whole frame with black bars (`BoxFit.contain`).
  fit('Fit'),

  /// Fill the window and crop the edges (`BoxFit.cover`).
  fill('Fill'),

  /// Stretch the frame to the window (`BoxFit.fill`).
  stretch('Stretch');

  const PlayerAspectMode(this.label);

  final String label;

  BoxFit get boxFit => switch (this) {
    PlayerAspectMode.fit => BoxFit.contain,
    PlayerAspectMode.fill => BoxFit.cover,
    PlayerAspectMode.stretch => BoxFit.fill,
  };
}

/// Returns where playback should start for an episode, or `null` to start at
/// the beginning.
///
/// Watched episodes always restart from 0:00, and short positions below
/// [resumeMinimumPosition] are ignored so a quick accidental open does not
/// leave a stray "Continue from 0:03" state.
Duration? resumeStartFor({required bool isWatched, required int positionMs}) {
  if (isWatched || positionMs < resumeMinimumPosition.inMilliseconds) {
    return null;
  }
  return Duration(milliseconds: positionMs);
}

/// Formats a playback time as `mm:ss`, or `h:mm:ss` when an hour or more.
String formatPlaybackTime(Duration value) {
  final totalSeconds = value.isNegative ? 0 : value.inSeconds;
  final hours = totalSeconds ~/ 3600;
  final minutes = (totalSeconds % 3600) ~/ 60;
  final seconds = totalSeconds % 60;
  String two(int part) => part.toString().padLeft(2, '0');
  if (hours > 0) {
    return '$hours:${two(minutes)}:${two(seconds)}';
  }
  return '${two(minutes)}:${two(seconds)}';
}

/// Formats the time left until the end, for example `-05:48`.
String formatRemainingTime(Duration position, Duration duration) {
  final remaining = duration - position;
  return '-${formatPlaybackTime(remaining.isNegative ? Duration.zero : remaining)}';
}

/// Formats a playback rate such as `1.25x` (no trailing `.0`).
String formatPlaybackRate(double rate) {
  final text = rate == rate.roundToDouble()
      ? rate.toStringAsFixed(0)
      : rate.toString();
  return '${text}x';
}

/// Returns the next speed in [playbackSpeeds] in [direction] (+1 or -1).
///
/// The result is clamped to the lowest and highest offered speed.
double stepPlaybackRate(double current, int direction) {
  if (direction > 0) {
    for (final speed in playbackSpeeds) {
      if (speed > current + 0.001) {
        return speed;
      }
    }
    return playbackSpeeds.last;
  }
  for (final speed in playbackSpeeds.reversed) {
    if (speed < current - 0.001) {
      return speed;
    }
  }
  return playbackSpeeds.first;
}

/// Progress of the current episode from 0.0 to 1.0.
double playbackProgress(Duration position, Duration duration) {
  if (duration <= Duration.zero) {
    return 0;
  }
  final fraction = position.inMilliseconds / duration.inMilliseconds;
  return fraction.clamp(0.0, 1.0);
}

/// Joins an anime folder and a stored relative episode path into a file path.
///
/// Relative paths are always stored with forward slashes (for example
/// `Season 2/episode01.mp4`); this converts them to the native separator
/// without ever touching the file.
String episodeAbsolutePath(String folderPath, String relPath) {
  final normalized = relPath.replaceAll('\\', '/');
  final segments = normalized
      .split('/')
      .where((segment) => segment.isNotEmpty)
      .toList();
  return p.joinAll(<String>[folderPath, ...segments]);
}

/// Returns a readable label for an audio or subtitle track.
String describeTrack({
  required String? title,
  required String? language,
  required int index,
}) {
  final parts = <String>[];
  final trimmedTitle = title?.trim() ?? '';
  if (trimmedTitle.isNotEmpty) {
    parts.add(trimmedTitle);
  }
  final trimmedLanguage = language?.trim() ?? '';
  if (trimmedLanguage.isNotEmpty) {
    parts.add(trimmedLanguage);
  }
  if (parts.isEmpty) {
    return 'Track ${index + 1}';
  }
  return parts.join(' · ');
}

/// True when a track id refers to mpv's placeholder tracks (`auto` / `no`).
bool isPlaceholderTrackId(String id) => id == 'auto' || id == 'no';

/// True when [language] matches one of the preferred language tags.
///
/// For example `jpn` matches `jpn`, `ja` and `japanese`.
bool languageMatches(String? language, String preferred) {
  final value = language?.trim().toLowerCase() ?? '';
  if (value.isEmpty) {
    return false;
  }
  final target = preferred.trim().toLowerCase();
  if (target.isEmpty) {
    return false;
  }
  if (value == target) {
    return true;
  }
  // Common three-letter to two-letter pairs and English names.
  const aliases = <String, List<String>>{
    'jpn': <String>['ja', 'jp', 'japanese'],
    'eng': <String>['en', 'english'],
  };
  final extra = aliases[target] ?? const <String>[];
  return extra.contains(value);
}

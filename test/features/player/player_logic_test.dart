import 'package:anime_library/data/services/app_settings.dart';
import 'package:anime_library/features/player/player_logic.dart';
import 'package:flutter/painting.dart' show BoxFit;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  group('resumeStartFor', () {
    test('resumes an in-progress episode from its saved position', () {
      expect(
        resumeStartFor(isWatched: false, positionMs: 60000),
        const Duration(minutes: 1),
      );
    });

    test('restarts watched episodes from the beginning', () {
      expect(resumeStartFor(isWatched: true, positionMs: 60000), isNull);
    });

    test('ignores positions shorter than five seconds', () {
      expect(resumeStartFor(isWatched: false, positionMs: 4999), isNull);
      expect(
        resumeStartFor(isWatched: false, positionMs: 5000),
        const Duration(seconds: 5),
      );
      expect(resumeStartFor(isWatched: false, positionMs: 0), isNull);
    });
  });

  group('time and speed formatting', () {
    test('formats playback time as mm:ss and h:mm:ss', () {
      expect(formatPlaybackTime(Duration.zero), '00:00');
      expect(formatPlaybackTime(const Duration(seconds: 65)), '01:05');
      expect(
        formatPlaybackTime(const Duration(minutes: 18, seconds: 22)),
        '18:22',
      );
      expect(
        formatPlaybackTime(const Duration(hours: 1, minutes: 1, seconds: 2)),
        '1:01:02',
      );
      expect(formatPlaybackTime(const Duration(seconds: -5)), '00:00');
    });

    test('formats remaining time with a leading minus', () {
      expect(
        formatRemainingTime(
          const Duration(seconds: 30),
          const Duration(minutes: 10),
        ),
        '-09:30',
      );
      expect(
        formatRemainingTime(
          const Duration(minutes: 11),
          const Duration(minutes: 10),
        ),
        '-00:00',
      );
    });

    test('formats playback rate without a trailing .0', () {
      expect(formatPlaybackRate(1.0), '1x');
      expect(formatPlaybackRate(1.25), '1.25x');
      expect(formatPlaybackRate(0.75), '0.75x');
      expect(formatPlaybackRate(2.0), '2x');
    });

    test('steps through the offered speeds and clamps at the ends', () {
      expect(stepPlaybackRate(1.0, 1), 1.25);
      expect(stepPlaybackRate(1.0, -1), 0.75);
      expect(stepPlaybackRate(0.6, 1), 0.75);
      expect(stepPlaybackRate(0.6, -1), 0.5);
      expect(stepPlaybackRate(2.0, 1), 2.0);
      expect(stepPlaybackRate(0.5, -1), 0.5);
    });

    test('offers speeds from half to double speed', () {
      expect(playbackSpeeds.first, 0.5);
      expect(playbackSpeeds.last, 2.0);
      expect(playbackSpeeds, contains(1.0));
    });
  });

  group('playbackProgress', () {
    test('returns the played fraction between 0 and 1', () {
      expect(
        playbackProgress(
          const Duration(seconds: 300),
          const Duration(seconds: 600),
        ),
        0.5,
      );
      expect(
        playbackProgress(Duration.zero, const Duration(seconds: 600)),
        0.0,
      );
      expect(
        playbackProgress(
          const Duration(seconds: 700),
          const Duration(seconds: 600),
        ),
        1.0,
      );
    });

    test('returns zero when the duration is unknown', () {
      expect(playbackProgress(const Duration(seconds: 30), Duration.zero), 0.0);
    });
  });

  group('PlayerAspectMode', () {
    test('maps every mode to a label and a BoxFit', () {
      expect(PlayerAspectMode.fit.label, 'Fit');
      expect(PlayerAspectMode.fill.label, 'Fill');
      expect(PlayerAspectMode.stretch.label, 'Stretch');
      expect(PlayerAspectMode.fit.boxFit, BoxFit.contain);
      expect(PlayerAspectMode.fill.boxFit, BoxFit.cover);
      expect(PlayerAspectMode.stretch.boxFit, BoxFit.fill);
    });
  });

  group('episodeAbsolutePath', () {
    test('joins the anime folder and a forward-slash relative path', () {
      final folder = p.join('C:\\', 'Anime', 'Show');
      expect(
        episodeAbsolutePath(folder, 'Season 2/episode01.mp4'),
        p.join(folder, 'Season 2', 'episode01.mp4'),
      );
    });

    test('accepts backslash relative paths and root files', () {
      final folder = p.join('C:\\', 'Anime', 'Show');
      expect(
        episodeAbsolutePath(folder, 'Season 2\\episode01.mp4'),
        p.join(folder, 'Season 2', 'episode01.mp4'),
      );
      expect(
        episodeAbsolutePath(folder, 'episode01.mp4'),
        p.join(folder, 'episode01.mp4'),
      );
    });
  });

  group('track helpers', () {
    test('describes a track with its title and language', () {
      expect(
        describeTrack(title: 'Japanese', language: 'jpn', index: 0),
        'Japanese · jpn',
      );
      expect(
        describeTrack(title: 'Commentary', language: null, index: 1),
        'Commentary',
      );
      expect(describeTrack(title: null, language: 'ja', index: 0), 'ja');
      expect(describeTrack(title: '  ', language: '', index: 2), 'Track 3');
    });

    test('detects mpv placeholder track ids', () {
      expect(isPlaceholderTrackId('auto'), isTrue);
      expect(isPlaceholderTrackId('no'), isTrue);
      expect(isPlaceholderTrackId('1'), isFalse);
      expect(isPlaceholderTrackId('eng'), isFalse);
    });

    test('matches preferred languages and common aliases', () {
      expect(languageMatches('jpn', 'jpn'), isTrue);
      expect(languageMatches('ja', 'jpn'), isTrue);
      expect(languageMatches('Japanese', 'jpn'), isTrue);
      expect(languageMatches('eng', 'jpn'), isFalse);
      expect(languageMatches('eng', 'eng'), isTrue);
      expect(languageMatches('en', 'eng'), isTrue);
      expect(languageMatches('english', 'eng'), isTrue);
      expect(languageMatches(null, 'jpn'), isFalse);
      expect(languageMatches('', 'jpn'), isFalse);
      expect(languageMatches('jpn', ''), isFalse);
    });
  });

  group('player defaults', () {
    test('match the extension plan timings', () {
      expect(progressAutosaveInterval, const Duration(seconds: 5));
      expect(controlsHideDelay, const Duration(seconds: 3));
      expect(autoplayCountdownDuration, const Duration(seconds: 5));
      expect(AppSettingsDefaults.seekStepSeconds, 10);
      expect(AppSettingsDefaults.skipOpeningSeconds, 90);
      expect(AppSettingsDefaults.preferredAudioLanguage, 'jpn');
      expect(AppSettingsDefaults.preferredSubtitleLanguage, 'eng');
    });
  });
}

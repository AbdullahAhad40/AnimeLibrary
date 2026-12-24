import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Track, Tracks;

import '../../../data/services/app_settings.dart';
import '../player_logic.dart';

/// Auto-hiding controls drawn on top of the video.
///
/// The page owns all playback state; this widget is stateless and reports
/// every user action through callbacks, which keeps the playback rules in
/// one place.
class PlayerControlsOverlay extends StatelessWidget {
  const PlayerControlsOverlay({
    super.key,
    required this.visible,
    required this.episodeTitle,
    required this.subtitle,
    required this.playing,
    required this.completed,
    required this.position,
    required this.duration,
    required this.dragPositionMs,
    required this.rate,
    required this.aspectMode,
    required this.volume,
    required this.muted,
    required this.tracks,
    required this.track,
    required this.fullscreen,
    required this.hasPrevious,
    required this.hasNext,
    required this.onBack,
    required this.onPlayPause,
    required this.onPrevious,
    required this.onNext,
    required this.onSeekStart,
    required this.onSeekChanged,
    required this.onSeekEnd,
    required this.onRateChanged,
    required this.onAspectChanged,
    required this.onVolumeChanged,
    required this.onVolumeChangeEnd,
    required this.onToggleMute,
    required this.onAudioTrackSelected,
    required this.onSubtitleTrackSelected,
    required this.onSkipForward,
    required this.onToggleFullscreen,
  });

  final bool visible;
  final String episodeTitle;
  final String subtitle;
  final bool playing;
  final bool completed;
  final Duration position;
  final Duration duration;

  /// Non-null while the user drags the seek bar.
  final double? dragPositionMs;

  final double rate;
  final PlayerAspectMode aspectMode;
  final double volume;
  final bool muted;
  final Tracks tracks;
  final Track track;
  final bool fullscreen;
  final bool hasPrevious;
  final bool hasNext;

  final VoidCallback onBack;
  final VoidCallback onPlayPause;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final ValueChanged<double> onSeekStart;
  final ValueChanged<double> onSeekChanged;
  final ValueChanged<double> onSeekEnd;
  final ValueChanged<double> onRateChanged;
  final ValueChanged<PlayerAspectMode> onAspectChanged;
  final ValueChanged<double> onVolumeChanged;
  final ValueChanged<double> onVolumeChangeEnd;
  final VoidCallback onToggleMute;
  final ValueChanged<AudioTrack> onAudioTrackSelected;
  final ValueChanged<SubtitleTrack> onSubtitleTrackSelected;
  final VoidCallback onSkipForward;
  final VoidCallback onToggleFullscreen;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedOpacity(
        opacity: visible ? 1 : 0,
        duration: const Duration(milliseconds: 180),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(alignment: Alignment.topCenter, child: _buildTopBar(context)),
            Center(child: _buildCenterControls()),
            Align(
              alignment: Alignment.bottomCenter,
              child: _buildBottomBar(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 16, 24),
          child: Row(
            children: [
              IconButton(
                key: const Key('player-back'),
                tooltip: 'Back',
                onPressed: onBack,
                color: Colors.white,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      episodeTitle,
                      key: const Key('player-title'),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      key: const Key('player-subtitle'),
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: Colors.white70),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCenterControls() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          key: const Key('player-previous'),
          tooltip: 'Previous episode',
          iconSize: 40,
          color: Colors.white,
          disabledColor: Colors.white24,
          onPressed: hasPrevious ? onPrevious : null,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        const SizedBox(width: 20),
        IconButton(
          key: const Key('player-play-pause'),
          tooltip: playing ? 'Pause' : 'Play',
          iconSize: 48,
          color: Colors.white,
          style: IconButton.styleFrom(
            backgroundColor: const Color(0x99000000),
            padding: const EdgeInsets.all(16),
          ),
          onPressed: onPlayPause,
          icon: Icon(
            completed
                ? Icons.replay_rounded
                : (playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
          ),
        ),
        const SizedBox(width: 20),
        IconButton(
          key: const Key('player-next'),
          tooltip: 'Next episode',
          iconSize: 40,
          color: Colors.white,
          disabledColor: Colors.white24,
          onPressed: hasNext ? onNext : null,
          icon: const Icon(Icons.skip_next_rounded),
        ),
      ],
    );
  }

  Widget _buildBottomBar(BuildContext context) {
    final durationMs = duration.inMilliseconds;
    final maxMs = durationMs > 0 ? durationMs.toDouble() : 1.0;
    final currentMs = (dragPositionMs ?? position.inMilliseconds.toDouble())
        .clamp(0.0, maxMs);
    final current = Duration(milliseconds: currentMs.round());
    final hasDuration = durationMs > 0;

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Color(0xCC000000), Color(0x00000000)],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dragPositionMs != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    'Seek to ${formatPlaybackTime(current)}',
                    key: const Key('player-seek-tooltip'),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
              Row(
                children: [
                  Text(
                    formatPlaybackTime(current),
                    key: const Key('player-position'),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Theme.of(context).colorScheme.primary,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Theme.of(context).colorScheme.primary,
                        overlayColor: Colors.white24,
                        trackHeight: 3,
                      ),
                      child: Slider(
                        key: const Key('player-seek-slider'),
                        min: 0,
                        max: maxMs,
                        value: currentMs,
                        onChangeStart: hasDuration ? onSeekStart : null,
                        onChanged: hasDuration ? onSeekChanged : null,
                        onChangeEnd: hasDuration ? onSeekEnd : null,
                      ),
                    ),
                  ),
                  Text(
                    formatRemainingTime(current, duration),
                    key: const Key('player-remaining'),
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
              Row(
                children: [
                  _buildSpeedMenu(),
                  const SizedBox(width: 4),
                  _buildAspectMenu(),
                  const SizedBox(width: 4),
                  IconButton(
                    key: const Key('player-mute'),
                    tooltip: muted ? 'Unmute' : 'Mute',
                    onPressed: onToggleMute,
                    color: Colors.white,
                    icon: Icon(
                      muted
                          ? Icons.volume_off_rounded
                          : (volume <= 0
                                ? Icons.volume_mute_rounded
                                : Icons.volume_up_rounded),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: Colors.white,
                        inactiveTrackColor: Colors.white24,
                        thumbColor: Colors.white,
                        overlayColor: Colors.white24,
                        trackHeight: 3,
                      ),
                      child: Slider(
                        key: const Key('player-volume-slider'),
                        min: 0,
                        max: 100,
                        value: volume.clamp(0, 100).toDouble(),
                        onChanged: onVolumeChanged,
                        onChangeEnd: onVolumeChangeEnd,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _buildTracksMenu(),
                  const Spacer(),
                  Tooltip(
                    message:
                        'Skip opening '
                        '(${AppSettingsDefaults.skipOpeningSeconds} seconds)',
                    child: TextButton.icon(
                      key: const Key('player-skip'),
                      onPressed: onSkipForward,
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        backgroundColor: const Color(0x33FFFFFF),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: const BorderSide(color: Colors.white38),
                        ),
                      ),
                      icon: const Icon(Icons.fast_forward_rounded, size: 20),
                      label: Text(
                        '${AppSettingsDefaults.skipOpeningSeconds}s',
                        key: const Key('player-skip-label'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    key: const Key('player-fullscreen'),
                    tooltip: fullscreen ? 'Exit fullscreen' : 'Fullscreen',
                    onPressed: onToggleFullscreen,
                    color: Colors.white,
                    icon: Icon(
                      fullscreen
                          ? Icons.fullscreen_exit_rounded
                          : Icons.fullscreen_rounded,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSpeedMenu() {
    return PopupMenuButton<double>(
      key: const Key('player-speed-menu'),
      tooltip: 'Playback speed',
      initialValue: rate,
      onSelected: onRateChanged,
      itemBuilder: (context) {
        return <PopupMenuEntry<double>>[
          for (final speed in playbackSpeeds)
            PopupMenuItem<double>(
              key: Key('player-speed-${speed.toString()}'),
              value: speed,
              child: Row(
                children: [
                  Icon(
                    (speed - rate).abs() < 0.001
                        ? Icons.check_rounded
                        : Icons.check_box_outline_blank,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(formatPlaybackRate(speed)),
                ],
              ),
            ),
        ];
      },
      child: _MenuLabel(text: formatPlaybackRate(rate)),
    );
  }

  Widget _buildAspectMenu() {
    return PopupMenuButton<PlayerAspectMode>(
      key: const Key('player-aspect-menu'),
      tooltip: 'Video size',
      initialValue: aspectMode,
      onSelected: onAspectChanged,
      itemBuilder: (context) {
        return <PopupMenuEntry<PlayerAspectMode>>[
          for (final mode in PlayerAspectMode.values)
            PopupMenuItem<PlayerAspectMode>(
              key: Key('player-aspect-${mode.name}'),
              value: mode,
              child: Row(
                children: [
                  Icon(
                    mode == aspectMode
                        ? Icons.check_rounded
                        : Icons.check_box_outline_blank,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(mode.label),
                ],
              ),
            ),
        ];
      },
      child: _MenuLabel(text: aspectMode.label),
    );
  }

  Widget _buildTracksMenu() {
    final audioTracks = tracks.audio
        .where((item) => !isPlaceholderTrackId(item.id))
        .toList();
    final subtitleTracks = tracks.subtitle
        .where((item) => !isPlaceholderTrackId(item.id))
        .toList();

    return PopupMenuButton<Object>(
      key: const Key('player-tracks-menu'),
      tooltip: 'Audio and subtitles',
      onSelected: (value) {
        if (value is AudioTrack) {
          onAudioTrackSelected(value);
        } else if (value is SubtitleTrack) {
          onSubtitleTrackSelected(value);
        }
      },
      itemBuilder: (context) {
        return <PopupMenuEntry<Object>>[
          const PopupMenuItem<Object>(
            enabled: false,
            height: 32,
            child: Text('Audio'),
          ),
          if (audioTracks.isEmpty)
            const PopupMenuItem<Object>(
              enabled: false,
              height: 32,
              child: Text('No audio tracks'),
            ),
          for (var i = 0; i < audioTracks.length; i++)
            PopupMenuItem<Object>(
              key: Key('player-audio-track-${audioTracks[i].id}'),
              value: audioTracks[i],
              child: Row(
                children: [
                  Icon(
                    track.audio == audioTracks[i]
                        ? Icons.check_rounded
                        : Icons.check_box_outline_blank,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    describeTrack(
                      title: audioTracks[i].title,
                      language: audioTracks[i].language,
                      index: i,
                    ),
                  ),
                ],
              ),
            ),
          const PopupMenuDivider(height: 8),
          const PopupMenuItem<Object>(
            enabled: false,
            height: 32,
            child: Text('Subtitles'),
          ),
          if (subtitleTracks.isEmpty)
            const PopupMenuItem<Object>(
              enabled: false,
              height: 32,
              child: Text('No subtitle tracks'),
            ),
          for (var i = 0; i < subtitleTracks.length; i++)
            PopupMenuItem<Object>(
              key: Key('player-subtitle-track-${subtitleTracks[i].id}'),
              value: subtitleTracks[i],
              child: Row(
                children: [
                  Icon(
                    track.subtitle == subtitleTracks[i]
                        ? Icons.check_rounded
                        : Icons.check_box_outline_blank,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    describeTrack(
                      title: subtitleTracks[i].title,
                      language: subtitleTracks[i].language,
                      index: i,
                    ),
                  ),
                ],
              ),
            ),
          PopupMenuItem<Object>(
            key: const Key('player-subtitle-off'),
            value: SubtitleTrack.no(),
            child: Row(
              children: [
                Icon(
                  track.subtitle.id == 'no'
                      ? Icons.check_rounded
                      : Icons.check_box_outline_blank,
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Text('Off'),
              ],
            ),
          ),
        ];
      },
      child: const _MenuLabel(text: 'Audio / Subs'),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: const TextStyle(color: Colors.white, fontSize: 13)),
          const Icon(Icons.arrow_drop_down_rounded, color: Colors.white),
        ],
      ),
    );
  }
}

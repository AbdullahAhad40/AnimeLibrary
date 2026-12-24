import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Track, Tracks;

import '../../core/router/app_router.dart';
import '../../core/services/file_open_service.dart';
import '../../data/db/database.dart';
import '../../data/repositories/episode_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/natural_sort.dart';
import '../anime_detail/episode_list_controller.dart' show episodeBadgeLabel;
import '../scanning/anime_scan_controller.dart';
import '../settings/app_settings_provider.dart';
import 'player_engine.dart';
import 'player_logic.dart';
import 'player_window_service.dart';
import 'widgets/player_controls_overlay.dart';
import 'widgets/player_error_panel.dart';

/// In-app video player for one episode (route `/player/:episodeId`).
///
/// Plays the episode with `media_kit`, remembers where the viewer stopped,
/// marks the episode watched at the configured threshold, and hands off to
/// the next episode when autoplay is enabled.
class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key, required this.episodeId});

  final int episodeId;

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  PlayerEngine? _engine;
  PlayerEngineOwner? _engineOwner;
  late final PlayerWindowService _windowService;
  late final EpisodeRepository _episodeRepository;
  late final SettingsRepository _settingsRepository;
  AppLifecycleListener? _lifecycleListener;
  final List<StreamSubscription<Object?>> _subscriptions =
      <StreamSubscription<Object?>>[];

  // Current episode and queue.
  EpisodeRecord? _episode;
  AnimeRecord? _anime;
  String? _absoluteFilePath;
  String _groupDisplayName = 'Main';
  List<EpisodeRecord> _queue = const <EpisodeRecord>[];
  int _queueIndex = -1;

  AppSettings _settings = const AppSettings();

  // Playback state.
  PlayerFailureKind? _failure;
  bool _initializing = true;
  bool _ready = false;
  bool _rescanning = false;
  bool _disposed = false;
  bool _leaving = false;
  bool _completed = false;
  bool _buffering = false;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = AppSettingsDefaults.volume;
  bool _muted = AppSettingsDefaults.muted;
  double _rate = AppSettingsDefaults.defaultSpeed;
  Tracks _tracks = const Tracks();
  Track _track = const Track();
  bool _appliedTrackPreferences = false;
  PlayerAspectMode _aspectMode = PlayerAspectMode.fit;

  // Opening-skip guard: while true, progress saves do not flip the episode
  // to watched just because the jump crossed the threshold.
  bool _skipWatchedGuard = false;
  Duration _skipTarget = Duration.zero;

  // Overlay state.
  bool _controlsVisible = true;
  double? _dragPositionMs;
  Duration? _resumedFrom;
  int? _autoplaySeconds;
  bool _fullscreen = false;

  // Timers.
  Timer? _controlsTimer;
  Timer? _autosaveTimer;
  Timer? _resumeNoticeTimer;
  Timer? _autoplayTimer;

  @override
  void initState() {
    super.initState();
    _windowService = ref.read(playerWindowServiceProvider);
    _episodeRepository = ref.read(episodeRepositoryProvider);
    _settingsRepository = ref.read(settingsRepositoryProvider);
    _engineOwner = ref.read(playerEngineOwnerProvider);
    try {
      _engine = _engineOwner!.acquire();
    } catch (_) {
      // The native engine could not start (for example a missing library).
      // Show the friendly error panel instead of crashing.
      _engine = null;
      _initializing = false;
      _failure = PlayerFailureKind.unplayable;
    }

    _subscribeToEngine();
    _windowService.addCloseListener(_handleWindowClose);
    _lifecycleListener = AppLifecycleListener(onExitRequested: _handleAppExit);
    _autosaveTimer = Timer.periodic(progressAutosaveInterval, (_) {
      if (_playing) {
        unawaited(_persistProgress());
      }
    });

    if (_engine != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_initialize());
        }
      });
    }
  }

  @override
  void dispose() {
    final episode = _episode;
    final duration = _duration;
    final position = _position;
    final engine = _engine;
    final engineOwner = _engineOwner;
    final shouldSave =
        _ready &&
        _failure == null &&
        !_initializing &&
        episode != null &&
        duration > Duration.zero;

    _disposed = true;
    _controlsTimer?.cancel();
    _autosaveTimer?.cancel();
    _resumeNoticeTimer?.cancel();
    _autoplayTimer?.cancel();
    _windowService.removeCloseListener();
    _lifecycleListener?.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    if (_fullscreen) {
      _fullscreen = false;
      unawaited(_windowService.setFullScreen(false));
    }
    if (shouldSave) {
      final positionMs = position.inMilliseconds.clamp(
        0,
        duration.inMilliseconds,
      );
      unawaited(
        _saveProgress(
          episode.id,
          positionMs: positionMs,
          durationMs: duration.inMilliseconds,
          evaluateWatched: !_skipWatchedGuard,
        ),
      );
    }
    unawaited(_savePlayerPreferences());
    if (engine != null && engineOwner != null) {
      unawaited(engineOwner.release(engine));
    }
    super.dispose();
  }

  void _setState(VoidCallback update) {
    if (_disposed || !mounted) {
      return;
    }
    setState(update);
  }

  // ---------------------------------------------------------------------------
  // Engine wiring
  // ---------------------------------------------------------------------------

  void _subscribeToEngine() {
    final engine = _engine;
    if (engine == null) {
      return;
    }
    _subscriptions.addAll(<StreamSubscription<Object?>>[
      engine.positionStream.listen((position) {
        if (_disposed) {
          return;
        }
        // Playback moving on past the skipped position ends the guard, so
        // normal autosave can mark the episode watched again.
        if (_skipWatchedGuard &&
            position > _skipTarget + const Duration(seconds: 1)) {
          _skipWatchedGuard = false;
        }
        _setState(() => _position = position);
      }),
      engine.durationStream.listen((duration) {
        if (_disposed) {
          return;
        }
        _setState(() => _duration = duration);
      }),
      engine.playingStream.listen((playing) {
        if (_disposed) {
          return;
        }
        final wasPlaying = _playing;
        _setState(() => _playing = playing);
        if (wasPlaying && !playing && !_completed) {
          // Pausing is a natural moment to store progress.
          unawaited(_persistProgress());
        }
        _syncControlsTimer();
      }),
      engine.completedStream.listen((completed) {
        if (!_disposed && completed) {
          unawaited(_handleCompleted());
        }
      }),
      engine.bufferingStream.listen((buffering) {
        if (_disposed) {
          return;
        }
        _setState(() => _buffering = buffering);
      }),
      engine.errorStream.listen(_handleEngineError),
      engine.tracksStream.listen(_handleTracksChanged),
      engine.trackStream.listen((track) {
        if (_disposed) {
          return;
        }
        _setState(() => _track = track);
      }),
    ]);
  }

  void _handleEngineError(String message) {
    if (_disposed || _failure != null || !_ready) {
      return;
    }
    // Errors reported after playback has already produced a duration or a
    // position are non-fatal decoder warnings; keep playing through them.
    if (_duration > Duration.zero || _position > Duration.zero) {
      return;
    }
    _ready = false;
    _cancelAutoplay();
    _setState(() {
      _initializing = false;
      _failure = PlayerFailureKind.unplayable;
    });
  }

  void _handleTracksChanged(Tracks tracks) {
    if (_disposed) {
      return;
    }
    _setState(() => _tracks = tracks);
    if (_appliedTrackPreferences) {
      return;
    }
    AudioTrack? audio;
    for (final item in tracks.audio) {
      if (!isPlaceholderTrackId(item.id) &&
          languageMatches(
            item.language,
            AppSettingsDefaults.preferredAudioLanguage,
          )) {
        audio = item;
        break;
      }
    }
    SubtitleTrack? subtitle;
    for (final item in tracks.subtitle) {
      if (!isPlaceholderTrackId(item.id) &&
          languageMatches(
            item.language,
            AppSettingsDefaults.preferredSubtitleLanguage,
          )) {
        subtitle = item;
        break;
      }
    }
    if (audio == null && subtitle == null) {
      return;
    }
    _appliedTrackPreferences = true;
    if (audio != null) {
      unawaited(_engine?.setAudioTrack(audio));
    }
    if (subtitle != null) {
      unawaited(_engine?.setSubtitleTrack(subtitle));
    }
  }

  // ---------------------------------------------------------------------------
  // Opening episodes
  // ---------------------------------------------------------------------------

  Future<void> _initialize() async {
    try {
      final loaded = await ref.read(appSettingsProvider.future);
      if (_disposed || !mounted) {
        return;
      }
      _settings = loaded;
      _volume = loaded.volume;
      _muted = loaded.muted;
    } catch (_) {
      _settings = const AppSettings();
    }
    await _loadAndOpen(widget.episodeId);
  }

  Future<void> _loadAndOpen(int episodeId) async {
    _cancelAutoplay();
    _resumeNoticeTimer?.cancel();
    if (_disposed || !mounted) {
      return;
    }
    setState(() {
      _initializing = true;
      _ready = false;
      _failure = null;
      _completed = false;
      _buffering = false;
      _playing = false;
      _position = Duration.zero;
      _duration = Duration.zero;
      _resumedFrom = null;
      _dragPositionMs = null;
      _tracks = const Tracks();
      _track = const Track();
      _appliedTrackPreferences = false;
      _skipWatchedGuard = false;
      _skipTarget = Duration.zero;
    });

    final engine = _engine;
    if (engine == null) {
      setState(() {
        _initializing = false;
        _failure = PlayerFailureKind.unplayable;
      });
      return;
    }

    EpisodeWithAnime? loaded;
    try {
      loaded = await _episodeRepository.getEpisodeWithAnime(episodeId);
    } on RepositoryException {
      loaded = null;
    }
    if (_disposed || !mounted) {
      return;
    }
    if (loaded == null) {
      setState(() {
        _initializing = false;
        _failure = PlayerFailureKind.episodeMissing;
      });
      return;
    }

    final episode = loaded.episode;
    final anime = loaded.anime;

    // Load the queue (same group, in watch order) and the group label.
    var queue = <EpisodeRecord>[episode];
    var index = 0;
    var groupDisplayName = episodeGroupDisplayName(episode.groupKey, null);
    try {
      final groups = await _episodeRepository.getEpisodeGroups(anime.id);
      final ordered = await _episodeRepository.getOrderedEpisodes(anime.id);
      for (final group in groups) {
        if (group.groupKey == episode.groupKey) {
          groupDisplayName = episodeGroupDisplayName(
            episode.groupKey,
            group.displayName,
          );
          break;
        }
      }
      final sameGroup = ordered
          .where((row) => row.groupKey == episode.groupKey && !row.isMissing)
          .toList();
      final foundIndex = sameGroup.indexWhere((row) => row.id == episode.id);
      if (foundIndex >= 0) {
        queue = sameGroup;
        index = foundIndex;
      }
    } on RepositoryException {
      // Fall back to playing only this episode.
    }
    if (_disposed || !mounted) {
      return;
    }

    final filePath = episodeAbsolutePath(anime.folderPath, episode.relPath);
    setState(() {
      _episode = episode;
      _anime = anime;
      _absoluteFilePath = filePath;
      _groupDisplayName = groupDisplayName;
      _queue = queue;
      _queueIndex = index;
    });

    if (episode.isMissing || !File(filePath).existsSync()) {
      setState(() {
        _initializing = false;
        _failure = PlayerFailureKind.notFound;
      });
      return;
    }

    // Decide where to start.
    var start = resumeStartFor(
      isWatched: episode.isWatched,
      positionMs: episode.positionMs,
    );
    if (start != null && !_settings.resumeAutomatic) {
      final choice = await _askResume(start);
      if (_disposed || !mounted) {
        return;
      }
      if (choice != true) {
        start = null;
      }
    }

    final openStart = start ?? Duration.zero;
    try {
      await engine.open(
        filePath,
        start: openStart,
        volume: _volume,
        muted: _muted,
        rate: _rate,
      );
    } catch (_) {
      if (_disposed || !mounted) {
        return;
      }
      setState(() {
        _initializing = false;
        _failure = PlayerFailureKind.unplayable;
      });
      return;
    }
    if (_disposed || !mounted || _failure != null) {
      return;
    }
    setState(() {
      _initializing = false;
      _ready = true;
      if (start != null && start > Duration.zero) {
        _resumedFrom = start;
      }
    });
    if (start != null && start > Duration.zero) {
      _resumeNoticeTimer = Timer(const Duration(seconds: 8), () {
        _setState(() => _resumedFrom = null);
      });
    }
    _showControls();
  }

  Future<bool?> _askResume(Duration start) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          key: const Key('player-resume-dialog'),
          title: const Text('Resume playback?'),
          content: Text(
            'You stopped at ${formatPlaybackTime(start)}. '
            'Where should playback start?',
          ),
          actions: [
            TextButton(
              key: const Key('player-resume-start-over'),
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Start over'),
            ),
            FilledButton(
              key: const Key('player-resume-continue'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Resume'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openQueueEpisode(int index) async {
    if (_disposed || _leaving) {
      return;
    }
    if (index < 0 || index >= _queue.length) {
      return;
    }
    await _persistProgress();
    if (_disposed || !mounted) {
      return;
    }
    await _loadAndOpen(_queue[index].id);
  }

  // ---------------------------------------------------------------------------
  // Progress persistence
  // ---------------------------------------------------------------------------

  Future<void> _persistProgress({bool evaluateWatched = true}) async {
    if (_disposed || !_ready || _failure != null || _initializing) {
      return;
    }
    final episode = _episode;
    final duration = _duration;
    if (episode == null || duration <= Duration.zero) {
      return;
    }
    final positionMs = _position.inMilliseconds.clamp(
      0,
      duration.inMilliseconds,
    );
    await _saveProgress(
      episode.id,
      positionMs: positionMs,
      durationMs: duration.inMilliseconds,
      evaluateWatched: evaluateWatched && !_skipWatchedGuard,
    );
  }

  Future<void> _saveProgress(
    int episodeId, {
    required int positionMs,
    required int durationMs,
    bool evaluateWatched = true,
  }) async {
    try {
      await _episodeRepository.saveProgress(
        episodeId: episodeId,
        positionMs: positionMs,
        durationMs: durationMs,
        thresholdPercent: _settings.watchedThresholdPercent,
        autoUpdateStatus: _settings.autoUpdateStatus,
        evaluateWatched: evaluateWatched,
      );
    } on RepositoryException {
      // Saving progress must never interrupt playback.
    }
  }

  Future<void> _savePlayerPreferences() async {
    try {
      await _settingsRepository.setPlayerVolume(_volume);
      await _settingsRepository.setPlayerMuted(_muted);
    } on RepositoryException {
      // Best effort only.
    }
  }

  Future<void> _handleWindowClose() async {
    if (_disposed) {
      return;
    }
    await _persistProgress();
    await _savePlayerPreferences();
  }

  Future<AppExitResponse> _handleAppExit() async {
    if (!_disposed) {
      await _persistProgress();
      await _savePlayerPreferences();
    }
    return AppExitResponse.exit;
  }

  // ---------------------------------------------------------------------------
  // Playback actions
  // ---------------------------------------------------------------------------

  Future<void> _handlePlayPause() async {
    final engine = _engine;
    if (!_ready || _failure != null || engine == null) {
      return;
    }
    _showControls();
    if (_completed) {
      _completed = false;
      _skipWatchedGuard = false;
      _skipTarget = Duration.zero;
      _setState(() => _position = Duration.zero);
      await engine.seek(Duration.zero);
      await engine.play();
      return;
    }
    if (_playing) {
      await engine.pause();
    } else {
      await engine.play();
    }
  }

  Future<void> _seekTo(Duration target, {bool fromSkip = false}) async {
    final engine = _engine;
    if (!_ready || _failure != null || engine == null) {
      return;
    }
    if (!fromSkip) {
      _skipWatchedGuard = false;
      _skipTarget = Duration.zero;
    }
    final duration = _duration;
    var clamped = target < Duration.zero ? Duration.zero : target;
    if (duration > Duration.zero && clamped > duration) {
      clamped = duration;
    }
    if (_completed && (duration <= Duration.zero || clamped < duration)) {
      _completed = false;
    }
    _setState(() => _position = clamped);
    await engine.seek(clamped);
    await _persistProgress(evaluateWatched: !fromSkip);
  }

  void _handleSeekStart(double valueMs) {
    _showControls();
    _setState(() => _dragPositionMs = valueMs);
  }

  void _handleSeekChanged(double valueMs) {
    _setState(() => _dragPositionMs = valueMs);
  }

  Future<void> _handleSeekEnd(double valueMs) async {
    _setState(() => _dragPositionMs = null);
    await _seekTo(Duration(milliseconds: valueMs.round()));
  }

  Future<void> _seekBy(Duration delta) => _seekTo(_position + delta);

  Future<void> _skipForward() async {
    if (!_ready || _failure != null) {
      return;
    }
    final duration = _duration;
    var target =
        _position +
        const Duration(seconds: AppSettingsDefaults.skipOpeningSeconds);
    if (duration > Duration.zero && target > duration) {
      target = duration;
    }
    // The skip's own progress save must not mark the episode watched just
    // because the jump crossed the threshold. The guard stays until playback
    // actually moves past the skipped position (or a normal seek happens).
    _skipWatchedGuard = true;
    _skipTarget = target;
    await _seekTo(target, fromSkip: true);
  }

  void _handleVolumeChanged(double value) {
    final clamped = value.clamp(0, 100).toDouble();
    _setState(() => _volume = clamped);
    unawaited(_engine?.setVolume(clamped));
  }

  void _handleVolumeChangeEnd(double value) {
    _handleVolumeChanged(value);
    unawaited(_savePlayerPreferences());
  }

  void _adjustVolume(double delta) {
    final next = (_volume + delta).clamp(0, 100).toDouble();
    if (next == _volume && !(_muted && delta > 0)) {
      return;
    }
    _setState(() => _volume = next);
    unawaited(_engine?.setVolume(next));
    if (_muted && delta > 0) {
      _setMuted(false);
    } else {
      unawaited(_savePlayerPreferences());
    }
  }

  void _setMuted(bool muted) {
    _setState(() => _muted = muted);
    unawaited(_engine?.setMuted(muted));
    unawaited(_savePlayerPreferences());
  }

  void _toggleMute() {
    _showControls();
    _setMuted(!_muted);
  }

  void _setRate(double rate) {
    final clamped = rate.clamp(0.25, 4.0).toDouble();
    _setState(() => _rate = clamped);
    unawaited(_engine?.setRate(clamped));
  }

  void _stepRate(int direction) {
    final next = stepPlaybackRate(_rate, direction);
    if ((next - _rate).abs() < 0.001) {
      return;
    }
    _setRate(next);
  }

  void _setAspectMode(PlayerAspectMode mode) {
    _setState(() => _aspectMode = mode);
  }

  void _selectAudioTrack(AudioTrack audioTrack) {
    _setState(() => _track = _track.copyWith(audio: audioTrack));
    unawaited(_engine?.setAudioTrack(audioTrack));
  }

  void _selectSubtitleTrack(SubtitleTrack subtitleTrack) {
    _setState(() => _track = _track.copyWith(subtitle: subtitleTrack));
    unawaited(_engine?.setSubtitleTrack(subtitleTrack));
  }

  Future<void> _toggleFullscreen() async {
    final next = !_fullscreen;
    _setState(() => _fullscreen = next);
    try {
      await _windowService.setFullScreen(next);
    } catch (_) {
      _setState(() => _fullscreen = !next);
    }
  }

  Future<void> _startOver() async {
    final engine = _engine;
    if (engine == null) {
      return;
    }
    _resumeNoticeTimer?.cancel();
    _skipWatchedGuard = false;
    _skipTarget = Duration.zero;
    _setState(() {
      _resumedFrom = null;
      _completed = false;
      _position = Duration.zero;
    });
    await engine.seek(Duration.zero);
    await engine.play();
    _showControls();
  }

  // ---------------------------------------------------------------------------
  // Completion and autoplay
  // ---------------------------------------------------------------------------

  Future<void> _handleCompleted() async {
    if (_disposed || !_ready || _completed) {
      return;
    }
    _skipWatchedGuard = false;
    _skipTarget = Duration.zero;
    _setState(() {
      _completed = true;
      _playing = false;
    });
    final episode = _episode;
    final duration = _duration;
    if (episode != null && duration > Duration.zero) {
      // Saving at the very end marks the episode watched.
      await _saveProgress(
        episode.id,
        positionMs: duration.inMilliseconds,
        durationMs: duration.inMilliseconds,
      );
    }
    if (_disposed || !mounted) {
      return;
    }
    _showControls();
    final hasNext = _queueIndex >= 0 && _queueIndex + 1 < _queue.length;
    if (!hasNext) {
      if (_settings.autoplayNext) {
        // Last episode: return to the detail page.
        await _leave();
      }
      return;
    }
    if (_settings.autoplayNext) {
      _startAutoplayCountdown();
    }
  }

  void _startAutoplayCountdown() {
    _autoplayTimer?.cancel();
    _setState(() => _autoplaySeconds = autoplayCountdownDuration.inSeconds);
    _autoplayTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_disposed) {
        timer.cancel();
        return;
      }
      final remaining = (_autoplaySeconds ?? 0) - 1;
      if (remaining <= 0) {
        timer.cancel();
        _setState(() => _autoplaySeconds = null);
        unawaited(_playNextFromCountdown());
      } else {
        _setState(() => _autoplaySeconds = remaining);
      }
    });
  }

  void _cancelAutoplay() {
    _autoplayTimer?.cancel();
    _autoplayTimer = null;
    _setState(() => _autoplaySeconds = null);
  }

  Future<void> _playNextFromCountdown() async {
    if (_disposed || _leaving) {
      return;
    }
    await _openQueueEpisode(_queueIndex + 1);
  }

  // ---------------------------------------------------------------------------
  // Controls visibility, pointer and keyboard input
  // ---------------------------------------------------------------------------

  void _showControls() {
    if (_disposed) {
      return;
    }
    if (!_controlsVisible) {
      _setState(() => _controlsVisible = true);
    }
    _syncControlsTimer();
  }

  void _syncControlsTimer() {
    _controlsTimer?.cancel();
    if (_disposed) {
      return;
    }
    if (!_playing || _failure != null || _initializing || _completed) {
      if (!_controlsVisible) {
        _setState(() => _controlsVisible = true);
      }
      return;
    }
    _controlsTimer = Timer(controlsHideDelay, () {
      if (_disposed || !_playing) {
        return;
      }
      _setState(() => _controlsVisible = false);
    });
  }

  void _handleSurfaceTap() {
    if (_failure != null) {
      return;
    }
    if (_controlsVisible && _playing) {
      _controlsTimer?.cancel();
      _setState(() => _controlsVisible = false);
    } else {
      _showControls();
    }
  }

  void _handlePointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_ready || _failure != null) {
      return;
    }
    final delta = event.scrollDelta.dy > 0 ? -5.0 : 5.0;
    _adjustVolume(delta);
    _showControls();
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;

    if (_failure != null) {
      if (key == LogicalKeyboardKey.escape && event is KeyDownEvent) {
        unawaited(_leave());
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }

    _showControls();

    if (key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.keyK) {
      unawaited(_handlePlayPause());
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      unawaited(
        _seekBy(const Duration(seconds: -AppSettingsDefaults.seekStepSeconds)),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      unawaited(
        _seekBy(const Duration(seconds: AppSettingsDefaults.seekStepSeconds)),
      );
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _adjustVolume(5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _adjustVolume(-5);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyM) {
      _setMuted(!_muted);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyF) {
      if (event is KeyDownEvent) {
        unawaited(_toggleFullscreen());
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (event is KeyDownEvent) {
        if (_fullscreen) {
          unawaited(_toggleFullscreen());
        } else {
          unawaited(_leave());
        }
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyN) {
      if (event is KeyDownEvent) {
        unawaited(_openQueueEpisode(_queueIndex + 1));
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyP) {
      if (event is KeyDownEvent) {
        unawaited(_openQueueEpisode(_queueIndex - 1));
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      _stepRate(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.bracketLeft) {
      _stepRate(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyS) {
      if (event is KeyDownEvent) {
        unawaited(_skipForward());
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // ---------------------------------------------------------------------------
  // Leaving, recovery and external actions
  // ---------------------------------------------------------------------------

  Future<void> _leave() async {
    if (_leaving || _disposed) {
      return;
    }
    _leaving = true;
    _cancelAutoplay();
    await _persistProgress();
    await _savePlayerPreferences();
    if (_ready) {
      final engine = _engine;
      if (engine != null) {
        try {
          await engine.pause();
        } catch (_) {
          // The engine may already be gone; leaving still works.
        }
      }
    }
    if (_fullscreen) {
      _fullscreen = false;
      await _windowService.setFullScreen(false);
    }
    if (!mounted) {
      _leaving = false;
      return;
    }
    final animeId = _anime?.id;
    if (context.canPop()) {
      context.pop();
    } else if (animeId != null) {
      context.go(AppRoutes.animeDetail(animeId));
    } else {
      context.go(AppRoutes.home);
    }
  }

  Future<void> _openWithDefaultPlayer() async {
    final path = _absoluteFilePath;
    if (path == null) {
      return;
    }
    final opened = await ref
        .read(fileOpenServiceProvider)
        .openWithDefaultPlayer(path);
    if (!opened) {
      _showMessage("Couldn't open the file in the default player.");
    }
  }

  Future<void> _showInExplorer() async {
    final path = _absoluteFilePath;
    if (path == null) {
      return;
    }
    final opened = await ref.read(fileOpenServiceProvider).showInExplorer(path);
    if (!opened) {
      _showMessage("Couldn't open Windows Explorer. Please try again.");
    }
  }

  Future<void> _rescan() async {
    final anime = _anime;
    if (anime == null || _rescanning) {
      return;
    }
    setState(() => _rescanning = true);
    try {
      await ref
          .read(animeScanControllerProvider.notifier)
          .requestScan(animeId: anime.id, folderPath: anime.folderPath);
    } catch (_) {
      // The error panel stays visible; the scan can be retried.
    }
    if (_disposed || !mounted) {
      return;
    }
    setState(() => _rescanning = false);
    // Reload the row and try again in case the file came back.
    await _loadAndOpen(_episode?.id ?? widget.episodeId);
  }

  void _showMessage(String message) {
    if (_disposed || !mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String get _subtitleText {
    final episode = _episode;
    if (episode == null) {
      return '';
    }
    final badge = episodeBadgeLabel(episode.episodeNumber) ?? 'Episode';
    return '$_groupDisplayName · $badge – ${episode.fileName}';
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final failure = _failure;
    final anime = _anime;
    final hasPrevious = _queueIndex > 0;
    final hasNext = _queueIndex >= 0 && _queueIndex + 1 < _queue.length;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _handleKeyEvent,
        child: MouseRegion(
          cursor: _controlsVisible
              ? SystemMouseCursors.basic
              : SystemMouseCursors.none,
          onHover: (_) {
            if (!_initializing) {
              _showControls();
            }
          },
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerSignal: _handlePointerSignal,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    key: const Key('player-surface'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _handleSurfaceTap,
                    onDoubleTap: _toggleFullscreen,
                    child: failure == null && _ready
                        ? (_engine?.buildVideo(fit: _aspectMode.boxFit) ??
                              const ColoredBox(color: Colors.black))
                        : const ColoredBox(color: Colors.black),
                  ),
                ),
                if (failure != null)
                  PlayerErrorPanel(
                    kind: failure,
                    rescanning: _rescanning,
                    onRescan: () => unawaited(_rescan()),
                    onOpenExternal: () => unawaited(_openWithDefaultPlayer()),
                    onShowInExplorer: () => unawaited(_showInExplorer()),
                    onBack: () => unawaited(_leave()),
                  )
                else ...[
                  if (_initializing)
                    const Center(
                      child: CircularProgressIndicator(
                        key: Key('player-loading'),
                      ),
                    ),
                  if (_buffering && _ready && !_initializing)
                    const Positioned(
                      top: 12,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            key: Key('player-buffering'),
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  if (_ready)
                    PlayerControlsOverlay(
                      visible: _controlsVisible,
                      episodeTitle: anime?.title ?? 'Episode',
                      subtitle: _subtitleText,
                      playing: _playing,
                      completed: _completed,
                      position: _position,
                      duration: _duration,
                      dragPositionMs: _dragPositionMs,
                      rate: _rate,
                      aspectMode: _aspectMode,
                      volume: _volume,
                      muted: _muted,
                      tracks: _tracks,
                      track: _track,
                      fullscreen: _fullscreen,
                      hasPrevious: hasPrevious,
                      hasNext: hasNext,
                      onBack: () => unawaited(_leave()),
                      onPlayPause: () => unawaited(_handlePlayPause()),
                      onPrevious: hasPrevious
                          ? () => unawaited(_openQueueEpisode(_queueIndex - 1))
                          : null,
                      onNext: hasNext
                          ? () => unawaited(_openQueueEpisode(_queueIndex + 1))
                          : null,
                      onSeekStart: _handleSeekStart,
                      onSeekChanged: _handleSeekChanged,
                      onSeekEnd: (value) => unawaited(_handleSeekEnd(value)),
                      onRateChanged: _setRate,
                      onAspectChanged: _setAspectMode,
                      onVolumeChanged: _handleVolumeChanged,
                      onVolumeChangeEnd: _handleVolumeChangeEnd,
                      onToggleMute: _toggleMute,
                      onAudioTrackSelected: _selectAudioTrack,
                      onSubtitleTrackSelected: _selectSubtitleTrack,
                      onSkipForward: () => unawaited(_skipForward()),
                      onToggleFullscreen: () => unawaited(_toggleFullscreen()),
                    ),
                  if (_ready && _resumedFrom != null)
                    Positioned(
                      top: 84,
                      left: 0,
                      right: 0,
                      child: Center(
                        child: Material(
                          color: const Color(0xDD1E1E1E),
                          borderRadius: BorderRadius.circular(24),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Resumed from '
                                  '${formatPlaybackTime(_resumedFrom!)}',
                                  key: const Key('player-resume-notice'),
                                  style: const TextStyle(color: Colors.white),
                                ),
                                TextButton(
                                  key: const Key('player-start-over'),
                                  onPressed: () => unawaited(_startOver()),
                                  child: const Text('Start over'),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (_autoplaySeconds != null)
                    Positioned(
                      right: 24,
                      bottom: 120,
                      child: Material(
                        color: const Color(0xEE1E1E1E),
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Next episode in $_autoplaySeconds s',
                                key: const Key('player-autoplay-countdown'),
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(width: 8),
                              TextButton(
                                key: const Key('player-autoplay-cancel'),
                                onPressed: _cancelAutoplay,
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white70,
                                ),
                                child: const Text('Cancel'),
                              ),
                              const SizedBox(width: 4),
                              FilledButton(
                                key: const Key('player-autoplay-now'),
                                onPressed: () {
                                  _cancelAutoplay();
                                  unawaited(_playNextFromCountdown());
                                },
                                child: const Text('Play now'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

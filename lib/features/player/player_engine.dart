import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

/// The small playback interface the player page talks to.
///
/// The real implementation is [MediaKitPlayerEngine] (libmpv through
/// `media_kit`). Widget tests replace the factory provider with a fake engine
/// so no native library or video file is required.
abstract interface class PlayerEngine {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get playingStream;
  Stream<bool> get completedStream;
  Stream<bool> get bufferingStream;
  Stream<String> get errorStream;
  Stream<Tracks> get tracksStream;
  Stream<Track> get trackStream;

  Duration get position;
  Duration get duration;
  bool get playing;

  /// Builds the video surface for the current fit mode.
  Widget buildVideo({required BoxFit fit});

  Future<void> open(
    String filePath, {
    Duration start = Duration.zero,
    double volume = 100,
    bool muted = false,
    double rate = 1.0,
  });
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setMuted(bool muted);
  Future<void> setRate(double rate);
  Future<void> setAudioTrack(AudioTrack track);
  Future<void> setSubtitleTrack(SubtitleTrack track);
  Future<void> dispose();
}

/// Creates [PlayerEngine] instances; one per opened player page.
typedef PlayerEngineFactory = PlayerEngine Function();

/// Default engine backed by `media_kit` (libmpv).
///
/// `MediaKit.ensureInitialized()` must have run before the first engine is
/// created; `main()` takes care of that.
///
/// [Player] creates its native `mpv_handle` asynchronously, so no native
/// property may be written from the constructor. Calling
/// `NativePlayer.setProperty(..., waitForInitialization: false)` before that
/// handle exists passes a null handle to `mpv_set_property_string` inside
/// `libmpv-2.dll` and crashes the whole process with an access violation
/// (`0xc0000005`). Native properties are therefore only written after the
/// player has been awaited to initialize (see [open]).
class MediaKitPlayerEngine implements PlayerEngine {
  MediaKitPlayerEngine() {
    _player = Player(
      configuration: const PlayerConfiguration(title: 'Anime Library'),
    );
    try {
      _controller = VideoController(
        _player,
        configuration: const VideoControllerConfiguration(hwdec: 'auto-safe'),
      );
    } catch (_) {
      unawaited(_player.dispose().catchError((Object _) {}));
      rethrow;
    }
  }

  late final Player _player;
  late final VideoController _controller;

  /// Applies an mpv option that `media_kit` does not expose directly.
  ///
  /// Waits for the native player to finish initializing (the default
  /// `waitForInitialization: true`) and ignores failures so playback still
  /// works if the property is not available on this platform.
  Future<void> _setNativeProperty(String property, String value) async {
    final platform = _player.platform;
    if (platform is NativePlayer) {
      try {
        await platform.setProperty(property, value);
      } catch (_) {
        // Ignore: not every platform exposes this property.
      }
    }
  }

  @override
  Stream<Duration> get positionStream => _player.stream.position;

  @override
  Stream<Duration> get durationStream => _player.stream.duration;

  @override
  Stream<bool> get playingStream => _player.stream.playing;

  @override
  Stream<bool> get completedStream => _player.stream.completed;

  @override
  Stream<bool> get bufferingStream => _player.stream.buffering;

  @override
  Stream<String> get errorStream => _player.stream.error;

  @override
  Stream<Tracks> get tracksStream => _player.stream.tracks;

  @override
  Stream<Track> get trackStream => _player.stream.track;

  @override
  Duration get position => _player.state.position;

  @override
  Duration get duration => _player.state.duration;

  @override
  bool get playing => _player.state.playing;

  @override
  Widget buildVideo({required BoxFit fit}) {
    return Video(
      controller: _controller,
      controls: NoVideoControls,
      fit: fit,
      fill: const Color(0xFF000000),
      wakelock: true,
      pauseUponEnteringBackgroundMode: true,
      resumeUponEnteringForegroundMode: true,
    );
  }

  @override
  Future<void> open(
    String filePath, {
    Duration start = Duration.zero,
    double volume = 100,
    bool muted = false,
    double rate = 1.0,
  }) async {
    // These native calls all wait for the player to initialize. `sub-auto`
    // loads matching external `.srt` / `.ass` subtitles sitting next to the
    // episode file; it must be set before opening the media.
    await _setNativeProperty('sub-auto', 'fuzzy');
    // Apply audio settings before opening so playback starts at the right
    // volume and speed without a short blip at the defaults.
    await _player.setVolume(volume);
    await _player.setRate(rate);
    await _setNativeProperty('mute', muted ? 'yes' : 'no');
    await _player.open(Media(filePath, start: start), play: true);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> setMuted(bool muted) =>
      _setNativeProperty('mute', muted ? 'yes' : 'no');

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<void> setAudioTrack(AudioTrack track) => _player.setAudioTrack(track);

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) {
    return _player.setSubtitleTrack(track);
  }

  @override
  Future<void> dispose() => _player.dispose();
}

final playerEngineFactoryProvider = Provider<PlayerEngineFactory>((ref) {
  return MediaKitPlayerEngine.new;
});

/// Keeps at most one [PlayerEngine] alive at a time.
///
/// Acquiring a new engine disposes the previously active one first, and
/// releasing an engine that is no longer active is a safe no-op. This
/// guarantees the app never runs two native players at once, even if a
/// second player route is pushed before the first page is disposed.
class PlayerEngineOwner {
  PlayerEngineOwner(this._create);

  final PlayerEngineFactory _create;
  PlayerEngine? _active;

  /// The currently active engine, or `null` when none is alive.
  PlayerEngine? get active => _active;

  /// Creates a new engine, disposing any previously active engine.
  ///
  /// If creating the new engine throws, no engine remains active and the
  /// error is rethrown so the caller can show an error state.
  PlayerEngine acquire() {
    final previous = _active;
    _active = null;
    if (previous != null) {
      unawaited(_disposeQuietly(previous));
    }
    final engine = _create();
    _active = engine;
    return engine;
  }

  /// Disposes [engine] if it is still the active engine.
  Future<void> release(PlayerEngine engine) async {
    if (!identical(_active, engine)) {
      return;
    }
    _active = null;
    await _disposeQuietly(engine);
  }

  /// Disposes the active engine, if any. Used when the provider scope ends.
  Future<void> disposeAll() async {
    final engine = _active;
    _active = null;
    if (engine != null) {
      await _disposeQuietly(engine);
    }
  }

  Future<void> _disposeQuietly(PlayerEngine engine) async {
    try {
      await engine.dispose();
    } catch (_) {
      // Disposal must never crash navigation or app shutdown.
    }
  }
}

final playerEngineOwnerProvider = Provider<PlayerEngineOwner>((ref) {
  final owner = PlayerEngineOwner(ref.watch(playerEngineFactoryProvider));
  ref.onDispose(() {
    unawaited(owner.disposeAll());
  });
  return owner;
});

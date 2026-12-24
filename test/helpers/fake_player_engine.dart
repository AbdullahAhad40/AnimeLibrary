import 'dart:async';

import 'package:anime_library/features/player/player_engine.dart';
import 'package:flutter/widgets.dart';
import 'package:media_kit/media_kit.dart'
    show AudioTrack, SubtitleTrack, Track, Tracks;

/// One recorded call to [FakePlayerEngine.open].
class FakePlayerOpenCall {
  const FakePlayerOpenCall({
    required this.filePath,
    required this.start,
    required this.volume,
    required this.muted,
    required this.rate,
  });

  final String filePath;
  final Duration start;
  final double volume;
  final bool muted;
  final double rate;
}

/// Scriptable [PlayerEngine] for widget tests.
///
/// Records every call and lets the test push playback events (position,
/// duration, completion, errors, tracks) through [emitX] methods. No native
/// library or real video file is required.
class FakePlayerEngine implements PlayerEngine {
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  final StreamController<bool> _playingController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _completedController =
      StreamController<bool>.broadcast();
  final StreamController<bool> _bufferingController =
      StreamController<bool>.broadcast();
  final StreamController<String> _errorController =
      StreamController<String>.broadcast();
  final StreamController<Tracks> _tracksController =
      StreamController<Tracks>.broadcast();
  final StreamController<Track> _trackController =
      StreamController<Track>.broadcast();

  final List<FakePlayerOpenCall> openCalls = <FakePlayerOpenCall>[];
  final List<Duration> seekCalls = <Duration>[];
  final List<double> volumeCalls = <double>[];
  final List<bool> mutedCalls = <bool>[];
  final List<double> rateCalls = <double>[];
  final List<AudioTrack> audioTrackCalls = <AudioTrack>[];
  final List<SubtitleTrack> subtitleTrackCalls = <SubtitleTrack>[];
  final List<BoxFit> videoFits = <BoxFit>[];

  int playCalls = 0;
  int pauseCalls = 0;
  int disposeCalls = 0;
  bool get disposed => disposeCalls > 0;

  /// When true, [open] throws so the page shows its unplayable panel.
  bool failOnOpen = false;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _playing = false;

  List<String> get openedPaths => [for (final call in openCalls) call.filePath];

  List<Duration> get openStarts => [for (final call in openCalls) call.start];

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration> get durationStream => _durationController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<bool> get completedStream => _completedController.stream;

  @override
  Stream<bool> get bufferingStream => _bufferingController.stream;

  @override
  Stream<String> get errorStream => _errorController.stream;

  @override
  Stream<Tracks> get tracksStream => _tracksController.stream;

  @override
  Stream<Track> get trackStream => _trackController.stream;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  bool get playing => _playing;

  @override
  Widget buildVideo({required BoxFit fit}) {
    videoFits.add(fit);
    return const ColoredBox(
      key: Key('player-video-surface'),
      color: Color(0xFF000000),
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
    openCalls.add(
      FakePlayerOpenCall(
        filePath: filePath,
        start: start,
        volume: volume,
        muted: muted,
        rate: rate,
      ),
    );
    if (failOnOpen) {
      throw StateError('The fake engine cannot open $filePath');
    }
    _position = Duration.zero;
    _duration = Duration.zero;
    _playing = true;
  }

  @override
  Future<void> play() async {
    playCalls++;
    _playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls.add(position);
    _position = position;
    _positionController.add(position);
  }

  @override
  Future<void> setVolume(double volume) async {
    volumeCalls.add(volume);
  }

  @override
  Future<void> setMuted(bool muted) async {
    mutedCalls.add(muted);
  }

  @override
  Future<void> setRate(double rate) async {
    rateCalls.add(rate);
  }

  @override
  Future<void> setAudioTrack(AudioTrack track) async {
    audioTrackCalls.add(track);
  }

  @override
  Future<void> setSubtitleTrack(SubtitleTrack track) async {
    subtitleTrackCalls.add(track);
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    unawaited(_positionController.close());
    unawaited(_durationController.close());
    unawaited(_playingController.close());
    unawaited(_completedController.close());
    unawaited(_bufferingController.close());
    unawaited(_errorController.close());
    unawaited(_tracksController.close());
    unawaited(_trackController.close());
  }

  // --- Test helpers that simulate engine events -----------------------------

  void emitPosition(Duration value) {
    _position = value;
    _positionController.add(value);
  }

  void emitDuration(Duration value) {
    _duration = value;
    _durationController.add(value);
  }

  void emitPlaying(bool value) {
    _playing = value;
    _playingController.add(value);
  }

  void emitCompleted(bool value) => _completedController.add(value);

  void emitBuffering(bool value) => _bufferingController.add(value);

  void emitError(String message) => _errorController.add(message);

  void emitTracks(Tracks tracks) => _tracksController.add(tracks);

  void emitTrack(Track track) => _trackController.add(track);
}

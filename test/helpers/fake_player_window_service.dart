import 'package:anime_library/features/player/player_window_service.dart';

/// Records fullscreen changes and lets tests simulate a window close.
class FakePlayerWindowService implements PlayerWindowService {
  final List<bool> fullScreenCalls = <bool>[];
  bool isFullScreen = false;
  Future<void> Function()? _onCloseRequested;

  bool get hasCloseListener => _onCloseRequested != null;

  @override
  Future<void> setFullScreen(bool fullScreen) async {
    fullScreenCalls.add(fullScreen);
    isFullScreen = fullScreen;
  }

  @override
  void addCloseListener(Future<void> Function() onCloseRequested) {
    _onCloseRequested = onCloseRequested;
  }

  @override
  void removeCloseListener() {
    _onCloseRequested = null;
  }

  /// Simulates the user closing the application window.
  Future<void> triggerClose() async {
    final callback = _onCloseRequested;
    if (callback != null) {
      await callback();
    }
  }
}

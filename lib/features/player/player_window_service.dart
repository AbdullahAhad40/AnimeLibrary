import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

/// Fullscreen and window-close hooks used by the player page.
///
/// Abstracted so widget tests can run without a native Windows window.
abstract interface class PlayerWindowService {
  /// Enters or leaves fullscreen mode.
  Future<void> setFullScreen(bool fullScreen);

  /// Registers [onCloseRequested] so progress can be saved before the window
  /// closes. Calling it again replaces the previous callback.
  void addCloseListener(Future<void> Function() onCloseRequested);

  /// Removes the callback registered by [addCloseListener].
  void removeCloseListener();
}

/// Production implementation backed by `window_manager`'s native window API.
class WindowsPlayerWindowService implements PlayerWindowService {
  Window? _window;
  ListenerId? _listener;

  Window? _currentWindow() {
    return _window ??= WindowManager.instance.getCurrent();
  }

  @override
  Future<void> setFullScreen(bool fullScreen) async {
    final window = _currentWindow();
    if (window == null) {
      return;
    }
    try {
      window.isFullScreen = fullScreen;
    } catch (_) {
      // A missing native window is not fatal for playback.
    }
  }

  @override
  void addCloseListener(Future<void> Function() onCloseRequested) {
    removeCloseListener();
    final window = _currentWindow();
    if (window == null) {
      return;
    }
    try {
      _listener = window.addListener((event) {
        if (event is WindowCloseRequestedEvent) {
          unawaited(onCloseRequested());
        }
      });
    } catch (_) {
      _listener = null;
    }
  }

  @override
  void removeCloseListener() {
    final listener = _listener;
    final window = _window;
    _listener = null;
    if (listener == null || window == null) {
      return;
    }
    try {
      window.removeListener(listener);
    } catch (_) {
      // Ignore: the window may already be gone.
    }
  }
}

final playerWindowServiceProvider = Provider<PlayerWindowService>((ref) {
  return WindowsPlayerWindowService();
});

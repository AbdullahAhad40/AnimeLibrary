import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'core/theme/font_licenses.dart';

const Size _initialWindowSize = Size(1280, 720);
const Size _minimumWindowSize = Size(900, 600);
const String _windowTitle = 'Anime Library';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  registerBundledFontLicenses();

  _configureWindow();
  runApp(const ProviderScope(child: AnimeLibraryApp()));

  WidgetsBinding.instance.addPostFrameCallback((_) {
    final window = WindowManager.instance.getCurrent();
    if (window == null) {
      return;
    }
    window.show();
    window.focus();
  });
}

void _configureWindow() {
  final window = WindowManager.instance.getCurrent();
  if (window == null) {
    return;
  }
  window.title = _windowTitle;
  window.minimumSize = _minimumWindowSize.toNative();
  window.setSize(_initialWindowSize.toNative(), false);
  window.center();
}

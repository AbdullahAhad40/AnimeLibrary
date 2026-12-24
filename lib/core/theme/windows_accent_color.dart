import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:win32/win32.dart';

/// Reads the user's Windows accent (highlight) color.
///
/// Kept behind an interface so widget tests can supply a predictable color
/// and so unsupported environments can fall back to the app seed color.
abstract interface class AccentColorService {
  /// Returns the current Windows accent color, or `null` when unavailable.
  Color? currentAccentColor();
}

class WindowsAccentColorService implements AccentColorService {
  const WindowsAccentColorService();

  @override
  Color? currentAccentColor() {
    try {
      // GetSysColor returns a COLORREF in the form 0x00BBGGRR.
      final colorRef = GetSysColor(COLOR_HIGHLIGHT);
      if (colorRef == 0) {
        return null;
      }
      final red = colorRef & 0xFF;
      final green = (colorRef >> 8) & 0xFF;
      final blue = (colorRef >> 16) & 0xFF;
      return Color.fromARGB(255, red, green, blue);
    } catch (_) {
      // Unsupported environments (for example tests on another platform)
      // simply keep the default app palette.
      return null;
    }
  }
}

final accentColorServiceProvider = Provider<AccentColorService>((ref) {
  return const WindowsAccentColorService();
});

/// The current Windows accent color, or `null` when it cannot be read.
final windowsAccentColorProvider = Provider<Color?>((ref) {
  return ref.watch(accentColorServiceProvider).currentAccentColor();
});

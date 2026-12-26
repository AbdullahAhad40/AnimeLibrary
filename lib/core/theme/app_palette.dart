import 'package:material_ui/material_ui.dart';

/// Accent palettes selectable independently for the dark and light themes.
///
/// Each palette only supplies a Material 3 seed color; the fixed AMOLED dark
/// and Porcelain light surfaces are applied on top in `AppTheme`.
enum AppPalette {
  defaultPalette('default', 'Default', Color(0xFF00BCD4)),
  white('white', 'White', Color(0xFFFFFFFF)),
  cyan('cyan', 'Cyan', Color(0xFF0097A7)),
  purple('purple', 'Purple', Color(0xFF6750A4)),
  orange('orange', 'Orange', Color(0xFFFB8C00)),
  blue('blue', 'Blue', Color(0xFF2196F3)),
  green('green', 'Green', Color(0xFF4CAF50)),
  rose('rose', 'Rose', Color(0xFFE91E63)),
  red('red', 'Red', Color(0xFFF44336)),
  yellow('yellow', 'Yellow', Color(0xFFFBC02D));

  const AppPalette(this.id, this.label, this.seed);

  /// Stable identifier persisted in the settings table.
  final String id;

  /// User-facing name shown in the Settings palette pickers.
  final String label;

  /// Seed color used to derive the Material 3 accent scheme.
  final Color seed;

  /// Parses a persisted palette id, falling back to [defaultPalette].
  static AppPalette parse(String? id) {
    for (final palette in values) {
      if (palette.id == id) {
        return palette;
      }
    }
    return defaultPalette;
  }
}

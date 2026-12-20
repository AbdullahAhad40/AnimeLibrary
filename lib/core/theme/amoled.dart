import 'package:material_ui/material_ui.dart';

/// Color tokens for the AMOLED dark theme.
///
/// Surfaces are true black or near-black layers so that content sits on an
/// AMOLED-friendly background while accents stay derived from the seed color.
abstract final class AmoledColors {
  static const Color surface = Color(0xFF000000);
  static const Color surfaceContainerLowest = Color(0xFF000000);
  static const Color surfaceContainerLow = Color(0xFF0A0A0A);
  static const Color surfaceContainer = Color(0xFF101010);
  static const Color surfaceContainerHigh = Color(0xFF161616);
  static const Color surfaceContainerHighest = Color(0xFF1D1D1D);
  static const Color outlineVariant = Color(0xFF2A2A2A);
}

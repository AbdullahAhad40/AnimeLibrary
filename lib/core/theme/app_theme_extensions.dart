import 'package:material_ui/material_ui.dart';

/// Semantic warning colors used for states such as a missing anime folder.
///
/// Defined once as a [ThemeExtension] so warning surfaces remain consistent
/// across the app and adapt to light and dark themes.
@immutable
class AppWarningColors extends ThemeExtension<AppWarningColors> {
  const AppWarningColors({
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color onWarningContainer;

  static const AppWarningColors light = AppWarningColors(
    warning: Color(0xFFB45309),
    onWarning: Color(0xFFFFFFFF),
    warningContainer: Color(0xFFFFE0B2),
    onWarningContainer: Color(0xFF4A2800),
  );

  static const AppWarningColors dark = AppWarningColors(
    warning: Color(0xFFFFB74D),
    onWarning: Color(0xFF3A2000),
    warningContainer: Color(0xFF5A3A00),
    onWarningContainer: Color(0xFFFFE0B2),
  );

  @override
  AppWarningColors copyWith({
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? onWarningContainer,
  }) {
    return AppWarningColors(
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      onWarningContainer: onWarningContainer ?? this.onWarningContainer,
    );
  }

  @override
  AppWarningColors lerp(ThemeExtension<AppWarningColors>? other, double t) {
    if (other is! AppWarningColors) {
      return this;
    }
    return AppWarningColors(
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      onWarningContainer: Color.lerp(
        onWarningContainer,
        other.onWarningContainer,
        t,
      )!,
    );
  }
}

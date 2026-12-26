import 'package:material_ui/material_ui.dart';

import 'amoled.dart';
import 'app_palette.dart';
import 'app_theme_extensions.dart';
import 'porcelain.dart';

/// Builds the application's Material 3 light and dark themes.
abstract final class AppTheme {
  /// Cyan seed color used to derive the Material 3 accent palette.
  static const Color seedColor = Color(0xFF00BCD4);

  /// Warm porcelain light theme.
  ///
  /// [fontFamily] and [fontFamilyFallback] stay `null` for the system default
  /// font, matching the platform typography.
  static ThemeData light({
    Color seedColor = AppTheme.seedColor,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final base = _baseScheme(seedColor, Brightness.light);
    final scheme = base.copyWith(
      surface: PorcelainColors.surface,
      surfaceContainerLowest: PorcelainColors.surfaceContainerLowest,
      surfaceContainerLow: PorcelainColors.surfaceContainerLow,
      surfaceContainer: PorcelainColors.surfaceContainer,
      surfaceContainerHigh: PorcelainColors.surfaceContainerHigh,
      surfaceContainerHighest: PorcelainColors.surfaceContainerHighest,
    );

    return _buildTheme(
      colorScheme: scheme,
      warningColors: AppWarningColors.light,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );
  }

  /// AMOLED black dark theme.
  static ThemeData dark({
    Color seedColor = AppTheme.seedColor,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final base = _baseScheme(seedColor, Brightness.dark);
    final scheme = base.copyWith(
      surface: AmoledColors.surface,
      surfaceContainerLowest: AmoledColors.surfaceContainerLowest,
      surfaceContainerLow: AmoledColors.surfaceContainerLow,
      surfaceContainer: AmoledColors.surfaceContainer,
      surfaceContainerHigh: AmoledColors.surfaceContainerHigh,
      surfaceContainerHighest: AmoledColors.surfaceContainerHighest,
      outlineVariant: AmoledColors.outlineVariant,
    );

    return _buildTheme(
      colorScheme: scheme,
      warningColors: AppWarningColors.dark,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
    );
  }

  /// Builds the seed-derived scheme for the requested brightness.
  ///
  /// A pure white seed is achromatic, so Material's default tonal-spot
  /// generator resolves an arbitrary hue and produces a cyan-like scheme.
  /// The White palette therefore uses Material's monochrome variant, keeping
  /// a neutral white accent in dark mode and neutral tones in light mode.
  /// Every other seed keeps the default tonal-spot behavior.
  static ColorScheme _baseScheme(Color seedColor, Brightness brightness) {
    final variant = seedColor.toARGB32() == AppPalette.white.seed.toARGB32()
        ? DynamicSchemeVariant.monochrome
        : DynamicSchemeVariant.tonalSpot;
    return ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
      dynamicSchemeVariant: variant,
    );
  }

  static ThemeData _buildTheme({
    required ColorScheme colorScheme,
    required AppWarningColors warningColors,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      scaffoldBackgroundColor: colorScheme.surface,
      cardTheme: CardThemeData(
        color: colorScheme.surfaceContainerLow,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: colorScheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.windows: _FadeThroughPageTransitionsBuilder(),
          TargetPlatform.android: _FadeThroughPageTransitionsBuilder(),
          TargetPlatform.iOS: _FadeThroughPageTransitionsBuilder(),
          TargetPlatform.macOS: _FadeThroughPageTransitionsBuilder(),
          TargetPlatform.linux: _FadeThroughPageTransitionsBuilder(),
          TargetPlatform.fuchsia: _FadeThroughPageTransitionsBuilder(),
        },
      ),
      extensions: <ThemeExtension<dynamic>>[warningColors],
    );
  }
}

/// Short fade-through transition for pushed pages.
class _FadeThroughPageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadeThroughPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final scale = Tween<double>(begin: 0.96, end: 1).animate(curved);

    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(scale: scale, child: child),
    );
  }
}

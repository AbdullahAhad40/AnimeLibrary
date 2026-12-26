/// One static font file bundled with the application.
class AppFontFile {
  const AppFontFile({required this.asset, required this.weight});

  /// Asset path mirrored in `pubspec.yaml`.
  final String asset;

  /// Declared font weight (only weights shipped upstream are listed).
  final int weight;
}

/// Bundled font choices available in Settings.
///
/// All bundled families are static TTFs under the SIL Open Font License 1.1.
/// [system] leaves the platform default font untouched (`fontFamily` and
/// `fontFamilyFallback` stay `null`).
enum AppFont {
  system(
    id: 'system',
    label: 'System default',
    family: null,
    fonts: <AppFontFile>[],
    licenseAsset: null,
  ),
  jetbrainsMono(
    id: 'jetbrains_mono',
    label: 'JetBrains Mono',
    family: 'JetBrains Mono',
    fonts: <AppFontFile>[
      AppFontFile(
        asset: 'assets/fonts/JetBrainsMono/JetBrainsMono-Regular.ttf',
        weight: 400,
      ),
      AppFontFile(
        asset: 'assets/fonts/JetBrainsMono/JetBrainsMono-Medium.ttf',
        weight: 500,
      ),
      AppFontFile(
        asset: 'assets/fonts/JetBrainsMono/JetBrainsMono-SemiBold.ttf',
        weight: 600,
      ),
      AppFontFile(
        asset: 'assets/fonts/JetBrainsMono/JetBrainsMono-Bold.ttf',
        weight: 700,
      ),
    ],
    licenseAsset: 'assets/fonts/licenses/JetBrainsMono-OFL.txt',
  ),
  inter(
    id: 'inter',
    label: 'Inter',
    family: 'Inter',
    fonts: <AppFontFile>[
      AppFontFile(asset: 'assets/fonts/Inter/Inter-Regular.ttf', weight: 400),
      AppFontFile(asset: 'assets/fonts/Inter/Inter-Medium.ttf', weight: 500),
      AppFontFile(asset: 'assets/fonts/Inter/Inter-SemiBold.ttf', weight: 600),
      AppFontFile(asset: 'assets/fonts/Inter/Inter-Bold.ttf', weight: 700),
    ],
    licenseAsset: 'assets/fonts/licenses/Inter-OFL.txt',
  ),
  ibmPlexSans(
    id: 'ibm_plex_sans',
    label: 'IBM Plex Sans',
    family: 'IBM Plex Sans',
    fonts: <AppFontFile>[
      AppFontFile(
        asset: 'assets/fonts/IBMPlexSans/IBMPlexSans-Regular.ttf',
        weight: 400,
      ),
      AppFontFile(
        asset: 'assets/fonts/IBMPlexSans/IBMPlexSans-Medium.ttf',
        weight: 500,
      ),
      AppFontFile(
        asset: 'assets/fonts/IBMPlexSans/IBMPlexSans-SemiBold.ttf',
        weight: 600,
      ),
      AppFontFile(
        asset: 'assets/fonts/IBMPlexSans/IBMPlexSans-Bold.ttf',
        weight: 700,
      ),
    ],
    licenseAsset: 'assets/fonts/licenses/IBMPlexSans-OFL.txt',
  ),
  atkinsonHyperlegible(
    id: 'atkinson_hyperlegible',
    label: 'Atkinson Hyperlegible',
    family: 'Atkinson Hyperlegible',
    // Upstream only ships upright Regular (400) and Bold (700).
    fonts: <AppFontFile>[
      AppFontFile(
        asset:
            'assets/fonts/AtkinsonHyperlegible/AtkinsonHyperlegible-Regular.ttf',
        weight: 400,
      ),
      AppFontFile(
        asset:
            'assets/fonts/AtkinsonHyperlegible/AtkinsonHyperlegible-Bold.ttf',
        weight: 700,
      ),
    ],
    licenseAsset: 'assets/fonts/licenses/AtkinsonHyperlegible-OFL.txt',
  ),
  notoSans(
    id: 'noto_sans',
    label: 'Noto Sans',
    family: 'Noto Sans',
    fonts: <AppFontFile>[
      AppFontFile(
        asset: 'assets/fonts/NotoSans/NotoSans-Regular.ttf',
        weight: 400,
      ),
      AppFontFile(
        asset: 'assets/fonts/NotoSans/NotoSans-Medium.ttf',
        weight: 500,
      ),
      AppFontFile(
        asset: 'assets/fonts/NotoSans/NotoSans-SemiBold.ttf',
        weight: 600,
      ),
      AppFontFile(asset: 'assets/fonts/NotoSans/NotoSans-Bold.ttf', weight: 700),
    ],
    licenseAsset: 'assets/fonts/licenses/NotoSans-OFL.txt',
  );

  const AppFont({
    required this.id,
    required this.label,
    required this.family,
    required this.fonts,
    required this.licenseAsset,
  });

  /// Fallback chain used for bundled fonts so missing glyphs or an
  /// unresolvable family fall back to Windows system fonts.
  static const List<String> bundledFallback = <String>['Segoe UI', 'Arial'];

  /// Stable identifier persisted in the settings table.
  final String id;

  /// User-facing name shown in the Settings font selector.
  final String label;

  /// Exact `pubspec.yaml` family name, or `null` for the system default.
  final String? family;

  /// Static files and weights bundled for this family.
  final List<AppFontFile> fonts;

  /// Bundled OFL license asset path, or `null` for the system default.
  final String? licenseAsset;

  /// Whether this choice uses a bundled font family.
  bool get isBundled => family != null;

  /// Fallback chain applied with [family]; `null` for the system default.
  List<String>? get fontFamilyFallback =>
      family == null ? null : bundledFallback;

  /// Parses a persisted font id, falling back to [system].
  static AppFont parse(String? id) {
    for (final font in values) {
      if (font.id == id) {
        return font;
      }
    }
    return system;
  }
}

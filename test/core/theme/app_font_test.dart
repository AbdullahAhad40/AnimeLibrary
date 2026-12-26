import 'package:anime_library/core/theme/app_font.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('lists the six font choices in settings order', () {
    expect(
      AppFont.values.map((font) => (font.id, font.label, font.family)).toList(),
      const <(String, String, String?)>[
        ('system', 'System default', null),
        ('jetbrains_mono', 'JetBrains Mono', 'JetBrains Mono'),
        ('inter', 'Inter', 'Inter'),
        ('ibm_plex_sans', 'IBM Plex Sans', 'IBM Plex Sans'),
        (
          'atkinson_hyperlegible',
          'Atkinson Hyperlegible',
          'Atkinson Hyperlegible',
        ),
        ('noto_sans', 'Noto Sans', 'Noto Sans'),
      ],
    );
  });

  test('system default leaves family, fallback, files, and license null', () {
    const system = AppFont.system;

    expect(system.isBundled, isFalse);
    expect(system.family, isNull);
    expect(system.fontFamilyFallback, isNull);
    expect(system.fonts, isEmpty);
    expect(system.licenseAsset, isNull);
  });

  test('bundled fonts declare verified weights and Segoe/Arial fallback', () {
    const expectedWeights = <AppFont, List<int>>{
      AppFont.jetbrainsMono: [400, 500, 600, 700],
      AppFont.inter: [400, 500, 600, 700],
      AppFont.ibmPlexSans: [400, 500, 600, 700],
      // Upstream only ships upright Regular and Bold for the classic family.
      AppFont.atkinsonHyperlegible: [400, 700],
      AppFont.notoSans: [400, 500, 600, 700],
    };

    for (final font in AppFont.values.where((font) => font.isBundled)) {
      expect(font.fontFamilyFallback, const <String>['Segoe UI', 'Arial']);
      expect(font.fonts.map((file) => file.weight).toList(), expectedWeights[font]);
      expect(font.licenseAsset, isNotNull);
      expect(font.licenseAsset, endsWith('-OFL.txt'));
      expect(font.fonts.map((file) => file.asset).toSet(), hasLength(font.fonts.length));
      for (final file in font.fonts) {
        expect(file.asset, startsWith('assets/fonts/'));
        expect(file.asset, endsWith('.ttf'));
      }
    }
  });

  test('Atkinson Hyperlegible does not substitute the Next family', () {
    final atkinson = AppFont.atkinsonHyperlegible;

    expect(atkinson.family, 'Atkinson Hyperlegible');
    expect(atkinson.label, isNot(contains('Next')));
    expect(atkinson.family, isNot(contains('Next')));
    for (final file in atkinson.fonts) {
      expect(file.asset, isNot(contains('Next')));
    }
    expect(atkinson.fonts.map((file) => file.weight), [400, 700]);
  });

  test('parse round-trips every id and falls back to system', () {
    for (final font in AppFont.values) {
      expect(AppFont.parse(font.id), font);
    }
    expect(AppFont.parse(null), AppFont.system);
    expect(AppFont.parse(''), AppFont.system);
    expect(AppFont.parse('unknown'), AppFont.system);
    expect(AppFont.parse('Inter'), AppFont.system);
  });
}

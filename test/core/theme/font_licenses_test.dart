import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/font_licenses.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('registers one OFL license entry per bundled font family, once', () async {
    // Calling twice must not duplicate entries.
    registerBundledFontLicenses();
    registerBundledFontLicenses();

    final entries = await LicenseRegistry.licenses.toList();
    final bundledFamilies = AppFont.values
        .where((font) => font.isBundled)
        .map((font) => font.family!)
        .toList();

    for (final font in AppFont.values.where((font) => font.isBundled)) {
      final family = font.family!;
      final matching = entries
          .where((entry) => entry.packages.contains(family))
          .toList();
      expect(
        matching,
        hasLength(1),
        reason: 'expected one license entry for $family',
      );
      final entry = matching.single;
      expect(entry.packages, containsAll(<String>[family]));
      final paragraphs = entry.paragraphs
          .map((paragraph) => paragraph.text)
          .join('\n');
      expect(paragraphs, contains('SIL Open Font License, Version 1.1'));
      expect(paragraphs, contains('Copyright'));
    }

    // System default has no bundled license.
    expect(
      entries.where((entry) => entry.packages.contains('System default')),
      isEmpty,
    );
    // No bundled family is registered more than once.
    expect(bundledFamilies.toSet(), hasLength(bundledFamilies.length));
  });
}

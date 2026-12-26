import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app_font.dart';

bool _bundledFontLicensesRegistered = false;

/// Registers the bundled font OFL license texts with Flutter's
/// [LicenseRegistry] so they appear in the standard license page.
///
/// Registration is idempotent: extra calls are no-ops.
void registerBundledFontLicenses() {
  if (_bundledFontLicensesRegistered) {
    return;
  }
  _bundledFontLicensesRegistered = true;
  for (final font in AppFont.values) {
    final family = font.family;
    final licenseAsset = font.licenseAsset;
    if (family == null || licenseAsset == null) {
      continue;
    }
    LicenseRegistry.addLicense(() async* {
      final license = await rootBundle.loadString(licenseAsset);
      yield LicenseEntryWithLineBreaks(<String>[family], license);
    });
  }
}

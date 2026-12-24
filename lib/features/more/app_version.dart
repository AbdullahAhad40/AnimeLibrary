import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Version shown when the platform package info is not available (for
/// example in widget tests). Keep it in sync with `pubspec.yaml`.
const String fallbackAppVersion = '2.0.0';

/// Reads the application version from the Windows executable metadata.
///
/// Failures fall back to [fallbackAppVersion] so the More and About pages
/// always show a readable version.
final appVersionProvider = FutureProvider<String>((ref) async {
  try {
    final info = await PackageInfo.fromPlatform();
    final version = info.version.trim();
    return version.isEmpty ? fallbackAppVersion : version;
  } catch (_) {
    return fallbackAppVersion;
  }
});

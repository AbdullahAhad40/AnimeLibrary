/// Defaults and immutable snapshot for the user-tunable app settings.
///
/// The database stores these as plain strings (see `SettingsRepository`);
/// this class keeps the defaults and the typed values in one place so the
/// settings page, the episode list, and the player all agree.
abstract final class AppSettingsDefaults {
  static const int watchedThresholdPercent = 90;
  static const String resumeModeAutomatic = 'auto';
  static const String resumeModeAsk = 'ask';
  static const double volume = 100;
  static const bool autoUpdateStatus = true;
  static const bool autoplayNext = true;
  static const bool scanOnOpen = true;
  static const bool showExtras = false;
  static const bool checkFoldersAtStartup = true;
  static const bool useWindowsAccent = false;
  static const bool muted = false;
  static const int seekStepSeconds = 10;
  static const int skipOpeningSeconds = 90;
  static const double defaultSpeed = 1.0;
  static const String preferredAudioLanguage = 'jpn';
  static const String preferredSubtitleLanguage = 'eng';
}

class AppSettings {
  const AppSettings({
    this.watchedThresholdPercent = AppSettingsDefaults.watchedThresholdPercent,
    this.autoUpdateStatus = AppSettingsDefaults.autoUpdateStatus,
    this.autoplayNext = AppSettingsDefaults.autoplayNext,
    this.resumeMode = AppSettingsDefaults.resumeModeAutomatic,
    this.scanOnOpen = AppSettingsDefaults.scanOnOpen,
    this.showExtras = AppSettingsDefaults.showExtras,
    this.checkFoldersAtStartup = AppSettingsDefaults.checkFoldersAtStartup,
    this.useWindowsAccent = AppSettingsDefaults.useWindowsAccent,
    this.volume = AppSettingsDefaults.volume,
    this.muted = AppSettingsDefaults.muted,
  });

  final int watchedThresholdPercent;
  final bool autoUpdateStatus;
  final bool autoplayNext;
  final String resumeMode;
  final bool scanOnOpen;
  final bool showExtras;
  final bool checkFoldersAtStartup;
  final bool useWindowsAccent;
  final double volume;
  final bool muted;

  bool get resumeAutomatic => resumeMode != AppSettingsDefaults.resumeModeAsk;

  AppSettings copyWith({
    int? watchedThresholdPercent,
    bool? autoUpdateStatus,
    bool? autoplayNext,
    String? resumeMode,
    bool? scanOnOpen,
    bool? showExtras,
    bool? checkFoldersAtStartup,
    bool? useWindowsAccent,
    double? volume,
    bool? muted,
  }) {
    return AppSettings(
      watchedThresholdPercent:
          watchedThresholdPercent ?? this.watchedThresholdPercent,
      autoUpdateStatus: autoUpdateStatus ?? this.autoUpdateStatus,
      autoplayNext: autoplayNext ?? this.autoplayNext,
      resumeMode: resumeMode ?? this.resumeMode,
      scanOnOpen: scanOnOpen ?? this.scanOnOpen,
      showExtras: showExtras ?? this.showExtras,
      checkFoldersAtStartup:
          checkFoldersAtStartup ?? this.checkFoldersAtStartup,
      useWindowsAccent: useWindowsAccent ?? this.useWindowsAccent,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
    );
  }
}

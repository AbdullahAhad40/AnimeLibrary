import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_font.dart';
import '../../core/theme/app_layout.dart';
import '../../core/theme/app_palette.dart';
import '../../core/theme/font_controller.dart';
import '../../core/theme/theme_controller.dart';
import '../../core/theme/theme_palette_controller.dart';
import '../../core/theme/windows_accent_color.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/app_settings.dart';
import '../scanning/library_scan_controller.dart';
import 'app_settings_provider.dart';
import 'widgets/storage_fallback_notice.dart';

/// Trimmed settings page: appearance, library, and tracking options.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  /// Temporary value while the threshold slider is being dragged.
  double? _thresholdDraft;

  Future<void> _updateSetting(
    Future<void> Function(SettingsRepository repository) save,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await save(ref.read(settingsRepositoryProvider));
      if (!mounted) {
        return;
      }
      ref.invalidate(appSettingsProvider);
    } on RepositoryException catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not save the setting. Please try again.'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeControllerProvider);
    final paletteSelection = ref.watch(themePaletteControllerProvider);
    final appFont = ref.watch(appFontControllerProvider);
    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final accentColor = settings.useWindowsAccent
        ? ref.watch(windowsAccentColorProvider)
        : null;
    final accentOverrides = settings.useWindowsAccent && accentColor != null;
    final scanState = ref.watch(libraryScanControllerProvider);
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final mutedStyle = textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxFormWidth),
          child: ListView(
            padding: AppLayout.pageInsets,
            children: [
              const StorageFallbackNotice(),
              Text('Appearance', style: textTheme.titleMedium),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Theme', style: textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            'Choose how Anime Library looks on this device.',
                            style: mutedStyle,
                          ),
                          const SizedBox(height: 16),
                          SegmentedButton<ThemeMode>(
                            segments: const [
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.system,
                                icon: Icon(Icons.brightness_auto_outlined),
                                label: Text('System'),
                              ),
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode_outlined),
                                label: Text('Light'),
                              ),
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode_outlined),
                                label: Text('Dark'),
                              ),
                            ],
                            selected: {themeMode},
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) =>
                                _setThemeMode(selection.first),
                          ),
                          const SizedBox(height: 20),
                          Text('Accent palette', style: textTheme.titleSmall),
                          const SizedBox(height: 4),
                          Text(
                            accentOverrides
                                ? 'Windows accent color overrides palette '
                                      'selections while enabled.'
                                : 'Choose separate accent palettes for the '
                                      'dark and light themes.',
                            key: const Key('setting-palette-helper'),
                            style: mutedStyle,
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<AppPalette>(
                            key: const Key('setting-dark-palette'),
                            initialValue: paletteSelection.dark,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Dark palette',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final palette in AppPalette.values)
                                DropdownMenuItem<AppPalette>(
                                  value: palette,
                                  child: _PaletteOption(
                                    palette: palette,
                                    outlineColor: colorScheme.outlineVariant,
                                  ),
                                ),
                            ],
                            onChanged: accentOverrides
                                ? null
                                : (value) {
                                    if (value != null) {
                                      _setDarkPalette(value);
                                    }
                                  },
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<AppPalette>(
                            key: const Key('setting-light-palette'),
                            initialValue: paletteSelection.light,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Light palette',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final palette in AppPalette.values)
                                DropdownMenuItem<AppPalette>(
                                  value: palette,
                                  child: _PaletteOption(
                                    palette: palette,
                                    outlineColor: colorScheme.outlineVariant,
                                  ),
                                ),
                            ],
                            onChanged: accentOverrides
                                ? null
                                : (value) {
                                    if (value != null) {
                                      _setLightPalette(value);
                                    }
                                  },
                          ),
                          const SizedBox(height: 20),
                          Text('Font', style: textTheme.titleSmall),
                          const SizedBox(height: 4),
                          Text(
                            'Choose the typeface used across Anime Library.',
                            style: mutedStyle,
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<AppFont>(
                            key: const Key('setting-font-family'),
                            initialValue: appFont,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Font',
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final font in AppFont.values)
                                DropdownMenuItem<AppFont>(
                                  value: font,
                                  child: Text(font.label),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                _setFont(value);
                              }
                            },
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'The quick brown fox jumps over the lazy dog. '
                            '0123456789',
                            key: const Key('setting-font-preview'),
                            style: TextStyle(
                              fontFamily: appFont.family,
                              fontFamilyFallback: appFont.fontFamilyFallback,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      key: const Key('setting-accent-color'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Use Windows accent color'),
                      subtitle: const Text(
                        'Match the app colors to your Windows accent color.',
                      ),
                      value: settings.useWindowsAccent,
                      onChanged: (value) => _updateSetting(
                        (repository) => repository.setUseWindowsAccent(value),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Library', style: textTheme.titleMedium),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      key: const Key('setting-check-folders-startup'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Check folders at startup'),
                      subtitle: const Text(
                        'Look for missing anime folders when the app opens.',
                      ),
                      value: settings.checkFoldersAtStartup,
                      onChanged: (value) => _updateSetting(
                        (repository) =>
                            repository.setCheckFoldersAtStartup(value),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('setting-scan-on-open'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Scan episodes when opening an anime'),
                      subtitle: const Text(
                        'Check for new or renamed video files automatically.',
                      ),
                      value: settings.scanOnOpen,
                      onChanged: (value) => _updateSetting(
                        (repository) => repository.setScanOnOpen(value),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('setting-show-extras'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Show extras'),
                      subtitle: const Text(
                        'Include openings, trailers, and specials in episode '
                        'lists.',
                      ),
                      value: settings.showExtras,
                      onChanged: (value) => _updateSetting(
                        (repository) => repository.setShowExtras(value),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Scan all library', style: textTheme.titleSmall),
                          const SizedBox(height: 4),
                          Text(
                            'Re-scan every anime folder and update its '
                            'episodes.',
                            style: mutedStyle,
                          ),
                          const SizedBox(height: 12),
                          if (scanState.isRunning) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      key: const Key('scan-all-progress'),
                                      value: scanState.progress,
                                      minHeight: 6,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                TextButton(
                                  key: const Key('scan-all-cancel'),
                                  onPressed: ref
                                      .read(
                                        libraryScanControllerProvider.notifier,
                                      )
                                      .cancel,
                                  child: const Text('Cancel'),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Scanning ${scanState.completed} of '
                              '${scanState.total} folders…',
                              key: const Key('scan-all-label'),
                              style: mutedStyle,
                            ),
                          ] else ...[
                            FilledButton.tonalIcon(
                              key: const Key('scan-all-button'),
                              onPressed: () => ref
                                  .read(libraryScanControllerProvider.notifier)
                                  .start(),
                              icon: const Icon(Icons.refresh_rounded),
                              label: const Text('Scan all library'),
                            ),
                            if (scanState.message != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                scanState.message!,
                                key: const Key('scan-all-label'),
                                style: mutedStyle,
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Tracking', style: textTheme.titleMedium),
              const SizedBox(height: 12),
              Card(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Mark as watched at '
                            '${(_thresholdDraft ?? settings.watchedThresholdPercent.toDouble()).round()}%',
                            key: const Key('setting-threshold-label'),
                            style: textTheme.titleSmall,
                          ),
                          Slider(
                            key: const Key('setting-threshold-slider'),
                            value:
                                (_thresholdDraft ??
                                        settings.watchedThresholdPercent
                                            .toDouble())
                                    .clamp(70, 100),
                            min: 70,
                            max: 100,
                            divisions: 30,
                            label:
                                '${(_thresholdDraft ?? settings.watchedThresholdPercent.toDouble()).round()}%',
                            onChanged: (value) {
                              setState(() {
                                _thresholdDraft = value;
                              });
                            },
                            onChangeEnd: (value) {
                              final percent = value.round();
                              setState(() {
                                _thresholdDraft = null;
                              });
                              _updateSetting(
                                (repository) => repository
                                    .setWatchedThresholdPercent(percent),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      key: const Key('setting-auto-status'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Auto-update watch status'),
                      subtitle: const Text(
                        'Set an anime to Watching or Completed as you watch.',
                      ),
                      value: settings.autoUpdateStatus,
                      onChanged: (value) => _updateSetting(
                        (repository) => repository.setAutoUpdateStatus(value),
                      ),
                    ),
                    SwitchListTile(
                      key: const Key('setting-autoplay-next'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      title: const Text('Autoplay next episode'),
                      subtitle: const Text(
                        'Start the next episode when one finishes.',
                      ),
                      value: settings.autoplayNext,
                      onChanged: (value) => _updateSetting(
                        (repository) => repository.setAutoplayNext(value),
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Resume mode', style: textTheme.titleSmall),
                          const SizedBox(height: 4),
                          Text(
                            'What happens when an episode has a saved '
                            'position.',
                            style: mutedStyle,
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<String>(
                            key: const Key('setting-resume-mode'),
                            segments: const [
                              ButtonSegment<String>(
                                value: AppSettingsDefaults.resumeModeAutomatic,
                                label: Text('Automatic'),
                              ),
                              ButtonSegment<String>(
                                value: AppSettingsDefaults.resumeModeAsk,
                                label: Text('Ask'),
                              ),
                            ],
                            selected: {settings.resumeMode},
                            showSelectedIcon: false,
                            onSelectionChanged: (selection) => _updateSetting(
                              (repository) =>
                                  repository.setResumeMode(selection.first),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(themeModeControllerProvider.notifier).setThemeMode(mode);
    } on RepositoryException catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save the theme selection. Please try again.',
            ),
          ),
        );
    }
  }

  Future<void> _setDarkPalette(AppPalette palette) {
    return _saveAppearance(
      () => ref
          .read(themePaletteControllerProvider.notifier)
          .setDarkPalette(palette),
      fallbackMessage: 'Could not save the palette selection. Please try again.',
    );
  }

  Future<void> _setLightPalette(AppPalette palette) {
    return _saveAppearance(
      () => ref
          .read(themePaletteControllerProvider.notifier)
          .setLightPalette(palette),
      fallbackMessage: 'Could not save the palette selection. Please try again.',
    );
  }

  Future<void> _setFont(AppFont font) {
    return _saveAppearance(
      () => ref.read(appFontControllerProvider.notifier).setFont(font),
      fallbackMessage: 'Could not save the font selection. Please try again.',
    );
  }

  Future<void> _saveAppearance(
    Future<void> Function() save, {
    required String fallbackMessage,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await save();
    } on RepositoryException catch (error) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(fallbackMessage)));
    }
  }
}

class _PaletteOption extends StatelessWidget {
  const _PaletteOption({required this.palette, required this.outlineColor});

  final AppPalette palette;
  final Color outlineColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: palette.seed,
            shape: BoxShape.circle,
            border: Border.all(color: outlineColor),
          ),
        ),
        const SizedBox(width: 8),
        Text(palette.label),
      ],
    );
  }
}

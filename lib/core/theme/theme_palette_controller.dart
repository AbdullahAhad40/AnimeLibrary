import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';
import '../bootstrap/app_bootstrap.dart';
import '../preferences/preference_write_queue.dart';
import 'app_palette.dart';

/// Selected accent palettes for the light and dark themes.
@immutable
class ThemePaletteSelection {
  const ThemePaletteSelection({
    this.light = AppPalette.defaultPalette,
    this.dark = AppPalette.defaultPalette,
  });

  final AppPalette light;
  final AppPalette dark;

  ThemePaletteSelection copyWith({AppPalette? light, AppPalette? dark}) {
    return ThemePaletteSelection(
      light: light ?? this.light,
      dark: dark ?? this.dark,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is ThemePaletteSelection &&
            other.light == light &&
            other.dark == dark;
  }

  @override
  int get hashCode => Object.hash(light, dark);
}

/// Owns the dark/light accent palette selections with per-key write ordering.
///
/// `light_palette` and `dark_palette` are independent: each has its own
/// serialized write queue and version guard, so a slow or failing write for
/// one mode never blocks, overwrites, or reverts the other.
class ThemePaletteController extends Notifier<ThemePaletteSelection> {
  PreferenceWriteQueue<AppPalette>? _lightQueue;
  PreferenceWriteQueue<AppPalette>? _darkQueue;
  ThemePaletteSelection? _current;

  @override
  ThemePaletteSelection build() {
    final bootstrap = ref.watch(appBootstrapProvider).value;
    final existing = _current;
    if (existing == null) {
      final initial = ThemePaletteSelection(
        light: bootstrap?.initialLightPalette ?? AppPalette.defaultPalette,
        dark: bootstrap?.initialDarkPalette ?? AppPalette.defaultPalette,
      );
      _lightQueue = PreferenceWriteQueue<AppPalette>(initialValue: initial.light);
      _darkQueue = PreferenceWriteQueue<AppPalette>(initialValue: initial.dark);
      _current = initial;
      return initial;
    }
    if (bootstrap == null) {
      return existing;
    }
    // Bootstrap resolved after the controller was first read. Seed keys the
    // user has not touched; never replace a newer user selection.
    final lightQueue = _lightQueue!;
    final darkQueue = _darkQueue!;
    var next = existing;
    if (lightQueue.latestVersion == 0) {
      next = next.copyWith(light: bootstrap.initialLightPalette);
    }
    if (darkQueue.latestVersion == 0) {
      next = next.copyWith(dark: bootstrap.initialDarkPalette);
    }
    lightQueue.seedConfirmed(
      lightQueue.latestVersion == 0
          ? next.light
          : bootstrap.initialLightPalette,
    );
    darkQueue.seedConfirmed(
      darkQueue.latestVersion == 0 ? next.dark : bootstrap.initialDarkPalette,
    );
    _current = next;
    return next;
  }

  /// Selects the light-theme palette, persisting only `light_palette`.
  Future<void> setLightPalette(AppPalette palette) async {
    final current = _current ?? state;
    if (palette == current.light) {
      return;
    }
    final next = current.copyWith(light: palette);
    _current = next;
    state = next;
    final repository = ref.read(settingsRepositoryProvider);
    await _lightQueue!.submit(
      value: palette,
      persist: repository.setLightPalette,
      onRevert: (confirmed) {
        if (!ref.mounted) {
          return;
        }
        final latest = _current ?? state;
        final reverted = latest.copyWith(light: confirmed);
        _current = reverted;
        state = reverted;
      },
    );
  }

  /// Selects the dark-theme palette, persisting only `dark_palette`.
  Future<void> setDarkPalette(AppPalette palette) async {
    final current = _current ?? state;
    if (palette == current.dark) {
      return;
    }
    final next = current.copyWith(dark: palette);
    _current = next;
    state = next;
    final repository = ref.read(settingsRepositoryProvider);
    await _darkQueue!.submit(
      value: palette,
      persist: repository.setDarkPalette,
      onRevert: (confirmed) {
        if (!ref.mounted) {
          return;
        }
        final latest = _current ?? state;
        final reverted = latest.copyWith(dark: confirmed);
        _current = reverted;
        state = reverted;
      },
    );
  }
}

final themePaletteControllerProvider =
    NotifierProvider<ThemePaletteController, ThemePaletteSelection>(
      ThemePaletteController.new,
    );

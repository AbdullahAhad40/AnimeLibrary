import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/repositories/settings_repository.dart';
import '../bootstrap/app_bootstrap.dart';

/// Holds the selected [ThemeMode] and persists changes in the settings table.
class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final bootstrap = ref.watch(appBootstrapProvider);
    return bootstrap.value?.initialThemeMode ?? ThemeMode.system;
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final previousMode = state;
    state = mode;
    try {
      await ref.read(settingsRepositoryProvider).setThemeMode(mode);
    } catch (_) {
      state = previousMode;
      rethrow;
    }
  }
}

final themeModeControllerProvider =
    NotifierProvider<ThemeModeController, ThemeMode>(ThemeModeController.new);

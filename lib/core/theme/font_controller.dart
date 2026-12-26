import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/settings_repository.dart';
import '../bootstrap/app_bootstrap.dart';
import '../preferences/preference_write_queue.dart';
import 'app_font.dart';

/// Owns the app font selection with serialized, version-guarded writes to
/// the `app_font` setting.
class AppFontController extends Notifier<AppFont> {
  PreferenceWriteQueue<AppFont>? _queue;
  AppFont? _current;

  @override
  AppFont build() {
    final bootstrap = ref.watch(appBootstrapProvider).value;
    final existing = _current;
    if (existing == null) {
      final initial = bootstrap?.initialFont ?? AppFont.system;
      _queue = PreferenceWriteQueue<AppFont>(initialValue: initial);
      _current = initial;
      return initial;
    }
    if (bootstrap == null) {
      return existing;
    }
    final queue = _queue!;
    final next = queue.latestVersion == 0 ? bootstrap.initialFont : existing;
    queue.seedConfirmed(
      queue.latestVersion == 0 ? next : bootstrap.initialFont,
    );
    _current = next;
    return next;
  }

  /// Selects [font] and persists it to `app_font`.
  Future<void> setFont(AppFont font) async {
    final current = _current ?? state;
    if (font == current) {
      return;
    }
    _current = font;
    state = font;
    final repository = ref.read(settingsRepositoryProvider);
    await _queue!.submit(
      value: font,
      persist: repository.setAppFont,
      onRevert: (confirmed) {
        if (!ref.mounted) {
          return;
        }
        _current = confirmed;
        state = confirmed;
      },
    );
  }
}

final appFontControllerProvider = NotifierProvider<AppFontController, AppFont>(
  AppFontController.new,
);

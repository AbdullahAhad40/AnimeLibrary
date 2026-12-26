import 'dart:async';

import 'package:anime_library/core/theme/app_font.dart';
import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/repositories/settings_repository.dart';

/// A single delayed and optionally failing write for
/// [ControlledSettingsRepository].
class ControlledWrite {
  ControlledWrite({this.shouldFail = false});

  final bool shouldFail;
  final Completer<void> started = Completer<void>();
  final Completer<void> _release = Completer<void>();

  void release() {
    if (!_release.isCompleted) {
      _release.complete();
    }
  }

  Future<void> waitForRelease() => _release.future;
}

/// Settings repository whose appearance writes can be held open or failed
/// while still persisting successful writes to the test database.
class ControlledSettingsRepository extends SettingsRepository {
  ControlledSettingsRepository(super.db);

  final List<({String key, String value})> writes =
      <({String key, String value})>[];
  final List<String> writeOrder = <String>[];
  final Map<String, List<ControlledWrite>> _gates =
      <String, List<ControlledWrite>>{};

  void gateNext(String key, ControlledWrite gate) {
    _gates.putIfAbsent(key, () => <ControlledWrite>[]).add(gate);
  }

  Future<void> _beforeWrite(String key, String value) async {
    writes.add((key: key, value: value));
    writeOrder.add(key);
    final gates = _gates[key];
    if (gates == null || gates.isEmpty) {
      return;
    }
    final gate = gates.removeAt(0);
    if (!gate.started.isCompleted) {
      gate.started.complete();
    }
    await gate.waitForRelease();
    if (gate.shouldFail) {
      throw const PersistenceException('Simulated write failure.');
    }
  }

  @override
  Future<void> setDarkPalette(AppPalette palette) async {
    await _beforeWrite(SettingKeys.darkPalette, palette.id);
    await super.setDarkPalette(palette);
  }

  @override
  Future<void> setLightPalette(AppPalette palette) async {
    await _beforeWrite(SettingKeys.lightPalette, palette.id);
    await super.setLightPalette(palette);
  }

  @override
  Future<void> setAppFont(AppFont font) async {
    await _beforeWrite(SettingKeys.appFont, font.id);
    await super.setAppFont(font);
  }
}

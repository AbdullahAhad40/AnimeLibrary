import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('defines the ten palettes with exact ids, labels, and seed colors', () {
    const expected = <String, (String, Color)>{
      'default': ('Default', Color(0xFF00BCD4)),
      'white': ('White', Color(0xFFFFFFFF)),
      'cyan': ('Cyan', Color(0xFF0097A7)),
      'purple': ('Purple', Color(0xFF6750A4)),
      'orange': ('Orange', Color(0xFFFB8C00)),
      'blue': ('Blue', Color(0xFF2196F3)),
      'green': ('Green', Color(0xFF4CAF50)),
      'rose': ('Rose', Color(0xFFE91E63)),
      'red': ('Red', Color(0xFFF44336)),
      'yellow': ('Yellow', Color(0xFFFBC02D)),
    };

    expect(AppPalette.values, hasLength(10));
    expect(AppPalette.values.map((palette) => palette.id).toSet(), {
      for (final entry in expected.entries) entry.key,
    });
    for (final palette in AppPalette.values) {
      final entry = expected[palette.id];
      expect(entry, isNotNull, reason: 'unexpected palette id ${palette.id}');
      expect(palette.label, entry!.$1);
      expect(palette.seed, entry.$2);
    }
  });

  test('default palette seed matches AppTheme.seedColor', () {
    expect(AppPalette.defaultPalette.seed, AppTheme.seedColor);
  });

  test('parse round-trips every id and falls back to default', () {
    for (final palette in AppPalette.values) {
      expect(AppPalette.parse(palette.id), palette);
    }
    expect(AppPalette.parse(null), AppPalette.defaultPalette);
    expect(AppPalette.parse(''), AppPalette.defaultPalette);
    expect(AppPalette.parse('unknown'), AppPalette.defaultPalette);
    expect(AppPalette.parse('Purple'), AppPalette.defaultPalette);
  });
}

import 'dart:math' as math;

import 'package:anime_library/core/theme/app_palette.dart';
import 'package:anime_library/core/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _linear(double component) {
  if (component <= 0.03928) {
    return component / 12.92;
  }
  return math.pow((component + 0.055) / 1.055, 2.4).toDouble();
}

double contrastRatio(Color a, Color b) {
  final luminanceA =
      0.2126 * _linear(a.r) + 0.7152 * _linear(a.g) + 0.0722 * _linear(a.b);
  final luminanceB =
      0.2126 * _linear(b.r) + 0.7152 * _linear(b.g) + 0.0722 * _linear(b.b);
  final lighter = math.max(luminanceA, luminanceB);
  final darker = math.min(luminanceA, luminanceB);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    for (final palette in AppPalette.values) {
      test('${brightness.name} ${palette.id} meets text contrast', () {
        final scheme = brightness == Brightness.light
            ? AppTheme.light(seedColor: palette.seed).colorScheme
            : AppTheme.dark(seedColor: palette.seed).colorScheme;
        final pairs = <String, (Color, Color)>{
          'primary/onPrimary': (scheme.onPrimary, scheme.primary),
          'primaryContainer/onPrimaryContainer': (
            scheme.onPrimaryContainer,
            scheme.primaryContainer,
          ),
          'secondary/onSecondary': (scheme.onSecondary, scheme.secondary),
          'secondaryContainer/onSecondaryContainer': (
            scheme.onSecondaryContainer,
            scheme.secondaryContainer,
          ),
          'tertiary/onTertiary': (scheme.onTertiary, scheme.tertiary),
          'surface/onSurface': (scheme.onSurface, scheme.surface),
          'surfaceContainerLow/onSurface': (
            scheme.onSurface,
            scheme.surfaceContainerLow,
          ),
          'surfaceContainer/onSurface': (
            scheme.onSurface,
            scheme.surfaceContainer,
          ),
          'surfaceContainerHigh/onSurface': (
            scheme.onSurface,
            scheme.surfaceContainerHigh,
          ),
          'surfaceContainerHigh/onSurfaceVariant': (
            scheme.onSurfaceVariant,
            scheme.surfaceContainerHigh,
          ),
          'surfaceContainerHighest/onSurfaceVariant': (
            scheme.onSurfaceVariant,
            scheme.surfaceContainerHighest,
          ),
          'error/onError': (scheme.onError, scheme.error),
          'errorContainer/onErrorContainer': (
            scheme.onErrorContainer,
            scheme.errorContainer,
          ),
        };
        final failures = <String>[];
        for (final entry in pairs.entries) {
          final ratio = contrastRatio(entry.value.$1, entry.value.$2);
          if (ratio < 4.5) {
            failures.add('${entry.key}: ${ratio.toStringAsFixed(2)}');
          }
        }
        expect(
          failures,
          isEmpty,
          reason: '${brightness.name} ${palette.id} contrast failures',
        );
      });

      test('${brightness.name} ${palette.id} text and icons on app surfaces', () {
        final scheme = brightness == Brightness.light
            ? AppTheme.light(seedColor: palette.seed).colorScheme
            : AppTheme.dark(seedColor: palette.seed).colorScheme;
        final surfaces = <String, Color>{
          'surface': scheme.surface,
          'surfaceContainerLowest': scheme.surfaceContainerLowest,
          'surfaceContainerLow': scheme.surfaceContainerLow,
          'surfaceContainer': scheme.surfaceContainer,
          'surfaceContainerHigh': scheme.surfaceContainerHigh,
          'surfaceContainerHighest': scheme.surfaceContainerHighest,
        };

        // Body and label text used on cards, sheets, and the scaffold.
        final textFailures = <String>[];
        for (final surface in surfaces.entries) {
          for (final foreground in <String, Color>{
            'onSurface': scheme.onSurface,
            'onSurfaceVariant': scheme.onSurfaceVariant,
          }.entries) {
            final ratio = contrastRatio(foreground.value, surface.value);
            if (ratio < 4.5) {
              textFailures.add(
                '${foreground.key}/${surface.key}: '
                '${ratio.toStringAsFixed(2)}',
              );
            }
          }
        }
        expect(
          textFailures,
          isEmpty,
          reason:
              '${brightness.name} ${palette.id} surface text contrast failures',
        );

        // Icons and outlined controls need 3:1 against their background.
        final iconFailures = <String>[];
        final iconForegrounds = <String, Color>{
          'primary': scheme.primary,
          'error': scheme.error,
          'outline': scheme.outline,
        };
        for (final surfaceKey in [
          'surface',
          'surfaceContainerHigh',
          'surfaceContainerHighest',
        ]) {
          for (final foreground in iconForegrounds.entries) {
            final ratio = contrastRatio(
              foreground.value,
              surfaces[surfaceKey]!,
            );
            if (ratio < 3.0) {
              iconFailures.add(
                '${foreground.key}/$surfaceKey: ${ratio.toStringAsFixed(2)}',
              );
            }
          }
        }
        expect(
          iconFailures,
          isEmpty,
          reason:
              '${brightness.name} ${palette.id} icon contrast failures',
        );
      });
    }
  }
}

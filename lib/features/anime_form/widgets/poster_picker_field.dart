import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme_extensions.dart';

/// Poster preview with choose/change/remove controls.
///
/// [existingFilePath] is the resolved absolute path of the managed poster
/// already stored for the anime (if any). [newSourcePath] is a poster image
/// staged in memory until Save. Missing or undecodable files fall back to a
/// readable placeholder instead of throwing.
class PosterPickerField extends StatelessWidget {
  const PosterPickerField({
    super.key,
    required this.existingFilePath,
    required this.newSourcePath,
    required this.onChoose,
    required this.onRemove,
    this.enabled = true,
  });

  final String? existingFilePath;
  final String? newSourcePath;
  final VoidCallback onChoose;
  final VoidCallback onRemove;
  final bool enabled;

  bool get _hasPoster => newSourcePath != null || existingFilePath != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final warningColors = theme.extension<AppWarningColors>();
    final previewPath = newSourcePath ?? existingFilePath;
    final existingMissing =
        newSourcePath == null &&
        existingFilePath != null &&
        !_fileExists(existingFilePath!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Poster', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 180,
                height: 270,
                child: previewPath == null || existingMissing
                    ? _PosterPlaceholder(
                        key: const Key('poster-empty-placeholder'),
                        icon: existingMissing
                            ? Icons.broken_image_outlined
                            : Icons.image_outlined,
                        label: existingMissing
                            ? 'Poster file is missing'
                            : 'No poster selected',
                      )
                    : Image.file(
                        File(previewPath),
                        key: const Key('poster-preview'),
                        width: 180,
                        height: 270,
                        fit: BoxFit.cover,
                        cacheWidth: 400,
                        errorBuilder: (context, error, stackTrace) {
                          return const _PosterPlaceholder(
                            key: Key('poster-broken-placeholder'),
                            icon: Icons.broken_image_outlined,
                            label: 'Could not load poster',
                          );
                        },
                      ),
              ),
            ),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OutlinedButton.icon(
                    key: const Key('choose-poster-button'),
                    onPressed: enabled ? onChoose : null,
                    icon: const Icon(Icons.image_outlined),
                    label: Text(_hasPoster ? 'Change image' : 'Choose image'),
                  ),
                  if (_hasPoster) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      key: const Key('remove-poster-button'),
                      onPressed: enabled ? onRemove : null,
                      icon: const Icon(Icons.close),
                      label: const Text('Remove poster'),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'JPG, JPEG, PNG, or WebP. The image is copied into the '
                    'library when you save; the original file is not changed.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (existingMissing) ...[
                    const SizedBox(height: 10),
                    Text(
                      'The stored poster file could not be found. You can '
                      'choose a new image or save without changing the poster.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            warningColors?.warning ??
                            colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  static bool _fileExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder({
    super.key,
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 36, color: colorScheme.onSurfaceVariant),
              const SizedBox(height: 8),
              Text(
                label,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

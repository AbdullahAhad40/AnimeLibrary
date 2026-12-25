import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// One season row shown in the Season posters section.
class SeasonPosterRow {
  const SeasonPosterRow({
    required this.groupKey,
    required this.label,
    required this.videoCount,
    required this.previewFilePath,
    required this.hasPoster,
  });

  final String groupKey;
  final String label;
  final int videoCount;
  final String? previewFilePath;
  final bool hasPoster;

  String get countLabel =>
      videoCount == 1 ? '1 episode' : '$videoCount episodes';
}

/// Optional season posters list for subfolder groups (never Main).
class SeasonPostersSection extends StatelessWidget {
  const SeasonPostersSection({
    super.key,
    required this.rows,
    required this.enabled,
    required this.onChoose,
    required this.onRemove,
  });

  final List<SeasonPosterRow> rows;
  final bool enabled;
  final ValueChanged<String> onChoose;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      key: const Key('season-posters-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Season posters (optional)', style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        Text(
          'Seasons without a poster use the main poster.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) const SizedBox(height: 10),
          _SeasonPosterRowTile(
            row: rows[index],
            enabled: enabled,
            onChoose: () => onChoose(rows[index].groupKey),
            onRemove: () => onRemove(rows[index].groupKey),
          ),
        ],
      ],
    );
  }
}

class _SeasonPosterRowTile extends StatelessWidget {
  const _SeasonPosterRowTile({
    required this.row,
    required this.enabled,
    required this.onChoose,
    required this.onRemove,
  });

  final SeasonPosterRow row;
  final bool enabled;
  final VoidCallback onChoose;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previewPath = row.previewFilePath;
    final fileMissing = previewPath != null && !_fileExists(previewPath);

    return Row(
      key: ValueKey('season-poster-row-${row.groupKey}'),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            width: 48,
            height: 72,
            child: previewPath == null || fileMissing
                ? _SeasonPosterPlaceholder(
                    key: ValueKey('season-poster-placeholder-${row.groupKey}'),
                    icon: fileMissing
                        ? Icons.broken_image_outlined
                        : Icons.image_outlined,
                  )
                : Image.file(
                    File(previewPath),
                    key: ValueKey('season-poster-preview-${row.groupKey}'),
                    width: 48,
                    height: 72,
                    fit: BoxFit.cover,
                    cacheWidth: 160,
                    errorBuilder: (context, error, stackTrace) {
                      return _SeasonPosterPlaceholder(
                        key: ValueKey(
                          'season-poster-placeholder-${row.groupKey}',
                        ),
                        icon: Icons.broken_image_outlined,
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            '${row.label} · ${row.countLabel}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton(
          key: ValueKey('season-poster-choose-${row.groupKey}'),
          onPressed: enabled ? onChoose : null,
          child: Text(row.hasPoster ? 'Change image' : 'Choose image'),
        ),
        if (row.hasPoster)
          IconButton(
            key: ValueKey('season-poster-remove-${row.groupKey}'),
            tooltip: 'Remove season poster',
            onPressed: enabled ? onRemove : null,
            icon: const Icon(Icons.close),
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

class _SeasonPosterPlaceholder extends StatelessWidget {
  const _SeasonPosterPlaceholder({super.key, required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Center(
        child: Icon(icon, size: 20, color: colorScheme.onSurfaceVariant),
      ),
    );
  }
}

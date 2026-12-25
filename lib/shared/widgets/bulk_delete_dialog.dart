import 'package:material_ui/material_ui.dart';

/// Shows the shared bulk-delete confirmation dialog.
///
/// Returns `true` only when the user explicitly confirms. The wording makes
/// clear that only library records and managed poster thumbnails are removed
/// while original anime folders and video files are never touched.
Future<bool> showBulkDeleteAnimeDialog(
  BuildContext context, {
  required int count,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        key: const Key('bulk-delete-anime-dialog'),
        title: const Text('Delete selected anime?'),
        content: Text(
          'Remove $count selected anime from your library?\n\n'
          'Only library entries and managed thumbnails are removed: anime '
          'records, watch progress, categories, Home collection memberships, '
          "episode and season grouping data, and the library's copied main "
          'and season poster thumbnails.\n\n'
          'Your original anime folders and video files are never deleted, '
          'moved, renamed, or modified.\n\n'
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            key: const Key('bulk-delete-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('bulk-delete-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete selected'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

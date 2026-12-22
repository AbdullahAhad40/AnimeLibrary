import 'package:material_ui/material_ui.dart';

import '../../data/db/database.dart' show AnimeRecord;

/// Shows the delete confirmation dialog shared by the library and detail page.
///
/// Returns `true` only when the user explicitly confirms. The wording makes
/// clear that only the library record and its managed poster copy are removed
/// while the original anime folder and its files remain untouched.
Future<bool> showDeleteAnimeDialog(
  BuildContext context,
  AnimeRecord anime,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete anime?'),
      content: Text(
        'Remove "${anime.title}" from your library?\n\n'
        'Only removes it from the library. Your files are not deleted. '
        "The library's copied poster is also removed, while the original "
        'anime folder and its files remain untouched.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('confirm-delete-anime-button'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

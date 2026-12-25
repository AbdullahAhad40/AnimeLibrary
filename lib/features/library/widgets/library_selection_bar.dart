import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/anime_selection_bar.dart';

/// Bulk-action toolbar shown on the Anime Library while selection mode is on.
class LibrarySelectionBar extends StatelessWidget {
  const LibrarySelectionBar({
    super.key,
    required this.selectedCount,
    required this.visibleCount,
    required this.onSelectAll,
    required this.onClearSelection,
    required this.onFavouriteSelected,
    required this.onUnfavouriteSelected,
    required this.onDeleteSelected,
    required this.onDone,
  });

  final int selectedCount;
  final int visibleCount;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;
  final VoidCallback onFavouriteSelected;
  final VoidCallback onUnfavouriteSelected;
  final VoidCallback onDeleteSelected;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasSelection = selectedCount > 0;
    final hasVisible = visibleCount > 0;

    return AnimeSelectionBar(
      countKey: const Key('library-selection-count'),
      selectedCount: selectedCount,
      actions: [
        FilledButton.tonal(
          key: const Key('library-select-all-button'),
          onPressed: hasVisible ? onSelectAll : null,
          child: const Text('Select All'),
        ),
        OutlinedButton(
          key: const Key('library-clear-selection-button'),
          onPressed: hasSelection ? onClearSelection : null,
          child: const Text('Clear Selection'),
        ),
        OutlinedButton(
          key: const Key('library-favourite-selected-button'),
          onPressed: hasSelection ? onFavouriteSelected : null,
          child: const Text('Favourite selected'),
        ),
        OutlinedButton(
          key: const Key('library-unfavourite-selected-button'),
          onPressed: hasSelection ? onUnfavouriteSelected : null,
          child: const Text('Unfavourite selected'),
        ),
        OutlinedButton(
          key: const Key('library-delete-selected-button'),
          onPressed: hasSelection ? onDeleteSelected : null,
          style: OutlinedButton.styleFrom(foregroundColor: colorScheme.error),
          child: const Text('Delete selected'),
        ),
        TextButton(
          key: const Key('library-selection-done'),
          onPressed: onDone,
          child: const Text('Done'),
        ),
      ],
    );
  }
}

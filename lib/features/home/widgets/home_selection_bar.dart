import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/anime_selection_bar.dart';

/// Bulk-action toolbar shown on Home while selection mode is active.
///
/// Rendered for every Home collection. The remove action is context-aware:
/// `Remove from Home` on Default/Favourites and membership-only
/// `Remove from this collection` on custom collections.
class HomeSelectionBar extends StatelessWidget {
  const HomeSelectionBar({
    super.key,
    required this.selectedCount,
    required this.visibleCount,
    required this.isDefaultCollection,
    required this.onSelectAll,
    required this.onClearSelection,
    required this.onFavouriteSelected,
    required this.onUnfavouriteSelected,
    required this.onDeleteSelected,
    required this.onAddToCollections,
    required this.onRemoveFromHome,
    required this.onRemoveFromCollection,
    required this.onClear,
  });

  final int selectedCount;
  final int visibleCount;
  final bool isDefaultCollection;
  final VoidCallback onSelectAll;
  final VoidCallback onClearSelection;
  final VoidCallback onFavouriteSelected;
  final VoidCallback onUnfavouriteSelected;
  final VoidCallback onDeleteSelected;
  final VoidCallback onAddToCollections;
  final VoidCallback onRemoveFromHome;
  final VoidCallback onRemoveFromCollection;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasSelection = selectedCount > 0;
    final hasVisible = visibleCount > 0;

    return AnimeSelectionBar(
      countKey: const Key('home-selection-count'),
      selectedCount: selectedCount,
      actions: [
        FilledButton.tonalIcon(
          key: const Key('home-add-to-collections-button'),
          onPressed: hasSelection ? onAddToCollections : null,
          icon: const Icon(Icons.playlist_add_rounded, size: 18),
          label: const Text('Add to collections'),
        ),
        if (isDefaultCollection)
          OutlinedButton.icon(
            key: const Key('home-remove-from-home-button'),
            onPressed: hasSelection ? onRemoveFromHome : null,
            style: OutlinedButton.styleFrom(foregroundColor: colorScheme.error),
            icon: const Icon(Icons.remove_circle_outline, size: 18),
            label: const Text('Remove from Home'),
          )
        else
          OutlinedButton.icon(
            key: const Key('home-remove-from-collection-button'),
            onPressed: hasSelection ? onRemoveFromCollection : null,
            icon: const Icon(Icons.remove_circle_outline, size: 18),
            label: const Text('Remove from this collection'),
          ),
        TextButton(
          key: const Key('home-selection-clear'),
          onPressed: onClear,
          child: const Text('Done'),
        ),
        FilledButton.tonal(
          key: const Key('home-select-all-button'),
          onPressed: hasVisible ? onSelectAll : null,
          child: const Text('Select All'),
        ),
        OutlinedButton(
          key: const Key('home-clear-selection-button'),
          onPressed: hasSelection ? onClearSelection : null,
          child: const Text('Clear Selection'),
        ),
        OutlinedButton(
          key: const Key('home-favourite-selected-button'),
          onPressed: hasSelection ? onFavouriteSelected : null,
          child: const Text('Favourite selected'),
        ),
        OutlinedButton(
          key: const Key('home-unfavourite-selected-button'),
          onPressed: hasSelection ? onUnfavouriteSelected : null,
          child: const Text('Unfavourite selected'),
        ),
        OutlinedButton(
          key: const Key('home-delete-selected-button'),
          onPressed: hasSelection ? onDeleteSelected : null,
          style: OutlinedButton.styleFrom(foregroundColor: colorScheme.error),
          child: const Text('Delete from Library'),
        ),
      ],
    );
  }
}

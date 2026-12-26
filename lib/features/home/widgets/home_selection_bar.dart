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
    final hasSelection = selectedCount > 0;
    final hasVisible = visibleCount > 0;

    return AnimeSelectionBar(
      countKey: const Key('home-selection-count'),
      selectedCount: selectedCount,
      actions: [
        AnimeSelectionAction(
          key: const Key('home-add-to-collections-button'),
          label: 'Add to collections',
          icon: Icons.playlist_add_rounded,
          onPressed: onAddToCollections,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.tonal,
        ),
        if (isDefaultCollection)
          AnimeSelectionAction(
            key: const Key('home-remove-from-home-button'),
            label: 'Remove from Home',
            icon: Icons.remove_circle_outline,
            onPressed: onRemoveFromHome,
            isEnabled: hasSelection,
            emphasis: AnimeSelectionActionEmphasis.outlined,
            tone: AnimeSelectionActionTone.destructive,
          )
        else
          AnimeSelectionAction(
            key: const Key('home-remove-from-collection-button'),
            label: 'Remove from this collection',
            icon: Icons.remove_circle_outline,
            onPressed: onRemoveFromCollection,
            isEnabled: hasSelection,
            emphasis: AnimeSelectionActionEmphasis.outlined,
          ),
        AnimeSelectionAction(
          key: const Key('home-selection-clear'),
          label: 'Done',
          icon: Icons.done_rounded,
          onPressed: onClear,
          emphasis: AnimeSelectionActionEmphasis.text,
        ),
        AnimeSelectionAction(
          key: const Key('home-select-all-button'),
          label: 'Select All',
          icon: Icons.select_all_rounded,
          onPressed: onSelectAll,
          isEnabled: hasVisible,
          emphasis: AnimeSelectionActionEmphasis.tonal,
        ),
        AnimeSelectionAction(
          key: const Key('home-clear-selection-button'),
          label: 'Clear Selection',
          icon: Icons.deselect_rounded,
          onPressed: onClearSelection,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('home-favourite-selected-button'),
          label: 'Favourite selected',
          icon: Icons.favorite_rounded,
          onPressed: onFavouriteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('home-unfavourite-selected-button'),
          label: 'Unfavourite selected',
          icon: Icons.favorite_border_rounded,
          onPressed: onUnfavouriteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('home-delete-selected-button'),
          label: 'Delete from Library',
          icon: Icons.delete_outline_rounded,
          onPressed: onDeleteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
          tone: AnimeSelectionActionTone.destructive,
        ),
      ],
    );
  }
}

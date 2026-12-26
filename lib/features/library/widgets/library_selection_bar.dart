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
    final hasSelection = selectedCount > 0;
    final hasVisible = visibleCount > 0;

    return AnimeSelectionBar(
      countKey: const Key('library-selection-count'),
      selectedCount: selectedCount,
      actions: [
        AnimeSelectionAction(
          key: const Key('library-select-all-button'),
          label: 'Select All',
          icon: Icons.select_all_rounded,
          onPressed: onSelectAll,
          isEnabled: hasVisible,
          emphasis: AnimeSelectionActionEmphasis.tonal,
        ),
        AnimeSelectionAction(
          key: const Key('library-clear-selection-button'),
          label: 'Clear Selection',
          icon: Icons.deselect_rounded,
          onPressed: onClearSelection,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('library-favourite-selected-button'),
          label: 'Favourite selected',
          icon: Icons.favorite_rounded,
          onPressed: onFavouriteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('library-unfavourite-selected-button'),
          label: 'Unfavourite selected',
          icon: Icons.favorite_border_rounded,
          onPressed: onUnfavouriteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
        ),
        AnimeSelectionAction(
          key: const Key('library-delete-selected-button'),
          label: 'Delete selected',
          icon: Icons.delete_outline_rounded,
          onPressed: onDeleteSelected,
          isEnabled: hasSelection,
          emphasis: AnimeSelectionActionEmphasis.outlined,
          tone: AnimeSelectionActionTone.destructive,
        ),
        AnimeSelectionAction(
          key: const Key('library-selection-done'),
          label: 'Done',
          icon: Icons.done_rounded,
          onPressed: onDone,
          emphasis: AnimeSelectionActionEmphasis.text,
        ),
      ],
    );
  }
}

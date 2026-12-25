import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/library_sort.dart';
import '../../../data/db/database.dart' show Category;
import '../../../shared/widgets/anime_query_toolbar.dart';
import '../library_providers.dart';

const _libraryToolbarKeys = AnimeQueryToolbarKeys(
  searchField: Key('library-search-field'),
  searchClear: Key('library-search-clear'),
  sortMenu: Key('library-sort-menu'),
  sortOptionPrefix: 'library-sort-option-',
  filtersButton: Key('library-filters-button'),
  filtersActiveDot: Key('library-filters-active-dot'),
  resultCount: Key('library-result-count'),
  clearFilters: Key('library-clear-filters'),
  categoryChipPrefix: 'filter-chip-category-',
  statusChipPrefix: 'filter-chip-status-',
);

/// Search, sort, filter, count, refresh, and active-filter controls.
class LibraryToolbar extends ConsumerWidget {
  const LibraryToolbar({
    super.key,
    required this.searchController,
    required this.visibleCount,
    required this.totalCount,
    required this.enabled,
    required this.onOpenFilters,
    required this.onSortSelected,
  });

  final TextEditingController searchController;
  final int visibleCount;
  final int totalCount;
  final bool enabled;
  final VoidCallback onOpenFilters;
  final Future<void> Function(LibrarySortOption) onSortSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final filters = ref.watch(libraryFilterControllerProvider);
    final sort = ref.watch(librarySortControllerProvider);
    final categories =
        ref.watch(libraryCategoriesProvider).value ?? const <Category>[];
    final folderState = ref.watch(folderAvailabilityProvider);
    final controller = ref.read(libraryFilterControllerProvider.notifier);

    final refreshButton = IconButton(
      key: const Key('library-refresh-folders'),
      tooltip: folderState.isChecking
          ? 'Checking folders\u2026'
          : 'Refresh folder availability',
      onPressed: enabled && !folderState.isChecking
          ? () => unawaited(
              ref.read(folderAvailabilityProvider.notifier).refresh(),
            )
          : null,
      icon: Icon(
        folderState.isChecking
            ? Icons.hourglass_top_rounded
            : Icons.refresh_rounded,
      ),
    );

    return AnimeQueryToolbar(
      searchController: searchController,
      searchHint: 'Search anime',
      enabled: enabled,
      onQueryChanged: controller.setQuery,
      onClearQuery: controller.clearQuery,
      sort: sort,
      onSortSelected: onSortSelected,
      filters: filters,
      categories: categories,
      visibleCount: visibleCount,
      totalCount: totalCount,
      onOpenFilters: onOpenFilters,
      onRemoveCategory: controller.removeCategory,
      onRemoveWatchStatus: controller.removeWatchStatus,
      onSetFavoritesOnly: controller.setFavoritesOnly,
      onSetNoEpisodesOnly: controller.setNoEpisodesOnly,
      onSetMissingFolderOnly: controller.setMissingFolderOnly,
      onClearFilters: controller.clearFilters,
      keys: _libraryToolbarKeys,
      trailingAction: refreshButton,
      countTrailing:
          folderState.hasCompletedCheck && folderState.unknownCount > 0
          ? Text(
              '${folderState.unknownCount} folder(s) could not be checked.',
              key: const Key('library-unknown-folders-caption'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            )
          : null,
    );
  }
}

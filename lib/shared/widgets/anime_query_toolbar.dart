import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/models/library_sort.dart';
import '../../core/theme/app_layout.dart';
import '../../data/db/database.dart' show Category;
import '../../data/db/tables.dart';
import '../../features/library/library_models.dart';

/// Configurable widget keys for [AnimeQueryToolbar].
class AnimeQueryToolbarKeys {
  const AnimeQueryToolbarKeys({
    required this.searchField,
    required this.searchClear,
    required this.sortMenu,
    required this.sortOptionPrefix,
    required this.filtersButton,
    required this.filtersActiveDot,
    required this.resultCount,
    required this.clearFilters,
    required this.categoryChipPrefix,
    required this.statusChipPrefix,
    this.favoritesChip = const Key('filter-chip-favorites'),
    this.noEpisodesChip = const Key('filter-chip-no-episodes'),
    this.missingFolderChip = const Key('filter-chip-missing-folder'),
  });

  final Key searchField;
  final Key searchClear;
  final Key sortMenu;
  final String sortOptionPrefix;
  final Key filtersButton;
  final Key filtersActiveDot;
  final Key resultCount;
  final Key clearFilters;
  final String categoryChipPrefix;
  final String statusChipPrefix;
  final Key favoritesChip;
  final Key noEpisodesChip;
  final Key missingFolderChip;

  Key sortOptionKey(LibrarySortOption option) =>
      ValueKey('$sortOptionPrefix${option.name}');

  Key categoryChipKey(int categoryId) =>
      ValueKey('$categoryChipPrefix$categoryId');

  Key statusChipKey(String status) => ValueKey('$statusChipPrefix$status');
}

/// Provider-free search, sort, filter, count, and active-filter toolbar.
class AnimeQueryToolbar extends StatelessWidget {
  const AnimeQueryToolbar({
    super.key,
    required this.searchController,
    required this.searchHint,
    required this.enabled,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.sort,
    required this.onSortSelected,
    required this.filters,
    required this.categories,
    required this.visibleCount,
    required this.totalCount,
    required this.onOpenFilters,
    required this.onRemoveCategory,
    required this.onRemoveWatchStatus,
    required this.onSetFavoritesOnly,
    required this.onSetNoEpisodesOnly,
    required this.onSetMissingFolderOnly,
    required this.onClearFilters,
    required this.keys,
    this.trailingAction,
    this.countTrailing,
  });

  final TextEditingController searchController;
  final String searchHint;
  final bool enabled;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final LibrarySortOption sort;
  final Future<void> Function(LibrarySortOption) onSortSelected;
  final LibraryFilterState filters;
  final List<Category> categories;
  final int visibleCount;
  final int totalCount;
  final VoidCallback onOpenFilters;
  final ValueChanged<int> onRemoveCategory;
  final ValueChanged<String> onRemoveWatchStatus;
  final ValueChanged<bool> onSetFavoritesOnly;
  final ValueChanged<bool> onSetNoEpisodesOnly;
  final ValueChanged<bool> onSetMissingFolderOnly;
  final VoidCallback onClearFilters;
  final AnimeQueryToolbarKeys keys;

  /// Optional trailing control (for example, a folder refresh button).
  final Widget? trailingAction;

  /// Optional caption shown beside the result count.
  final Widget? countTrailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final searchField = TextField(
      key: keys.searchField,
      controller: searchController,
      enabled: enabled,
      textInputAction: TextInputAction.search,
      onChanged: onQueryChanged,
      decoration: InputDecoration(
        hintText: searchHint,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: filters.query.isEmpty
            ? null
            : IconButton(
                key: keys.searchClear,
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  searchController.clear();
                  onClearQuery();
                },
              ),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    final sortButton = _SortButton(
      sort: sort,
      enabled: enabled,
      keys: keys,
      onSelected: onSortSelected,
    );
    final filtersButton = _FiltersButton(
      activeGroups: filters.activeFilterGroupCount,
      enabled: enabled,
      keys: keys,
      onPressed: onOpenFilters,
    );
    final trailingAction = this.trailingAction;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        AppLayout.groupGap,
        AppLayout.pagePadding,
        0,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth < AppLayout.narrowBreakpoint) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    searchField,
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        sortButton,
                        filtersButton,
                        ?trailingAction,
                      ],
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 12),
                  sortButton,
                  const SizedBox(width: 8),
                  filtersButton,
                  if (trailingAction != null) ...[
                    const SizedBox(width: 4),
                    trailingAction,
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$visibleCount of $totalCount anime',
                key: keys.resultCount,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              ?countTrailing,
            ],
          ),
          if (filters.hasActiveFilters) ...[
            const SizedBox(height: 8),
            _ActiveFilterChips(
              filters: filters,
              categories: categories,
              keys: keys,
              onRemoveCategory: onRemoveCategory,
              onRemoveWatchStatus: onRemoveWatchStatus,
              onSetFavoritesOnly: onSetFavoritesOnly,
              onSetNoEpisodesOnly: onSetNoEpisodesOnly,
              onSetMissingFolderOnly: onSetMissingFolderOnly,
              onClearFilters: onClearFilters,
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({
    required this.sort,
    required this.enabled,
    required this.keys,
    required this.onSelected,
  });

  final LibrarySortOption sort;
  final bool enabled;
  final AnimeQueryToolbarKeys keys;
  final Future<void> Function(LibrarySortOption) onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopupMenuButton<LibrarySortOption>(
      key: keys.sortMenu,
      tooltip: 'Sort',
      enabled: enabled,
      onSelected: (option) => unawaited(onSelected(option)),
      itemBuilder: (context) => [
        for (final option in LibrarySortOption.values)
          PopupMenuItem<LibrarySortOption>(
            key: keys.sortOptionKey(option),
            value: option,
            child: Text(librarySortLabel(option)),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.sort_rounded, size: 18),
            const SizedBox(width: 6),
            Text(librarySortLabel(sort)),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
    );
  }
}

class _FiltersButton extends StatelessWidget {
  const _FiltersButton({
    required this.activeGroups,
    required this.enabled,
    required this.keys,
    required this.onPressed,
  });

  final int activeGroups;
  final bool enabled;
  final AnimeQueryToolbarKeys keys;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      key: keys.filtersButton,
      onPressed: enabled ? onPressed : null,
      icon: const Icon(Icons.filter_list_rounded),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (activeGroups > 0) ...[
            Container(
              key: keys.filtersActiveDot,
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colorScheme.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(activeGroups == 0 ? 'Filters' : 'Filters ($activeGroups)'),
        ],
      ),
    );
  }
}

class _ActiveFilterChips extends StatelessWidget {
  const _ActiveFilterChips({
    required this.filters,
    required this.categories,
    required this.keys,
    required this.onRemoveCategory,
    required this.onRemoveWatchStatus,
    required this.onSetFavoritesOnly,
    required this.onSetNoEpisodesOnly,
    required this.onSetMissingFolderOnly,
    required this.onClearFilters,
  });

  final LibraryFilterState filters;
  final List<Category> categories;
  final AnimeQueryToolbarKeys keys;
  final ValueChanged<int> onRemoveCategory;
  final ValueChanged<String> onRemoveWatchStatus;
  final ValueChanged<bool> onSetFavoritesOnly;
  final ValueChanged<bool> onSetNoEpisodesOnly;
  final ValueChanged<bool> onSetMissingFolderOnly;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final activeCategories = [
      for (final category in categories)
        if (filters.categoryIds.contains(category.id)) category,
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final category in activeCategories)
          InputChip(
            key: keys.categoryChipKey(category.id),
            label: Text(category.name),
            onDeleted: () => onRemoveCategory(category.id),
          ),
        for (final status in WatchStatusValues.all)
          if (filters.watchStatuses.contains(status))
            InputChip(
              key: keys.statusChipKey(status),
              label: Text(watchStatusLabel(status)),
              onDeleted: () => onRemoveWatchStatus(status),
            ),
        if (filters.favoritesOnly)
          InputChip(
            key: keys.favoritesChip,
            label: const Text('Favourites'),
            onDeleted: () => onSetFavoritesOnly(false),
          ),
        if (filters.noEpisodesOnly)
          InputChip(
            key: keys.noEpisodesChip,
            label: const Text('No episodes'),
            onDeleted: () => onSetNoEpisodesOnly(false),
          ),
        if (filters.missingFolderOnly)
          InputChip(
            key: keys.missingFolderChip,
            label: const Text('Folder missing'),
            onDeleted: () => onSetMissingFolderOnly(false),
          ),
        TextButton(
          key: keys.clearFilters,
          onPressed: onClearFilters,
          child: const Text('Clear all'),
        ),
      ],
    );
  }
}


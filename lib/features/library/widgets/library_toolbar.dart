import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/models/library_sort.dart';
import '../../../core/theme/app_layout.dart';
import '../../../data/db/database.dart' show Category;
import '../../../data/db/tables.dart';
import '../library_models.dart';
import '../library_providers.dart';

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

    final searchField = TextField(
      key: const Key('library-search-field'),
      controller: searchController,
      enabled: enabled,
      textInputAction: TextInputAction.search,
      onChanged: (value) =>
          ref.read(libraryFilterControllerProvider.notifier).setQuery(value),
      decoration: InputDecoration(
        hintText: 'Search anime',
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: filters.query.isEmpty
            ? null
            : IconButton(
                key: const Key('library-search-clear'),
                tooltip: 'Clear search',
                icon: const Icon(Icons.close_rounded),
                onPressed: () {
                  searchController.clear();
                  ref
                      .read(libraryFilterControllerProvider.notifier)
                      .clearQuery();
                },
              ),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
    final sortButton = _SortButton(
      sort: sort,
      enabled: enabled,
      onSelected: onSortSelected,
    );
    final filtersButton = _FiltersButton(
      activeGroups: filters.activeFilterGroupCount,
      enabled: enabled,
      onPressed: onOpenFilters,
    );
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
                      children: [sortButton, filtersButton, refreshButton],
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
                  const SizedBox(width: 4),
                  refreshButton,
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
                key: const Key('library-result-count'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              if (folderState.hasCompletedCheck && folderState.unknownCount > 0)
                Text(
                  '${folderState.unknownCount} folder(s) could not be checked.',
                  key: const Key('library-unknown-folders-caption'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          if (filters.hasActiveFilters) ...[
            const SizedBox(height: 8),
            _ActiveFilterChips(filters: filters, categories: categories),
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
    required this.onSelected,
  });

  final LibrarySortOption sort;
  final bool enabled;
  final Future<void> Function(LibrarySortOption) onSelected;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return PopupMenuButton<LibrarySortOption>(
      key: const Key('library-sort-menu'),
      tooltip: 'Sort',
      enabled: enabled,
      onSelected: (option) => unawaited(onSelected(option)),
      itemBuilder: (context) => [
        for (final option in LibrarySortOption.values)
          PopupMenuItem<LibrarySortOption>(
            key: ValueKey('library-sort-option-${option.name}'),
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
    required this.onPressed,
  });

  final int activeGroups;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      key: const Key('library-filters-button'),
      onPressed: enabled ? onPressed : null,
      icon: const Icon(Icons.filter_list_rounded),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (activeGroups > 0) ...[
            Container(
              key: const Key('library-filters-active-dot'),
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

class _ActiveFilterChips extends ConsumerWidget {
  const _ActiveFilterChips({required this.filters, required this.categories});

  final LibraryFilterState filters;
  final List<Category> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(libraryFilterControllerProvider.notifier);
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
            key: ValueKey('filter-chip-category-${category.id}'),
            label: Text(category.name),
            onDeleted: () => controller.removeCategory(category.id),
          ),
        for (final status in WatchStatusValues.all)
          if (filters.watchStatuses.contains(status))
            InputChip(
              key: ValueKey('filter-chip-status-$status'),
              label: Text(watchStatusLabel(status)),
              onDeleted: () => controller.removeWatchStatus(status),
            ),
        if (filters.favoritesOnly)
          InputChip(
            key: const Key('filter-chip-favorites'),
            label: const Text('Favourites'),
            onDeleted: () => controller.setFavoritesOnly(false),
          ),
        if (filters.noEpisodesOnly)
          InputChip(
            key: const Key('filter-chip-no-episodes'),
            label: const Text('No episodes'),
            onDeleted: () => controller.setNoEpisodesOnly(false),
          ),
        if (filters.missingFolderOnly)
          InputChip(
            key: const Key('filter-chip-missing-folder'),
            label: const Text('Folder missing'),
            onDeleted: () => controller.setMissingFolderOnly(false),
          ),
        TextButton(
          key: const Key('library-clear-filters'),
          onPressed: controller.clearFilters,
          child: const Text('Clear all'),
        ),
      ],
    );
  }
}

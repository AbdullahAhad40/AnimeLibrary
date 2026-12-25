import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show Category;
import '../../../shared/widgets/anime_query_toolbar.dart';
import '../../library/library_providers.dart';
import '../home_providers.dart';

const _homeToolbarKeys = AnimeQueryToolbarKeys(
  searchField: Key('home-search-field'),
  searchClear: Key('home-search-clear'),
  sortMenu: Key('home-sort-menu'),
  sortOptionPrefix: 'home-sort-option-',
  filtersButton: Key('home-filters-button'),
  filtersActiveDot: Key('home-filters-active-dot'),
  resultCount: Key('home-result-count'),
  clearFilters: Key('home-clear-filters'),
  categoryChipPrefix: 'home-filter-chip-category-',
  statusChipPrefix: 'home-filter-chip-status-',
);

/// Home collection search, sort, filter, count, and active-filter controls.
///
/// Used for the Default/Favourites collection and every custom collection.
class HomeCollectionToolbar extends ConsumerWidget {
  const HomeCollectionToolbar({
    super.key,
    required this.searchController,
    required this.visibleCount,
    required this.totalCount,
    required this.onOpenFilters,
  });

  final TextEditingController searchController;
  final int visibleCount;
  final int totalCount;
  final VoidCallback onOpenFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(homeCollectionFilterControllerProvider);
    final sort = ref.watch(homeCollectionSortControllerProvider);
    final categories =
        ref.watch(libraryCategoriesProvider).value ?? const <Category>[];
    final controller = ref.read(homeCollectionFilterControllerProvider.notifier);

    return AnimeQueryToolbar(
      searchController: searchController,
      searchHint: 'Search in this collection',
      enabled: true,
      onQueryChanged: controller.setQuery,
      onClearQuery: controller.clearQuery,
      sort: sort,
      onSortSelected: (option) async {
        ref.read(homeCollectionSortControllerProvider.notifier).setSort(option);
      },
      filters: filters,
      categories: categories,
      visibleCount: visibleCount,
      totalCount: totalCount,
      onOpenFilters: onOpenFilters,
      onRemoveCategory: controller.removeCategory,
      onRemoveWatchStatus: controller.removeWatchStatus,
      onSetFavoritesOnly: (_) {},
      onSetNoEpisodesOnly: (_) {},
      onSetMissingFolderOnly: (_) {},
      onClearFilters: controller.clearFilters,
      keys: _homeToolbarKeys,
    );
  }
}

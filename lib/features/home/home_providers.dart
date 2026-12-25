import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/library_sort.dart';
import '../../data/db/database.dart' show HomeTab;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/episode_repository.dart';
import '../../data/repositories/home_collection_repository.dart';
import '../library/library_models.dart';
import '../library/library_providers.dart';
import '../library/library_query.dart';

/// Continue Watching entries for the Home row, kept live by the repository.
final continueWatchingProvider = StreamProvider<List<ContinueWatchingEntry>>((
  ref,
) {
  return ref.watch(episodeRepositoryProvider).watchContinueWatching();
});

/// Home collections (Default first, then custom collections in user order).
final homeCollectionsProvider = StreamProvider<List<HomeTab>>((ref) {
  return ref.watch(homeCollectionRepositoryProvider).watchCollections();
});

/// Collection memberships keyed by anime id.
final homeMembershipsProvider = StreamProvider<Map<int, Set<int>>>((ref) {
  return ref.watch(homeCollectionRepositoryProvider).watchMemberships();
});

/// Currently selected Home collection id; null falls back to Default.
class SelectedHomeCollectionController extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int collectionId) {
    state = collectionId;
  }
}

final selectedHomeCollectionProvider =
    NotifierProvider<SelectedHomeCollectionController, int?>(
      SelectedHomeCollectionController.new,
    );

/// Session-only search and filter state for the Home collections view.
///
/// Distinct from the Library filter controller. Home supports title search,
/// category filters, and watch-status filters only; the Library quick-filter
/// flags are never modified and always remain false.
class HomeCollectionFilterController extends Notifier<LibraryFilterState> {
  @override
  LibraryFilterState build() => const LibraryFilterState();

  void setQuery(String query) {
    state = state.copyWith(query: query);
  }

  void clearQuery() {
    state = state.copyWith(query: '');
  }

  void toggleCategory(int categoryId) {
    final ids = <int>{...state.categoryIds};
    if (!ids.remove(categoryId)) {
      ids.add(categoryId);
    }
    state = state.copyWith(categoryIds: ids);
  }

  void removeCategory(int categoryId) {
    final ids = <int>{...state.categoryIds}..remove(categoryId);
    state = state.copyWith(categoryIds: ids);
  }

  void setCategoryMatchMode(CategoryMatchMode mode) {
    state = state.copyWith(categoryMatchMode: mode);
  }

  void toggleWatchStatus(String status) {
    final statuses = <String>{...state.watchStatuses};
    if (!statuses.remove(status)) {
      statuses.add(status);
    }
    state = state.copyWith(watchStatuses: statuses);
  }

  void removeWatchStatus(String status) {
    final statuses = <String>{...state.watchStatuses}..remove(status);
    state = state.copyWith(watchStatuses: statuses);
  }

  /// Clears filters but keeps the title search.
  void clearFilters() {
    state = state.clearFilters();
  }

  /// Clears both filters and the title search.
  void clearAll() {
    state = state.clearAll();
  }
}

final homeCollectionFilterControllerProvider =
    NotifierProvider<HomeCollectionFilterController, LibraryFilterState>(
      HomeCollectionFilterController.new,
    );

/// Session-only sort state for the Home collections view.
///
/// Defaults to title A-Z and never reads or persists settings, keeping Home
/// sort independent from the Library sort preference.
class HomeCollectionSortController extends Notifier<LibrarySortOption> {
  @override
  LibrarySortOption build() => LibrarySortOption.titleAsc;

  void setSort(LibrarySortOption option) {
    state = option;
  }
}

final homeCollectionSortControllerProvider =
    NotifierProvider<HomeCollectionSortController, LibrarySortOption>(
      HomeCollectionSortController.new,
    );

/// Active Home collection resolved together with its filtered and sorted view.
class HomeCollectionView {
  HomeCollectionView({
    required this.collection,
    required this.defaultCollection,
    required LibraryView view,
  }) : view = view,
       visibleIds = Set<int>.unmodifiable({
         for (final entry in view.visible) entry.anime.id,
       });

  /// Currently active collection (Default/Favourites or a custom collection).
  final HomeTab collection;

  /// The built-in Default/Favourites collection.
  final HomeTab defaultCollection;

  /// Filtered, sorted view of entries belonging to [collection] only.
  final LibraryView view;

  /// Anime IDs visible in [view].
  final Set<int> visibleIds;

  bool get isDefault => collection.isDefault;

  /// Number of entries in [collection] before search/filters.
  int get total => view.total;

  List<AnimeLibraryEntry> get visible => view.visible;
}

/// Derives the active Home collection view from its own memberships.
///
/// Returns null until collections, memberships, and library entries are
/// available. Entries from other Home collections are never included.
final homeCollectionViewProvider = Provider<HomeCollectionView?>((ref) {
  final collections = ref.watch(homeCollectionsProvider).value;
  final memberships = ref.watch(homeMembershipsProvider).value;
  final allEntries = ref.watch(libraryEntriesProvider).value;
  if (collections == null ||
      collections.isEmpty ||
      memberships == null ||
      allEntries == null) {
    return null;
  }

  final selectedId = ref.watch(selectedHomeCollectionProvider);
  final defaultCollection = collections.firstWhere(
    (collection) => collection.isDefault,
    orElse: () => collections.first,
  );
  final selectedCollection = collections.firstWhere(
    (collection) => collection.id == selectedId,
    orElse: () => defaultCollection,
  );

  final collectionEntries = <AnimeLibraryEntry>[];
  for (final entry in allEntries) {
    final collectionIds = memberships[entry.anime.id];
    if (collectionIds != null &&
        collectionIds.contains(selectedCollection.id)) {
      collectionEntries.add(entry);
    }
  }

  final filters = ref.watch(homeCollectionFilterControllerProvider);
  final sort = ref.watch(homeCollectionSortControllerProvider);
  final categories = ref.watch(libraryCategoriesProvider).value;
  final existingCategoryIds = categories == null
      ? const <int>{}
      : {for (final category in categories) category.id};

  final view = buildLibraryView(
    entries: collectionEntries,
    filters: filters,
    sort: sort,
    existingCategoryIds: existingCategoryIds,
  );

  return HomeCollectionView(
    collection: selectedCollection,
    defaultCollection: defaultCollection,
    view: view,
  );
});

import 'package:flutter/foundation.dart';

import '../../core/models/library_sort.dart';
import '../../data/db/tables.dart';

/// How selected categories are combined while filtering.
enum CategoryMatchMode { any, all }

/// Immutable search and filter state for the library page.
///
/// Only the sort preference is persisted; this state lives for the session.
@immutable
class LibraryFilterState {
  const LibraryFilterState({
    this.query = '',
    this.categoryIds = const <int>{},
    this.categoryMatchMode = CategoryMatchMode.any,
    this.watchStatuses = const <String>{},
    this.favoritesOnly = false,
    this.noEpisodesOnly = false,
    this.missingFolderOnly = false,
  });

  /// Raw title search text. Matching trims and lowercases it.
  final String query;
  final Set<int> categoryIds;
  final CategoryMatchMode categoryMatchMode;
  final Set<String> watchStatuses;
  final bool favoritesOnly;
  final bool noEpisodesOnly;
  final bool missingFolderOnly;

  bool get hasQuery => query.trim().isNotEmpty;

  bool get hasActiveFilters =>
      categoryIds.isNotEmpty ||
      watchStatuses.isNotEmpty ||
      favoritesOnly ||
      noEpisodesOnly ||
      missingFolderOnly;

  /// Number of active filter groups, used by the Filters button badge.
  int get activeFilterGroupCount {
    var count = 0;
    if (categoryIds.isNotEmpty) count++;
    if (watchStatuses.isNotEmpty) count++;
    if (favoritesOnly) count++;
    if (noEpisodesOnly) count++;
    if (missingFolderOnly) count++;
    return count;
  }

  LibraryFilterState copyWith({
    String? query,
    Set<int>? categoryIds,
    CategoryMatchMode? categoryMatchMode,
    Set<String>? watchStatuses,
    bool? favoritesOnly,
    bool? noEpisodesOnly,
    bool? missingFolderOnly,
  }) {
    return LibraryFilterState(
      query: query ?? this.query,
      categoryIds: categoryIds ?? this.categoryIds,
      categoryMatchMode: categoryMatchMode ?? this.categoryMatchMode,
      watchStatuses: watchStatuses ?? this.watchStatuses,
      favoritesOnly: favoritesOnly ?? this.favoritesOnly,
      noEpisodesOnly: noEpisodesOnly ?? this.noEpisodesOnly,
      missingFolderOnly: missingFolderOnly ?? this.missingFolderOnly,
    );
  }

  /// Clears filters while keeping the title search.
  LibraryFilterState clearFilters() => LibraryFilterState(query: query);

  /// Clears both filters and the title search.
  LibraryFilterState clearAll() => const LibraryFilterState();
}

/// Display label for a sort option.
String librarySortLabel(LibrarySortOption option) {
  return switch (option) {
    LibrarySortOption.titleAsc => 'Title A\u2013Z',
    LibrarySortOption.titleDesc => 'Title Z\u2013A',
    LibrarySortOption.recentlyAdded => 'Recently added',
    LibrarySortOption.recentlyEdited => 'Recently edited',
    LibrarySortOption.episodeCount => 'Episode count',
  };
}

/// Display label for a stored watch status value.
String watchStatusLabel(String status) {
  return switch (status) {
    WatchStatusValues.watching => 'Watching',
    WatchStatusValues.completed => 'Completed',
    WatchStatusValues.dropped => 'Dropped',
    _ => 'None',
  };
}

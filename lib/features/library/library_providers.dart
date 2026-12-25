import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/bootstrap/app_bootstrap.dart';
import '../../core/models/library_sort.dart';
import '../../data/db/database.dart' show Category;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/settings_repository.dart';
import '../../data/services/folder_status_service.dart';
import 'library_models.dart';
import 'library_query.dart';

/// Library records with their category IDs, ordered by the repository stream.
final libraryEntriesProvider = StreamProvider<List<AnimeLibraryEntry>>((ref) {
  return ref.watch(animeRepositoryProvider).watchLibraryEntries();
});

/// Categories used by the filter dialog, in their configured sort order.
final libraryCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(categoryRepositoryProvider).watchCategories();
});

/// Search and filter state for the library page.
class LibraryFilterController extends Notifier<LibraryFilterState> {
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

  void setFavoritesOnly(bool value) {
    state = state.copyWith(favoritesOnly: value);
  }

  void setNoEpisodesOnly(bool value) {
    state = state.copyWith(noEpisodesOnly: value);
  }

  void setMissingFolderOnly(bool value) {
    state = state.copyWith(missingFolderOnly: value);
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

final libraryFilterControllerProvider =
    NotifierProvider<LibraryFilterController, LibraryFilterState>(
      LibraryFilterController.new,
    );

/// Selected library sort, loaded from bootstrap and persisted on change.
class LibrarySortController extends Notifier<LibrarySortOption> {
  @override
  LibrarySortOption build() {
    final bootstrap = ref.watch(appBootstrapProvider);
    return bootstrap.value?.initialLibrarySort ?? LibrarySortOption.titleAsc;
  }

  Future<void> setSort(LibrarySortOption option) async {
    final previous = state;
    if (option == previous) {
      return;
    }
    state = option;
    try {
      await ref.read(settingsRepositoryProvider).setLibrarySort(option);
    } catch (_) {
      state = previous;
      rethrow;
    }
  }
}

final librarySortControllerProvider =
    NotifierProvider<LibrarySortController, LibrarySortOption>(
      LibrarySortController.new,
    );

/// Last completed folder snapshot plus the current check status.
@immutable
class FolderAvailabilityState {
  const FolderAvailabilityState({
    this.byPath = const <String, FolderAvailability>{},
    this.isChecking = false,
    this.hasCompletedCheck = false,
    this.unknownCount = 0,
  });

  /// Availability keyed by [normalizeFolderStatusPath] output.
  final Map<String, FolderAvailability> byPath;
  final bool isChecking;
  final bool hasCompletedCheck;

  /// Number of paths the last completed batch could not determine.
  final int unknownCount;

  FolderAvailabilityState copyWith({
    Map<String, FolderAvailability>? byPath,
    bool? isChecking,
    bool? hasCompletedCheck,
    int? unknownCount,
  }) {
    return FolderAvailabilityState(
      byPath: byPath ?? this.byPath,
      isChecking: isChecking ?? this.isChecking,
      hasCompletedCheck: hasCompletedCheck ?? this.hasCompletedCheck,
      unknownCount: unknownCount ?? this.unknownCount,
    );
  }
}

/// Runs bounded, single-flight folder checks for the current library.
///
/// The last completed snapshot stays available while a refresh runs, so the
/// grid never waits for folder checks. Requests made during a running batch are
/// coalesced into at most one follow-up that uses the latest folder paths.
class FolderAvailabilityController extends Notifier<FolderAvailabilityState> {
  Set<String> _latestPaths = const <String>{};
  bool _isRunning = false;
  bool _refreshQueued = false;
  bool _disposed = false;

  @override
  FolderAvailabilityState build() {
    ref.onDispose(() {
      _disposed = true;
    });
    ref.listen<AsyncValue<List<AnimeLibraryEntry>>>(
      libraryEntriesProvider,
      (previous, next) => _updatePaths(next.value),
      fireImmediately: true,
    );
    return const FolderAvailabilityState();
  }

  void _updatePaths(List<AnimeLibraryEntry>? entries) {
    final paths = <String>{
      for (final entry in entries ?? const <AnimeLibraryEntry>[])
        normalizeFolderStatusPath(entry.anime.folderPath),
    }..removeWhere((path) => path.isEmpty);
    _latestPaths = paths;

    if (_disposed || paths.isEmpty) {
      return;
    }
    // Deferring avoids reading or mutating state synchronously while the
    // provider graph is being built.
    Future<void>(() {
      if (_disposed || _latestPaths.isEmpty) {
        return;
      }
      final knownPaths = state.byPath.keys.toSet();
      if (state.hasCompletedCheck &&
          _latestPaths.difference(knownPaths).isEmpty) {
        return;
      }
      unawaited(refresh());
    });
  }

  /// Refreshes folder availability. Concurrent calls are coalesced.
  Future<void> refresh() async {
    if (_disposed) {
      return;
    }
    if (_isRunning) {
      _refreshQueued = true;
      return;
    }

    _isRunning = true;
    try {
      var started = false;
      do {
        _refreshQueued = false;
        final paths = _latestPaths;
        if (paths.isEmpty) {
          break;
        }
        if (!started) {
          started = true;
          state = state.copyWith(isChecking: true);
        }

        Map<String, FolderAvailability> result;
        try {
          result = await ref
              .read(folderStatusServiceProvider)
              .checkFolders(paths);
        } catch (_) {
          result = const <String, FolderAvailability>{};
        }
        if (_disposed) {
          return;
        }

        if (result.isEmpty) {
          // Keep the previous snapshot when a batch produced no usable data.
          state = state.copyWith(isChecking: _refreshQueued);
          continue;
        }

        state = FolderAvailabilityState(
          byPath: Map<String, FolderAvailability>.unmodifiable(result),
          isChecking: _refreshQueued,
          hasCompletedCheck: true,
          unknownCount: result.values
              .where((status) => status == FolderAvailability.unknown)
              .length,
        );
      } while (_refreshQueued && !_disposed);
    } finally {
      _isRunning = false;
      if (!_disposed && state.isChecking) {
        state = state.copyWith(isChecking: false);
      }
    }
  }
}

final folderAvailabilityProvider =
    NotifierProvider<FolderAvailabilityController, FolderAvailabilityState>(
      FolderAvailabilityController.new,
    );

/// Filtered and sorted library view derived from the current query state.
///
/// Returns an empty view while entries are still loading or unavailable; the
/// page reads loading/error state from [libraryEntriesProvider] directly.
final libraryViewProvider = Provider<LibraryView>((ref) {
  final entries =
      ref.watch(libraryEntriesProvider).value ??
      const <AnimeLibraryEntry>[];
  final categories = ref.watch(libraryCategoriesProvider).value;
  final filters = ref.watch(libraryFilterControllerProvider);
  final sort = ref.watch(librarySortControllerProvider);
  final folderState = ref.watch(folderAvailabilityProvider);
  return buildLibraryView(
    entries: entries,
    filters: filters,
    sort: sort,
    folderAvailability: folderState.byPath,
    existingCategoryIds: categories == null
        ? const <int>{}
        : {for (final category in categories) category.id},
  );
});

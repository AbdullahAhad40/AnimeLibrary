import '../../core/models/library_sort.dart';
import '../../data/db/database.dart' show AnimeRecord;
import '../../data/repositories/anime_repository.dart';
import '../../data/services/folder_status_service.dart';
import 'library_models.dart';

/// The filtered, sorted result of applying the library query.
class LibraryView {
  LibraryView({required List<AnimeLibraryEntry> visible, required this.total})
    : visible = List<AnimeLibraryEntry>.unmodifiable(visible);

  /// Entries matching search, filters, and the selected sort.
  final List<AnimeLibraryEntry> visible;

  /// Total number of records in the library, before search or filters.
  final int total;

  bool get isEmpty => visible.isEmpty;
}

/// Applies search, filters, and sorting to [entries].
///
/// This pure function is the unit-test surface for the library query layer; the
/// page only renders its result.
LibraryView buildLibraryView({
  required List<AnimeLibraryEntry> entries,
  required LibraryFilterState filters,
  required LibrarySortOption sort,
  Map<String, FolderAvailability> folderAvailability = const {},
  Set<int> existingCategoryIds = const {},
}) {
  final query = filters.query.trim().toLowerCase();
  final selectedCategoryIds = filters.categoryIds.intersection(
    existingCategoryIds,
  );

  final visible = <AnimeLibraryEntry>[];
  for (final entry in entries) {
    final anime = entry.anime;

    if (query.isNotEmpty && !anime.title.toLowerCase().contains(query)) {
      continue;
    }

    // Deleted categories are ignored so a stale selection cannot hide the
    // entire library.
    if (selectedCategoryIds.isNotEmpty) {
      final matches = switch (filters.categoryMatchMode) {
        CategoryMatchMode.any => entry.categoryIds.any(
          selectedCategoryIds.contains,
        ),
        CategoryMatchMode.all => selectedCategoryIds.every(
          entry.categoryIds.contains,
        ),
      };
      if (!matches) {
        continue;
      }
    }

    if (filters.watchStatuses.isNotEmpty &&
        !filters.watchStatuses.contains(anime.watchStatus)) {
      continue;
    }
    if (filters.favoritesOnly && !anime.isFavorite) {
      continue;
    }
    if (filters.noEpisodesOnly && anime.videoCount != 0) {
      continue;
    }
    if (filters.missingFolderOnly) {
      final key = normalizeFolderStatusPath(anime.folderPath);
      if (folderAvailability[key] != FolderAvailability.missing) {
        continue;
      }
    }

    visible.add(entry);
  }

  visible.sort((a, b) => _compareEntries(a, b, sort));
  return LibraryView(visible: visible, total: entries.length);
}

int _compareEntries(
  AnimeLibraryEntry a,
  AnimeLibraryEntry b,
  LibrarySortOption sort,
) {
  final animeA = a.anime;
  final animeB = b.anime;

  return switch (sort) {
    LibrarySortOption.titleAsc => _compareTitles(animeA, animeB),
    LibrarySortOption.titleDesc => _compareTitles(animeB, animeA),
    LibrarySortOption.recentlyAdded => _compareRecent(
      animeA.createdAt,
      animeB.createdAt,
      animeA.id,
      animeB.id,
    ),
    LibrarySortOption.recentlyEdited => _compareRecent(
      animeA.updatedAt,
      animeB.updatedAt,
      animeA.id,
      animeB.id,
    ),
    LibrarySortOption.episodeCount => _compareEpisodeCounts(animeA, animeB),
  };
}

/// Case-insensitive title comparison with deterministic tie-breaking.
int _compareTitles(AnimeRecord a, AnimeRecord b) {
  final byLowercase = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  if (byLowercase != 0) {
    return byLowercase;
  }
  final byOriginal = a.title.compareTo(b.title);
  if (byOriginal != 0) {
    return byOriginal;
  }
  return a.id.compareTo(b.id);
}

int _compareRecent(DateTime aTime, DateTime bTime, int aId, int bId) {
  final byTime = bTime.compareTo(aTime);
  if (byTime != 0) {
    return byTime;
  }
  return bId.compareTo(aId);
}

/// Total episodes descending with nulls last, then title A-Z.
int _compareEpisodeCounts(AnimeRecord a, AnimeRecord b) {
  final totalA = a.episodeTotal;
  final totalB = b.episodeTotal;

  if (totalA == null && totalB == null) {
    return _compareTitles(a, b);
  }
  if (totalA == null) {
    return 1;
  }
  if (totalB == null) {
    return -1;
  }
  final byTotal = totalB.compareTo(totalA);
  if (byTotal != 0) {
    return byTotal;
  }
  return _compareTitles(a, b);
}

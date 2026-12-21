import 'dart:io';

import 'package:anime_library/core/models/library_sort.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/features/library/library_models.dart';
import 'package:anime_library/features/library/library_query.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

String animeFolder(String name) =>
    p.join(Directory.systemTemp.path, 'anime-library-query-tests', name);

AnimeLibraryEntry entry({
  required int id,
  required String title,
  Set<int> categoryIds = const <int>{},
  String watchStatus = WatchStatusValues.none,
  bool isFavorite = false,
  int? videoCount,
  int? episodeTotal,
  DateTime? createdAt,
  DateTime? updatedAt,
  String? folderPath,
}) {
  final created = createdAt ?? DateTime.utc(2025, 1, 1);
  return AnimeLibraryEntry(
    anime: AnimeRecord(
      id: id,
      title: title,
      folderPath: folderPath ?? animeFolder('show-$id'),
      thumbnailPath: null,
      description: null,
      episodeCurrent: null,
      episodeTotal: episodeTotal,
      watchStatus: watchStatus,
      isFavorite: isFavorite,
      videoCount: videoCount,
      lastScannedAt: null,
      createdAt: created,
      updatedAt: updatedAt ?? created,
    ),
    categoryIds: categoryIds,
  );
}

List<String> visibleTitles(
  List<AnimeLibraryEntry> entries, {
  LibraryFilterState filters = const LibraryFilterState(),
  LibrarySortOption sort = LibrarySortOption.titleAsc,
  Map<String, FolderAvailability> availability = const {},
  Set<int> existingCategoryIds = const {},
}) {
  final view = buildLibraryView(
    entries: entries,
    filters: filters,
    sort: sort,
    folderAvailability: availability,
    existingCategoryIds: existingCategoryIds,
  );
  return [for (final item in view.visible) item.anime.title];
}

void main() {
  group('search', () {
    final entries = [
      entry(id: 1, title: 'Frieren'),
      entry(id: 2, title: 'Bocchi the Rock'),
      entry(id: 3, title: '進撃の巨人'),
      entry(id: 4, title: '🎬 Emoji Show'),
      entry(id: 5, title: 'A Very Long Anime Title That Keeps Going'),
    ];

    test('is trimmed, case-insensitive, and a substring match', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(query: '  FRIEREN  '),
        ),
        ['Frieren'],
      );
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(query: 'rock'),
        ),
        ['Bocchi the Rock'],
      );
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(query: 'very long'),
        ),
        ['A Very Long Anime Title That Keeps Going'],
      );
    });

    test('handles Japanese, emoji, empty, and whitespace queries', () {
      expect(
        visibleTitles(entries, filters: const LibraryFilterState(query: '巨人')),
        ['進撃の巨人'],
      );
      expect(
        visibleTitles(entries, filters: const LibraryFilterState(query: '🎬')),
        ['🎬 Emoji Show'],
      );
      expect(
        visibleTitles(entries, filters: const LibraryFilterState(query: '   ')),
        hasLength(5),
      );
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(query: 'missing'),
        ),
        isEmpty,
      );
    });

    test('does not match folder paths', () {
      final withFolder = [
        entry(id: 1, title: 'Show', folderPath: animeFolder('secret-folder')),
      ];
      expect(
        visibleTitles(
          withFolder,
          filters: const LibraryFilterState(query: 'secret-folder'),
        ),
        isEmpty,
      );
    });
  });

  group('categories', () {
    final entries = [
      entry(id: 1, title: 'A', categoryIds: {1}),
      entry(id: 2, title: 'B', categoryIds: {2}),
      entry(id: 3, title: 'C', categoryIds: {1, 2}),
      entry(id: 4, title: 'D'),
    ];

    test('empty selection applies no constraint', () {
      expect(visibleTitles(entries, existingCategoryIds: {1, 2}), [
        'A',
        'B',
        'C',
        'D',
      ]);
    });

    test('any mode matches at least one selected category', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(categoryIds: {1, 2}),
          existingCategoryIds: {1, 2},
        ),
        ['A', 'B', 'C'],
      );
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(categoryIds: {2}),
          existingCategoryIds: {1, 2},
        ),
        ['B', 'C'],
      );
    });

    test('all mode requires every selected category', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(
            categoryIds: {1, 2},
            categoryMatchMode: CategoryMatchMode.all,
          ),
          existingCategoryIds: {1, 2},
        ),
        ['C'],
      );
    });

    test('a deleted category is ignored instead of hiding the library', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(categoryIds: {999}),
          existingCategoryIds: {1, 2},
        ),
        ['A', 'B', 'C', 'D'],
      );
      expect(
        visibleTitles(
          [
            entry(id: 1, title: 'A', categoryIds: {1}),
          ],
          filters: const LibraryFilterState(categoryIds: {1, 999}),
          existingCategoryIds: {1},
        ),
        ['A'],
      );
    });
  });

  group('status and quick filters', () {
    final entries = [
      entry(
        id: 1,
        title: 'Watching Favorite Zero',
        watchStatus: WatchStatusValues.watching,
        isFavorite: true,
        videoCount: 0,
      ),
      entry(
        id: 2,
        title: 'Completed',
        watchStatus: WatchStatusValues.completed,
        videoCount: null,
      ),
      entry(
        id: 3,
        title: 'Dropped',
        watchStatus: WatchStatusValues.dropped,
        videoCount: 5,
      ),
      entry(id: 4, title: 'None'),
    ];

    test('multiple watch statuses are ORed', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(
            watchStatuses: {
              WatchStatusValues.watching,
              WatchStatusValues.dropped,
            },
          ),
        ),
        ['Dropped', 'Watching Favorite Zero'],
      );
    });

    test('favourite, no-episode, and status constraints are ANDed', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(
            watchStatuses: {WatchStatusValues.watching},
            favoritesOnly: true,
            noEpisodesOnly: true,
          ),
        ),
        ['Watching Favorite Zero'],
      );
    });

    test('no-episodes matches only a zero video count', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(noEpisodesOnly: true),
        ),
        ['Watching Favorite Zero'],
      );
    });

    test('search and filters combine with AND', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(
            query: 'favorite',
            watchStatuses: {WatchStatusValues.watching},
            favoritesOnly: true,
          ),
        ),
        ['Watching Favorite Zero'],
      );
    });
  });

  group('missing folder', () {
    final existsPath = animeFolder('exists');
    final missingPath = animeFolder('missing');
    final unknownPath = animeFolder('unknown');
    final uncheckedPath = animeFolder('unchecked');
    final entries = [
      entry(id: 1, title: 'Exists', folderPath: existsPath),
      entry(id: 2, title: 'Missing', folderPath: missingPath),
      entry(id: 3, title: 'Unknown', folderPath: unknownPath),
      entry(id: 4, title: 'Unchecked', folderPath: uncheckedPath),
    ];
    final availability = <String, FolderAvailability>{
      normalizeFolderStatusPath(existsPath): FolderAvailability.exists,
      normalizeFolderStatusPath(missingPath): FolderAvailability.missing,
      normalizeFolderStatusPath(unknownPath): FolderAvailability.unknown,
    };

    test('only a definitive missing status matches', () {
      expect(
        visibleTitles(
          entries,
          filters: const LibraryFilterState(missingFolderOnly: true),
          availability: availability,
        ),
        ['Missing'],
      );
    });

    test('normalizes folder paths before lookup', () {
      final padded = p.join(existsPath, 'sub', '..');
      expect(
        visibleTitles(
          [entry(id: 1, title: 'Padded', folderPath: padded)],
          filters: const LibraryFilterState(missingFolderOnly: true),
          availability: {
            normalizeFolderStatusPath(existsPath): FolderAvailability.missing,
          },
        ),
        ['Padded'],
      );
    });
  });

  group('sorting', () {
    test('title sorts are case-insensitive and stable', () {
      final entries = [
        entry(id: 1, title: 'beta'),
        entry(id: 2, title: 'Alpha'),
        entry(id: 3, title: 'alpha'),
        entry(id: 4, title: 'Gamma'),
      ];
      expect(visibleTitles(entries), ['Alpha', 'alpha', 'beta', 'Gamma']);
      expect(visibleTitles(entries, sort: LibrarySortOption.titleDesc), [
        'Gamma',
        'beta',
        'alpha',
        'Alpha',
      ]);
    });

    test('recently added sorts by created time then descending id', () {
      final entries = [
        entry(id: 1, title: 'Old', createdAt: DateTime.utc(2025, 1, 1)),
        entry(id: 2, title: 'New', createdAt: DateTime.utc(2025, 3, 1)),
        entry(id: 3, title: 'Middle', createdAt: DateTime.utc(2025, 2, 1)),
        entry(id: 4, title: 'Tie New', createdAt: DateTime.utc(2025, 3, 1)),
      ];
      expect(visibleTitles(entries, sort: LibrarySortOption.recentlyAdded), [
        'Tie New',
        'New',
        'Middle',
        'Old',
      ]);
    });

    test('recently edited sorts by updated time then descending id', () {
      final entries = [
        entry(id: 1, title: 'Edited Old', updatedAt: DateTime.utc(2025, 1, 1)),
        entry(id: 2, title: 'Edited New', updatedAt: DateTime.utc(2025, 4, 1)),
        entry(id: 3, title: 'Edited Mid', updatedAt: DateTime.utc(2025, 3, 1)),
      ];
      expect(visibleTitles(entries, sort: LibrarySortOption.recentlyEdited), [
        'Edited New',
        'Edited Mid',
        'Edited Old',
      ]);
    });

    test('episode count sorts descending with nulls last and title ties', () {
      final entries = [
        entry(id: 1, title: 'Alpha', episodeTotal: 12),
        entry(id: 2, title: 'No Total', episodeTotal: null),
        entry(id: 3, title: 'Long', episodeTotal: 24),
        entry(id: 4, title: 'Zeta', episodeTotal: 12),
      ];
      expect(visibleTitles(entries, sort: LibrarySortOption.episodeCount), [
        'Long',
        'Alpha',
        'Zeta',
        'No Total',
      ]);
    });
  });

  test('reports visible and total counts', () {
    final entries = [
      entry(id: 1, title: 'Frieren', isFavorite: true),
      entry(id: 2, title: 'Bocchi'),
      entry(id: 3, title: 'Frieren Again', isFavorite: true),
    ];
    final view = buildLibraryView(
      entries: entries,
      filters: const LibraryFilterState(query: 'frieren', favoritesOnly: true),
      sort: LibrarySortOption.titleAsc,
    );
    expect(view.visible.map((item) => item.anime.title), [
      'Frieren',
      'Frieren Again',
    ]);
    expect(view.total, 3);
  });
}

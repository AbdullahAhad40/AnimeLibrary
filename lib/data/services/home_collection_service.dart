import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../repositories/home_collection_repository.dart';
import '../repositories/repository_exceptions.dart';
import 'anime_management_service.dart';

/// Summary of a Home removal action.
class HomeRemovalResult {
  const HomeRemovalResult({
    required this.removedCount,
    required this.deletedCount,
  });

  /// Number of anime removed from Home but kept in the library.
  final int removedCount;

  /// Number of anime permanently deleted from the database.
  final int deletedCount;
}

/// Coordinates Home-removal workflows with the existing safe deletion path.
///
/// Removing from Home without database deletion only clears favourite state
/// and collection memberships. Database deletion reuses
/// [AnimeManagementService.deleteAnime], which removes catalogue records,
/// episodes and managed posters while never touching original folders/videos.
class HomeCollectionService {
  HomeCollectionService(this._repository, this._animeManagement);

  final HomeCollectionRepository _repository;
  final AnimeManagementService _animeManagement;

  Future<HomeRemovalResult> removeFromHome(
    Iterable<int> animeIds, {
    required bool deleteFromDatabase,
  }) async {
    final ids = animeIds.toSet().toList()..sort();
    if (ids.isEmpty) {
      return const HomeRemovalResult(removedCount: 0, deletedCount: 0);
    }
    if (!deleteFromDatabase) {
      final removed = await _repository.removeFromHomeMemberships(ids);
      return HomeRemovalResult(removedCount: removed, deletedCount: 0);
    }
    var deleted = 0;
    for (final animeId in ids) {
      try {
        await _animeManagement.deleteAnime(animeId);
        deleted++;
      } on AnimeNotFoundException {
        // Already gone; nothing left to delete.
      }
    }
    return HomeRemovalResult(removedCount: 0, deletedCount: deleted);
  }
}

final homeCollectionServiceProvider = Provider<HomeCollectionService>((ref) {
  return HomeCollectionService(
    ref.watch(homeCollectionRepositoryProvider),
    ref.watch(animeManagementServiceProvider),
  );
});

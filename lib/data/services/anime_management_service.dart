import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../db/database.dart';
import '../db/tables.dart';
import '../repositories/anime_repository.dart';
import '../repositories/episode_repository.dart';
import '../repositories/repository_exceptions.dart';
import 'thumbnail_storage_service.dart';

export '../repositories/anime_repository.dart' show AnimeBulkFavoriteResult;

/// Outcome of a bulk library deletion.
class AnimeBulkDeleteResult {
  const AnimeBulkDeleteResult({
    required this.deletedCount,
    required this.missingCount,
  });

  /// Records that existed and were deleted.
  final int deletedCount;

  /// Requested IDs that were already gone and were skipped.
  final int missingCount;
}

/// One season poster change requested by the Add/Edit form.
///
/// A non-null [newSourcePath] copies and attaches a new image (replacing any
/// previous one). Otherwise [remove] clears the stored poster. Unchanged
/// seasons are omitted from [AnimeSaveInput.seasonPosterChanges].
class SeasonPosterChange {
  const SeasonPosterChange({
    required this.groupKey,
    this.newSourcePath,
    this.remove = false,
  });

  /// First-level folder name identifying the season; never `''` (Main).
  final String groupKey;

  /// Source image to copy into `userdata/thumbnails/`, if any.
  final String? newSourcePath;

  /// Whether the existing stored poster should be detached and removed.
  final bool remove;
}

/// Normalized values submitted by the Add/Edit anime form.
class AnimeSaveInput {
  const AnimeSaveInput({
    required this.title,
    required this.folderPath,
    this.description,
    this.episodeCurrent,
    this.episodeTotal,
    this.watchStatus = WatchStatusValues.none,
    this.isFavorite = false,
    this.categoryIds = const <int>[],
    this.newPosterSourcePath,
    this.removePoster = false,
    this.seasonPosterChanges = const <SeasonPosterChange>[],
  });

  final String title;
  final String folderPath;
  final String? description;
  final int? episodeCurrent;
  final int? episodeTotal;
  final String watchStatus;
  final bool isFavorite;
  final List<int> categoryIds;

  /// Source image selected in the form; copied only when saving succeeds.
  final String? newPosterSourcePath;

  /// Whether an existing managed poster should be detached and removed.
  final bool removePoster;

  /// Optional per-season poster changes; unchanged seasons are omitted.
  final List<SeasonPosterChange> seasonPosterChanges;
}

/// Coordinates anime form validation, poster storage, and transactional
/// persistence.
///
/// Existing posters (main and season) are only removed after the corresponding
/// database change commits. Newly copied posters are removed when persistence
/// fails. Original anime folders and source images are never modified.
class AnimeManagementService {
  AnimeManagementService({
    required this._repository,
    required this._thumbnailStorage,
    this._episodeRepository,
  });

  final AnimeRepository _repository;
  final ThumbnailStorageService _thumbnailStorage;
  final EpisodeRepository? _episodeRepository;

  Future<AnimeRecord> createAnime(AnimeSaveInput input) async {
    final prepared = await _prepareInput(input);
    final seasonChanges = prepared.seasonPosterChanges;
    String? newlyCopiedPoster;
    final copiedSeasonPosters = <String>[];
    try {
      return await _repository.createAnimeWithCategories(
        title: prepared.title,
        folderPath: prepared.folderPath,
        description: prepared.description,
        episodeCurrent: prepared.episodeCurrent,
        episodeTotal: prepared.episodeTotal,
        watchStatus: prepared.watchStatus,
        isFavorite: prepared.isFavorite,
        categoryIds: prepared.categoryIds,
        posterWriter: prepared.newPosterSourcePath == null
            ? null
            : (animeId) async {
                final stored = await _thumbnailStorage.copyPoster(
                  animeId: animeId,
                  sourcePath: prepared.newPosterSourcePath!,
                );
                newlyCopiedPoster = stored;
                return stored;
              },
        seasonPosterWriter: seasonChanges.isEmpty
            ? null
            : (animeId) async {
                await _applySeasonPosterChanges(
                  animeId: animeId,
                  changes: seasonChanges,
                  copiedStoredPaths: copiedSeasonPosters,
                );
              },
      );
    } catch (error) {
      await _cleanupNewSeasonPosters(copiedSeasonPosters);
      await _cleanupNewPoster(newlyCopiedPoster);
      if (error is RepositoryException) {
        rethrow;
      }
      throw PersistenceException(
        'Could not save the anime record.',
        cause: error,
      );
    }
  }

  Future<AnimeRecord> updateAnime({
    required int animeId,
    required AnimeSaveInput input,
  }) async {
    final prepared = await _prepareInput(input);
    final existing = await _repository.getAnimeById(animeId);
    if (existing == null) {
      throw AnimeNotFoundException(animeId);
    }

    final replacePoster = prepared.newPosterSourcePath != null;
    final seasonChanges = prepared.seasonPosterChanges;
    final previousSeasonPosters = seasonChanges.isEmpty
        ? const <String, String>{}
        : await _loadSeasonPosterMap(animeId);
    String? newlyCopiedPoster;
    final copiedSeasonPosters = <String>[];
    final AnimeRecord saved;
    try {
      saved = await _repository.updateAnimeWithCategories(
        animeId: animeId,
        title: prepared.title,
        folderPath: prepared.folderPath,
        description: prepared.description,
        episodeCurrent: prepared.episodeCurrent,
        episodeTotal: prepared.episodeTotal,
        watchStatus: prepared.watchStatus,
        isFavorite: prepared.isFavorite,
        categoryIds: prepared.categoryIds,
        removePoster: prepared.removePoster && !replacePoster,
        posterWriter: replacePoster
            ? (id) async {
                final stored = await _thumbnailStorage.copyPoster(
                  animeId: id,
                  sourcePath: prepared.newPosterSourcePath!,
                );
                newlyCopiedPoster = stored;
                return stored;
              }
            : null,
        seasonPosterWriter: seasonChanges.isEmpty
            ? null
            : (id) async {
                await _applySeasonPosterChanges(
                  animeId: id,
                  changes: seasonChanges,
                  copiedStoredPaths: copiedSeasonPosters,
                );
              },
      );
    } catch (error) {
      await _cleanupNewSeasonPosters(copiedSeasonPosters);
      await _cleanupNewPoster(newlyCopiedPoster);
      if (error is RepositoryException) {
        rethrow;
      }
      throw PersistenceException(
        'Could not update the anime record.',
        cause: error,
      );
    }

    final previousPoster = existing.thumbnailPath;
    if (previousPoster != null && previousPoster != saved.thumbnailPath) {
      await _deleteManagedPosterQuietly(previousPoster);
    }
    for (final change in seasonChanges) {
      await _deleteManagedPosterQuietly(previousSeasonPosters[change.groupKey]);
    }
    return saved;
  }

  Future<void> deleteAnime(int animeId) async {
    final existing = await _repository.getAnimeById(animeId);
    if (existing == null) {
      throw AnimeNotFoundException(animeId);
    }

    // Collect season poster paths first: the episode_group rows disappear
    // through ON DELETE CASCADE, so they cannot be read afterwards.
    final seasonPosters = await _loadSeasonPosterPaths(animeId);
    await _repository.deleteAnime(animeId);
    await _deleteManagedPosterQuietly(existing.thumbnailPath);
    for (final storedPath in seasonPosters) {
      await _deleteManagedPosterQuietly(storedPath);
    }
  }

  /// Deletes multiple library records, skipping IDs that are already gone.
  ///
  /// Each deletion reuses [deleteAnime], so managed main and season posters
  /// are removed after the database cascade while original anime folders and
  /// video files are never touched. Any failure other than a missing record
  /// propagates immediately.
  Future<AnimeBulkDeleteResult> deleteAnimes(Iterable<int> animeIds) async {
    final uniqueIds = animeIds.toSet().toList()..sort();
    var deletedCount = 0;
    var missingCount = 0;
    for (final animeId in uniqueIds) {
      try {
        await deleteAnime(animeId);
        deletedCount++;
      } on AnimeNotFoundException {
        missingCount++;
      }
    }
    return AnimeBulkDeleteResult(
      deletedCount: deletedCount,
      missingCount: missingCount,
    );
  }

  /// Replaces the season poster of `(animeId, groupKey)` with a copy of
  /// [sourcePath].
  ///
  /// Used by the detail page's inline poster control. The new image is copied
  /// as `<animeId>_s_<random6>.<ext>` before the `episode_group` row is
  /// updated; when either step fails the copied file is removed and the
  /// previous poster and database value stay untouched. The replaced file is
  /// deleted only after the database update succeeds.
  Future<void> setSeasonPoster({
    required int animeId,
    required String groupKey,
    required String sourcePath,
  }) async {
    final trimmedKey = groupKey.trim();
    if (trimmedKey.isEmpty) {
      throw const ValidationException(
        'The Main group always uses the main poster.',
      );
    }
    final trimmedSource = sourcePath.trim();
    if (trimmedSource.isEmpty) {
      throw const ValidationException('Choose a poster image.');
    }
    final repository = _episodeRepository;
    if (repository == null) {
      throw const PersistenceException('Could not save the season poster.');
    }
    final existing = await _repository.getAnimeById(animeId);
    if (existing == null) {
      throw AnimeNotFoundException(animeId);
    }

    final previousPoster = (await _loadSeasonPosterMap(animeId))[trimmedKey];
    String? copiedPoster;
    try {
      copiedPoster = await _thumbnailStorage.copyPoster(
        animeId: animeId,
        sourcePath: trimmedSource,
        season: true,
      );
      await repository.setGroupThumbnail(
        animeId: animeId,
        groupKey: trimmedKey,
        storedRelativePath: copiedPoster,
      );
    } catch (error) {
      await _cleanupNewPoster(copiedPoster);
      if (error is RepositoryException) {
        rethrow;
      }
      throw PersistenceException(
        'Could not save the season poster.',
        cause: error,
      );
    }

    if (previousPoster != null && previousPoster != copiedPoster) {
      await _deleteManagedPosterQuietly(previousPoster);
    }
  }

  Future<AnimeRecord?> findDuplicateFolder(
    String folderPath, {
    int? excludingAnimeId,
  }) {
    return _repository.findAnimeByFolderPath(
      folderPath,
      excludingAnimeId: excludingAnimeId,
    );
  }

  /// Re-links [animeId] to an explicitly chosen replacement folder.
  ///
  /// Only library metadata changes: the stored folder path is updated,
  /// cached `video_count`/`last_scanned_at` are cleared so the new folder is
  /// scanned, and `updated_at` is bumped. Poster data, categories, and every
  /// other field are preserved, and nothing on disk is moved or modified.
  Future<AnimeRecord> relinkFolder({
    required int animeId,
    required String newFolderPath,
  }) {
    final normalizedFolder = _validateSelectedFolder(newFolderPath);
    return _repository.updateAnimeFolderPath(
      animeId: animeId,
      folderPath: normalizedFolder,
    );
  }

  /// Toggles the favourite flag without touching any other field.
  Future<AnimeRecord> setFavorite({
    required int animeId,
    required bool isFavorite,
  }) {
    return _repository.setAnimeFavorite(
      animeId: animeId,
      isFavorite: isFavorite,
    );
  }

  /// Sets the favourite flag for multiple anime in one transaction.
  Future<AnimeBulkFavoriteResult> setFavorites({
    required Iterable<int> animeIds,
    required bool isFavorite,
  }) {
    return _repository.setAnimeFavorites(
      animeIds: animeIds,
      isFavorite: isFavorite,
    );
  }

  String _validateSelectedFolder(String folderPath) {
    final trimmed = folderPath.trim();
    if (trimmed.isEmpty) {
      throw const ValidationException('Choose an anime folder.');
    }
    if (!p.isAbsolute(trimmed)) {
      throw const ValidationException('Enter an absolute folder path.');
    }
    final normalizedFolder = p.normalize(trimmed);
    if (!_isExistingDirectory(normalizedFolder)) {
      throw const ValidationException(
        'The selected anime folder does not exist.',
      );
    }
    return normalizedFolder;
  }

  Future<AnimeSaveInput> _prepareInput(AnimeSaveInput input) async {
    final title = input.title.trim();
    if (title.isEmpty) {
      throw const ValidationException('Enter an anime title.');
    }

    final normalizedFolder = _validateSelectedFolder(input.folderPath);

    final episodeCurrent = input.episodeCurrent;
    if (episodeCurrent != null && episodeCurrent < 0) {
      throw const ValidationException(
        'Enter a whole number of episodes of 0 or more.',
      );
    }
    final episodeTotal = input.episodeTotal;
    if (episodeTotal != null && episodeTotal < 0) {
      throw const ValidationException(
        'Enter a whole number of episodes of 0 or more.',
      );
    }

    if (!WatchStatusValues.all.contains(input.watchStatus)) {
      throw const ValidationException('Invalid watch status.');
    }

    final newPosterSource = input.newPosterSourcePath?.trim();
    final hasNewPoster = newPosterSource != null && newPosterSource.isNotEmpty;
    if (hasNewPoster && input.removePoster) {
      throw const ValidationException(
        'Choose a new poster or remove the existing one, not both.',
      );
    }

    final description = input.description?.trim();
    return AnimeSaveInput(
      title: title,
      folderPath: normalizedFolder,
      description: description == null || description.isEmpty
          ? null
          : description,
      episodeCurrent: episodeCurrent,
      episodeTotal: episodeTotal,
      watchStatus: input.watchStatus,
      isFavorite: input.isFavorite,
      categoryIds: input.categoryIds.toSet().toList()..sort(),
      newPosterSourcePath: hasNewPoster ? newPosterSource : null,
      removePoster: input.removePoster && !hasNewPoster,
      seasonPosterChanges: _prepareSeasonPosterChanges(
        input.seasonPosterChanges,
      ),
    );
  }

  List<SeasonPosterChange> _prepareSeasonPosterChanges(
    List<SeasonPosterChange> changes,
  ) {
    final prepared = <String, SeasonPosterChange>{};
    for (final change in changes) {
      final groupKey = change.groupKey.trim();
      if (groupKey.isEmpty) {
        throw const ValidationException(
          'The Main group always uses the main poster.',
        );
      }
      final source = change.newSourcePath?.trim();
      final hasNewSource = source != null && source.isNotEmpty;
      if (!hasNewSource && !change.remove) {
        continue;
      }
      prepared[groupKey] = SeasonPosterChange(
        groupKey: groupKey,
        newSourcePath: hasNewSource ? source : null,
        remove: !hasNewSource && change.remove,
      );
    }
    return prepared.values.toList(growable: false);
  }

  /// Copies each new season image and upserts the matching `episode_group`
  /// row inside the active save transaction. Copied paths are recorded so a
  /// failed save can remove them again.
  Future<void> _applySeasonPosterChanges({
    required int animeId,
    required List<SeasonPosterChange> changes,
    required List<String> copiedStoredPaths,
  }) async {
    final repository = _episodeRepository;
    if (repository == null) {
      throw const PersistenceException('Could not save the season posters.');
    }
    for (final change in changes) {
      final source = change.newSourcePath;
      if (source != null) {
        final stored = await _thumbnailStorage.copyPoster(
          animeId: animeId,
          sourcePath: source,
          season: true,
        );
        copiedStoredPaths.add(stored);
        await repository.setGroupThumbnail(
          animeId: animeId,
          groupKey: change.groupKey,
          storedRelativePath: stored,
        );
      } else if (change.remove) {
        await repository.setGroupThumbnail(
          animeId: animeId,
          groupKey: change.groupKey,
          storedRelativePath: null,
        );
      }
    }
  }

  Future<Map<String, String>> _loadSeasonPosterMap(int animeId) async {
    final repository = _episodeRepository;
    if (repository == null) {
      return const <String, String>{};
    }
    try {
      return await repository.getGroupThumbnails(animeId);
    } catch (_) {
      // Old-file cleanup is best effort and must not block the save itself.
      return const <String, String>{};
    }
  }

  Future<List<String>> _loadSeasonPosterPaths(int animeId) async {
    final repository = _episodeRepository;
    if (repository == null) {
      return const <String>[];
    }
    final posters = await repository.getGroupThumbnails(animeId);
    return posters.values.toSet().toList(growable: false);
  }

  bool _isExistingDirectory(String path) {
    try {
      return FileSystemEntity.isDirectorySync(path);
    } on FileSystemException catch (error) {
      throw PersistenceException(
        'Could not access the selected anime folder.',
        cause: error,
      );
    }
  }

  Future<void> _cleanupNewSeasonPosters(List<String> storedPaths) async {
    for (final storedPath in storedPaths) {
      await _cleanupNewPoster(storedPath);
    }
  }

  Future<void> _cleanupNewPoster(String? storedRelativePath) async {
    if (storedRelativePath == null) {
      return;
    }
    try {
      await _thumbnailStorage.deletePoster(storedRelativePath);
    } catch (_) {
      // Preserve the original failure; an orphaned managed file is harmless
      // and the existing record/poster remain intact.
    }
  }

  Future<void> _deleteManagedPosterQuietly(String? storedRelativePath) async {
    if (storedRelativePath == null) {
      return;
    }
    try {
      await _thumbnailStorage.deletePoster(storedRelativePath);
    } catch (_) {
      // The database already reflects the committed state; failing to remove
      // an old managed file must not invalidate a successful save or delete.
    }
  }
}

final animeManagementServiceProvider = Provider<AnimeManagementService>((ref) {
  return AnimeManagementService(
    repository: ref.watch(animeRepositoryProvider),
    thumbnailStorage: ref.watch(thumbnailStorageServiceProvider),
    episodeRepository: ref.watch(episodeRepositoryProvider),
  );
});

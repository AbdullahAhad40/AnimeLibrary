import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../db/database.dart';
import '../db/tables.dart';
import '../repositories/anime_repository.dart';
import '../repositories/repository_exceptions.dart';
import 'thumbnail_storage_service.dart';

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
}

/// Coordinates anime form validation, poster storage, and transactional
/// persistence.
///
/// Existing posters are only removed after the corresponding database update
/// commits. Newly copied posters are removed when persistence fails. Original
/// anime folders and source images are never modified.
class AnimeManagementService {
  AnimeManagementService({
    required this._repository,
    required this._thumbnailStorage,
  });

  final AnimeRepository _repository;
  final ThumbnailStorageService _thumbnailStorage;

  Future<AnimeRecord> createAnime(AnimeSaveInput input) async {
    final prepared = await _prepareInput(input);
    String? newlyCopiedPoster;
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
      );
    } catch (error) {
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
    String? newlyCopiedPoster;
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
      );
    } catch (error) {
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
    return saved;
  }

  Future<void> deleteAnime(int animeId) async {
    final existing = await _repository.getAnimeById(animeId);
    if (existing == null) {
      throw AnimeNotFoundException(animeId);
    }

    await _repository.deleteAnime(animeId);
    await _deleteManagedPosterQuietly(existing.thumbnailPath);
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
    );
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
  );
});

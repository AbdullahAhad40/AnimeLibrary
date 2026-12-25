import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:path/path.dart' as p;

/// Synchronous poster storage replacement for widget tests.
///
/// Widget tests run inside a fake-async zone where real dart:io futures can
/// stall. This subclass performs the same copy/delete operations with
/// synchronous file APIs so UI flows through the real service and repository
/// layers can complete. Real asynchronous file behavior is covered by the
/// storage and management service tests.
class SyncThumbnailStorage extends ThumbnailStorageService {
  SyncThumbnailStorage(this.paths) : super(paths);

  final StoragePaths paths;
  final List<String> copiedSources = [];
  final List<String?> deletedPaths = [];
  int _sequence = 0;

  Object? copyError;
  Object? deleteError;

  @override
  Future<String> copyPoster({
    required int animeId,
    required String sourcePath,
    bool season = false,
  }) async {
    if (copyError != null) {
      throw copyError!;
    }
    final trimmed = sourcePath.trim();
    const supported = ['jpg', 'jpeg', 'png', 'webp'];
    final extension = p.extension(trimmed).toLowerCase();
    if (extension.isEmpty || !supported.contains(extension.substring(1))) {
      throw const ValidationException(
        'Poster images must be JPG, JPEG, PNG, or WebP files.',
      );
    }
    final source = File(trimmed);
    if (!source.existsSync()) {
      throw const ValidationException(
        'The selected poster image could not be found.',
      );
    }
    final token = (_sequence++).toString().padLeft(6, 'a');
    final storedPath = season
        ? 'thumbnails/${animeId}_s_$token$extension'
        : 'thumbnails/${animeId}_$token$extension';
    final target = File(paths.thumbnailFilePath(storedPath));
    target.parent.createSync(recursive: true);
    source.copySync(target.path);
    copiedSources.add(trimmed);
    return storedPath;
  }

  @override
  Future<void> deletePoster(String? storedRelativePath) async {
    if (deleteError != null) {
      throw deleteError!;
    }
    deletedPaths.add(storedRelativePath);
    if (storedRelativePath == null) {
      return;
    }
    final file = File(paths.thumbnailFilePath(storedRelativePath));
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
}

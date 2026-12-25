import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../repositories/repository_exceptions.dart';

/// Copies a poster source file to its managed target inside `thumbnails/`.
typedef PosterCopyOperation = Future<void> Function(
  File sourceFile,
  File targetFile,
);

/// Validates, copies, and removes managed poster files inside
/// `userdata/thumbnails/`.
///
/// Poster bytes are copied as-is; no downscaling, re-encoding, or renaming of
/// the original source file occurs.
class ThumbnailStorageService {
  ThumbnailStorageService(
    this._storagePaths, {
    Random? random,
    PosterCopyOperation? copyOperation,
  }) : _random = random ?? Random.secure(),
       _copyOperation = copyOperation ?? _defaultCopyOperation;

  static const List<String> supportedExtensions = [
    'jpg',
    'jpeg',
    'png',
    'webp',
  ];

  static const String _tokenAlphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';

  final StoragePaths _storagePaths;
  final Random _random;
  final PosterCopyOperation _copyOperation;

  /// Copies [sourcePath] into the managed thumbnails folder using the file
  /// name format `<animeId>_<random6>.<lowercase extension>`.
  ///
  /// When [season] is true the season poster format
  /// `<animeId>_s_<random6>.<lowercase extension>` is used instead.
  ///
  /// Returns the forward-slash stored path (`thumbnails/<file name>`). The
  /// source file is only read and is never modified, moved, or deleted.
  Future<String> copyPoster({
    required int animeId,
    required String sourcePath,
    bool season = false,
  }) async {
    final trimmedSource = sourcePath.trim();
    if (trimmedSource.isEmpty) {
      throw const ValidationException('Choose a poster image to import.');
    }

    final extension = _extensionOf(trimmedSource);
    if (!supportedExtensions.contains(extension)) {
      throw const ValidationException(
        'Poster images must be JPG, JPEG, PNG, or WebP files.',
      );
    }

    final sourceFile = File(trimmedSource);
    final FileSystemEntityType sourceType;
    try {
      sourceType = await FileSystemEntity.type(
        trimmedSource,
        followLinks: true,
      );
    } on FileSystemException catch (error) {
      throw PersistenceException(
        'Could not read the selected poster image.',
        cause: error,
      );
    }
    if (sourceType == FileSystemEntityType.notFound) {
      throw const ValidationException(
        'The selected poster image could not be found.',
      );
    }
    if (sourceType != FileSystemEntityType.file) {
      throw const ValidationException(
        'The selected poster path is not a file.',
      );
    }

    final targetDirectory = Directory(_storagePaths.thumbnailsDirectory);
    try {
      await targetDirectory.create(recursive: true);
    } on FileSystemException catch (error) {
      throw PersistenceException(
        'Could not prepare the poster storage folder.',
        cause: error,
      );
    }

    File? targetFile;
    try {
      final fileName = await _generateUniqueFileName(
        targetDirectory,
        animeId,
        extension,
        season: season,
      );
      final storedPath = _storagePaths.storedThumbnailPath(fileName);
      targetFile = File(_storagePaths.thumbnailFilePath(storedPath));
      await _copyOperation(sourceFile, targetFile);
      return storedPath;
    } on RepositoryException {
      await _removePartialTarget(targetFile);
      rethrow;
    } on FileSystemException catch (error) {
      await _removePartialTarget(targetFile);
      throw PersistenceException(
        'Could not copy the poster image.',
        cause: error,
      );
    } catch (error) {
      await _removePartialTarget(targetFile);
      throw PersistenceException(
        'Could not copy the poster image.',
        cause: error,
      );
    }
  }

  /// Deletes a single managed thumbnail file.
  ///
  /// Missing files are ignored. Paths that are not valid managed thumbnail
  /// paths are rejected, so files outside `userdata/thumbnails/` can never be
  /// removed through this service.
  Future<void> deletePoster(String? storedRelativePath) async {
    if (storedRelativePath == null) {
      return;
    }

    final String absolutePath;
    try {
      absolutePath = _storagePaths.thumbnailFilePath(storedRelativePath);
    } on StorageException catch (error) {
      throw PersistenceException(
        'The poster path is not a managed thumbnail.',
        cause: error,
      );
    }

    final targetFile = File(absolutePath);
    try {
      final type = await FileSystemEntity.type(
        absolutePath,
        followLinks: false,
      );
      if (type == FileSystemEntityType.notFound) {
        return;
      }
      await targetFile.delete();
    } on FileSystemException catch (error) {
      try {
        if (!await targetFile.exists()) {
          return;
        }
      } on FileSystemException {
        // Fall through and report the original delete failure.
      }
      throw PersistenceException(
        'Could not remove the poster image.',
        cause: error,
      );
    }
  }

  Future<String> _generateUniqueFileName(
    Directory targetDirectory,
    int animeId,
    String extension, {
    bool season = false,
  }) async {
    for (var attempt = 0; attempt < 64; attempt++) {
      final token = String.fromCharCodes(
        Iterable.generate(
          6,
          (_) =>
              _tokenAlphabet.codeUnitAt(_random.nextInt(_tokenAlphabet.length)),
        ),
      );
      final fileName = '${animeId}_${season ? 's_' : ''}$token.$extension';
      final candidate = p.join(targetDirectory.path, fileName);
      final type = await FileSystemEntity.type(candidate, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        return fileName;
      }
    }
    throw const PersistenceException(
      'Could not allocate a unique poster file name.',
    );
  }

  Future<void> _removePartialTarget(File? targetFile) async {
    if (targetFile == null) {
      return;
    }
    try {
      if (await targetFile.exists()) {
        await targetFile.delete();
      }
    } catch (_) {
      // Preserve the original copy failure; the caller still reports it.
    }
  }

  static String _extensionOf(String path) {
    final extension = p.extension(path);
    if (extension.startsWith('.')) {
      return extension.substring(1).toLowerCase();
    }
    return '';
  }

  static Future<void> _defaultCopyOperation(
    File sourceFile,
    File targetFile,
  ) async {
    final bytes = await sourceFile.readAsBytes();
    await targetFile.writeAsBytes(bytes, flush: true);
  }
}

final thumbnailStorageServiceProvider = Provider<ThumbnailStorageService>((
  ref,
) {
  return ThumbnailStorageService(ref.watch(storagePathsProvider));
});

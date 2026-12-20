import 'dart:io';

import 'package:path/path.dart' as p;

/// An error raised while resolving or preparing application storage.
class StorageException implements Exception {
  const StorageException(this.message, {this.cause});

  /// A message suitable for showing to the user.
  final String message;

  /// The underlying error, kept for diagnostics.
  final Object? cause;

  @override
  String toString() => message;
}

/// Allows storage resolution tests to simulate directory creation failures.
abstract interface class StorageFileSystem {
  /// Creates [path] if needed and verifies that files can be written to it.
  void prepareDirectory(String path);
}

class LocalStorageFileSystem implements StorageFileSystem {
  const LocalStorageFileSystem();

  @override
  void prepareDirectory(String path) {
    final directory = Directory(path);
    try {
      directory.createSync(recursive: true);
      final probe = File(
        p.join(
          path,
          '.anime_library_write_probe_${pid}_${DateTime.now().microsecondsSinceEpoch}',
        ),
      );
      try {
        probe.writeAsStringSync('', flush: true);
      } finally {
        if (probe.existsSync()) {
          probe.deleteSync();
        }
      }
    } on FileSystemException catch (error) {
      throw StorageException(
        'Could not create or write to "$path".',
        cause: error,
      );
    }
  }
}

/// Resolved locations of the portable application data.
class StoragePaths {
  const StoragePaths({
    required this.userDataDirectory,
    required this.usesAppDataFallback,
  });

  static const String userDataDirectoryName = 'userdata';
  static const String databaseFileName = 'library.sqlite';
  static const String thumbnailsDirectoryName = 'thumbnails';
  static const String fallbackRootName = 'AnimeLibrary';

  /// Absolute path of the `userdata` directory.
  final String userDataDirectory;

  /// Whether the portable executable directory could not be used and the
  /// `%APPDATA%/AnimeLibrary/userdata` fallback is active.
  final bool usesAppDataFallback;

  String get databaseFilePath => p.join(userDataDirectory, databaseFileName);

  String get thumbnailsDirectory =>
      p.join(userDataDirectory, thumbnailsDirectoryName);

  /// Converts a thumbnail file name into the path stored in the database.
  ///
  /// Stored thumbnail paths are always relative to [userDataDirectory] and use
  /// forward slashes so a backup remains portable across platforms.
  String storedThumbnailPath(String fileName) {
    if (fileName.isEmpty ||
        fileName == '.' ||
        fileName == '..' ||
        p.basename(fileName) != fileName) {
      throw const StorageException('Invalid thumbnail file name.');
    }
    return p.posix.join(thumbnailsDirectoryName, fileName);
  }

  /// Validates and normalizes a thumbnail path stored relative to
  /// [userDataDirectory].
  ///
  /// Stored thumbnail paths must use the form `thumbnails/<file name>` and are
  /// returned with forward-slash separators. Paths outside the thumbnails
  /// directory, directory-only paths, and absolute paths are rejected.
  static String normalizeStoredThumbnailPath(String storedRelativePath) {
    if (storedRelativePath.isEmpty) {
      throw const StorageException('Invalid stored thumbnail path.');
    }

    final forwardSlashPath = storedRelativePath.replaceAll('\\', '/');
    if (p.isAbsolute(storedRelativePath) ||
        p.posix.isAbsolute(forwardSlashPath)) {
      throw const StorageException('Invalid stored thumbnail path.');
    }

    final normalized = p.posix.normalize(forwardSlashPath);
    const prefix = '$thumbnailsDirectoryName/';
    if (!normalized.startsWith(prefix)) {
      throw const StorageException('Invalid stored thumbnail path.');
    }

    final fileName = normalized.substring(prefix.length);
    if (fileName.isEmpty ||
        fileName == '.' ||
        fileName == '..' ||
        fileName.contains('/') ||
        fileName.contains('\\') ||
        p.posix.basename(fileName) != fileName) {
      throw const StorageException('Invalid stored thumbnail path.');
    }
    return normalized;
  }

  /// Resolves a thumbnail path stored in the database to an absolute path.
  String thumbnailFilePath(String storedRelativePath) {
    final normalized = normalizeStoredThumbnailPath(storedRelativePath);
    return p.joinAll([userDataDirectory, ...p.posix.split(normalized)]);
  }
}

/// Resolves the portable data directory for the current platform layout.
class StoragePathsResolver {
  const StoragePathsResolver({
    required this.executablePath,
    required this.workingDirectory,
    required this.appDataDirectory,
    required this.overrideDirectory,
    required this.isDebugMode,
    this.fileSystem = const LocalStorageFileSystem(),
  });

  final String executablePath;
  final String workingDirectory;
  final String? appDataDirectory;
  final String? overrideDirectory;
  final bool isDebugMode;
  final StorageFileSystem fileSystem;

  /// Resolves and prepares `userdata` and `thumbnails`.
  ///
  /// An explicit override is used strictly: if it cannot be prepared a
  /// [StorageException] is thrown instead of falling back. Debug builds use
  /// `<working directory>/userdata` to avoid placing data under `build/`.
  /// Release builds first try `<executable directory>/userdata` and then fall
  /// back to `%APPDATA%/AnimeLibrary/userdata`.
  StoragePaths resolve() {
    final override = overrideDirectory?.trim();
    if (override != null && override.isNotEmpty) {
      final directory = p.normalize(p.absolute(override));
      _prepareDirectory(directory);
      return StoragePaths(
        userDataDirectory: directory,
        usesAppDataFallback: false,
      );
    }

    if (isDebugMode) {
      final directory = p.normalize(
        p.absolute(
          p.join(workingDirectory, StoragePaths.userDataDirectoryName),
        ),
      );
      _prepareDirectory(directory);
      return StoragePaths(
        userDataDirectory: directory,
        usesAppDataFallback: false,
      );
    }

    final portableDirectory = p.normalize(
      p.absolute(
        p.join(p.dirname(executablePath), StoragePaths.userDataDirectoryName),
      ),
    );
    try {
      _prepareDirectory(portableDirectory);
      return StoragePaths(
        userDataDirectory: portableDirectory,
        usesAppDataFallback: false,
      );
    } on StorageException {
      // The portable location is unavailable; try the roaming AppData folder.
    }

    final appData = appDataDirectory?.trim();
    if (appData == null || appData.isEmpty) {
      throw const StorageException(
        'The portable data folder could not be created and the AppData '
        'fallback location is unavailable.',
      );
    }

    final fallbackDirectory = p.normalize(
      p.absolute(
        p.join(
          appData,
          StoragePaths.fallbackRootName,
          StoragePaths.userDataDirectoryName,
        ),
      ),
    );
    try {
      _prepareDirectory(fallbackDirectory);
    } on StorageException catch (error) {
      throw StorageException(
        'Could not prepare a writable data folder in either the portable '
        'location or the AppData fallback location.',
        cause: error,
      );
    }
    return StoragePaths(
      userDataDirectory: fallbackDirectory,
      usesAppDataFallback: true,
    );
  }

  void _prepareDirectory(String directory) {
    fileSystem.prepareDirectory(directory);
    fileSystem.prepareDirectory(
      p.join(directory, StoragePaths.thumbnailsDirectoryName),
    );
  }
}

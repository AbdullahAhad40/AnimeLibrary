import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../db/database.dart';
import '../db/database_provider.dart';

/// Error with a message that can be shown directly in the UI.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Summary of a completed export.
class BackupExportResult {
  const BackupExportResult({
    required this.filePath,
    required this.animeCount,
    required this.episodeCount,
    required this.thumbnailCount,
  });

  final String filePath;
  final int animeCount;
  final int episodeCount;
  final int thumbnailCount;
}

/// Summary of a completed restore.
class BackupRestoreResult {
  const BackupRestoreResult({
    required this.animeCount,
    required this.episodeCount,
    required this.thumbnailCount,
  });

  final int animeCount;
  final int episodeCount;
  final int thumbnailCount;
}

/// Exports and restores the whole `userdata` state as one zip file.
///
/// A backup contains:
/// - `library.sqlite`: a consistent snapshot of the database, including the
///   episode tables and watch progress.
/// - `thumbnails/<file>`: the poster thumbnails.
///
/// The original anime folders and video files are never touched. Restoring
/// first opens the backup database on a temporary copy (so older schemas are
/// migrated and broken files are rejected), then replaces the library tables
/// in a single transaction. If anything fails, the current library is kept.
class BackupService {
  BackupService({
    required AppDatabase database,
    required this._storagePaths,
    DateTime Function()? clock,
  }) : _db = database,
       _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  final StoragePaths _storagePaths;
  final DateTime Function() _clock;

  static const String databaseEntryName = 'library.sqlite';
  static const String thumbnailsEntryPrefix = 'thumbnails/';

  /// Builds `anime-library-backup-<yyyyMMdd-HHmmss>.zip`.
  static String backupFileName(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    final stamp =
        '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
    return 'anime-library-backup-$stamp.zip';
  }

  /// Saves a zip backup into [directoryPath] and returns its result.
  Future<BackupExportResult> exportBackup(String directoryPath) async {
    final directory = Directory(directoryPath);
    if (!directory.existsSync()) {
      throw const BackupException(
        'The selected backup folder could not be found.',
      );
    }

    final stamp = _clock();
    final tempDatabase = File(
      p.join(
        _storagePaths.userDataDirectory,
        '.backup-export-${stamp.microsecondsSinceEpoch}.sqlite',
      ),
    );
    try {
      // VACUUM INTO writes a clean, consistent copy of the live database.
      final escapedPath = tempDatabase.path.replaceAll("'", "''");
      await _db.customStatement("VACUUM INTO '$escapedPath'");
      final animeCount = await _count('SELECT COUNT(*) AS value FROM anime');
      final episodeCount = await _count(
        'SELECT COUNT(*) AS value FROM episode',
      );

      final archive = Archive();
      archive.add(
        ArchiveFile.bytes(databaseEntryName, tempDatabase.readAsBytesSync()),
      );

      var thumbnailCount = 0;
      final thumbnailsDirectory = Directory(_storagePaths.thumbnailsDirectory);
      if (thumbnailsDirectory.existsSync()) {
        final files = thumbnailsDirectory.listSync().whereType<File>().toList()
          ..sort((a, b) => a.path.compareTo(b.path));
        for (final file in files) {
          final name = p.basename(file.path);
          archive.add(
            ArchiveFile.bytes(
              '$thumbnailsEntryPrefix$name',
              file.readAsBytesSync(),
            ),
          );
          thumbnailCount++;
        }
      }

      final zipBytes = ZipEncoder().encodeBytes(archive);
      final targetFile = File(p.join(directory.path, backupFileName(stamp)));
      targetFile.writeAsBytesSync(zipBytes, flush: true);
      return BackupExportResult(
        filePath: targetFile.path,
        animeCount: animeCount,
        episodeCount: episodeCount,
        thumbnailCount: thumbnailCount,
      );
    } on BackupException {
      rethrow;
    } on FileSystemException catch (error) {
      throw BackupException('Could not save the backup. ${error.message}');
    } catch (_) {
      throw const BackupException(
        'Could not save the backup. Please try again.',
      );
    } finally {
      try {
        if (tempDatabase.existsSync()) {
          tempDatabase.deleteSync();
        }
      } on FileSystemException {
        // A leftover temp file is harmless and can be removed manually.
      }
    }
  }

  /// Restores the library from the backup zip at [zipFilePath].
  ///
  /// The current library, categories, settings, and watch progress are
  /// replaced only after the backup database has been read successfully.
  Future<BackupRestoreResult> restoreBackup(String zipFilePath) async {
    final zipFile = File(zipFilePath);
    if (!zipFile.existsSync()) {
      throw const BackupException('The backup file could not be found.');
    }

    final List<int> zipBytes;
    try {
      zipBytes = zipFile.readAsBytesSync();
    } on FileSystemException {
      throw const BackupException('The backup file could not be read.');
    }

    final Archive archive;
    try {
      archive = ZipDecoder().decodeBytes(zipBytes);
    } catch (_) {
      throw const BackupException(
        'That file is not a valid Anime Library backup.',
      );
    }

    List<int>? databaseBytes;
    final thumbnailFiles = <String, List<int>>{};
    for (final entry in archive) {
      if (!entry.isFile) {
        continue;
      }
      final name = entry.name.replaceAll('\\', '/');
      if (name == databaseEntryName) {
        databaseBytes ??= entry.content;
        continue;
      }
      if (name.startsWith(thumbnailsEntryPrefix)) {
        final fileName = name.substring(thumbnailsEntryPrefix.length);
        if (fileName.isEmpty ||
            fileName == '.' ||
            fileName == '..' ||
            fileName.contains('/')) {
          continue;
        }
        thumbnailFiles[fileName] = entry.content;
      }
    }
    if (databaseBytes == null) {
      throw const BackupException(
        'That zip does not contain an Anime Library backup.',
      );
    }

    // Read the backup database on a temporary copy first. Opening it with
    // the current schema migrates older backups and rejects broken files
    // before the live library is touched.
    final tempDirectory = Directory.systemTemp.createTempSync(
      'anime_library_restore_',
    );
    late final _RestoredTables tables;
    try {
      final tempDatabase = File(p.join(tempDirectory.path, 'restore.sqlite'))
        ..writeAsBytesSync(databaseBytes, flush: true);
      try {
        tables = await _readTables(tempDatabase);
      } on BackupException {
        rethrow;
      } catch (_) {
        throw const BackupException(
          'That backup file could not be read. Your library was not changed.',
        );
      }
    } on FileSystemException {
      throw const BackupException(
        'Could not prepare the backup for reading. Please try again.',
      );
    } finally {
      try {
        if (tempDirectory.existsSync()) {
          tempDirectory.deleteSync(recursive: true);
        }
      } on FileSystemException {
        // Temp cleanup is best effort.
      }
    }

    try {
      await _db.transaction(() async {
        // Child tables first so foreign keys stay valid.
        await _db.delete(_db.episodeTable).go();
        await _db.delete(_db.episodeGroupTable).go();
        await _db.delete(_db.animeCategoryTable).go();
        await _db.delete(_db.animeHomeTabTable).go();
        await _db.delete(_db.animeTable).go();
        await _db.delete(_db.categoryTable).go();
        await _db.delete(_db.homeTabTable).go();
        await _db.delete(_db.settingTable).go();

        await _db.batch((batch) {
          batch.insertAll(_db.settingTable, [
            for (final row in tables.settings) row.toCompanion(false),
          ]);
          batch.insertAll(_db.categoryTable, [
            for (final row in tables.categories) row.toCompanion(false),
          ]);
          batch.insertAll(_db.homeTabTable, [
            for (final row in tables.homeTabs) row.toCompanion(false),
          ]);
          batch.insertAll(_db.animeTable, [
            for (final row in tables.anime) row.toCompanion(false),
          ]);
          batch.insertAll(_db.animeCategoryTable, [
            for (final row in tables.animeCategories) row.toCompanion(false),
          ]);
          batch.insertAll(_db.animeHomeTabTable, [
            for (final row in tables.animeHomeTabs) row.toCompanion(false),
          ]);
          batch.insertAll(_db.episodeTable, [
            for (final row in tables.episodes) row.toCompanion(false),
          ]);
          batch.insertAll(_db.episodeGroupTable, [
            for (final row in tables.episodeGroups) row.toCompanion(false),
          ]);
        });

        // Defensive normalisation for older or hand-edited backups: keep a
        // Default Home collection and align its memberships with favourites.
        await _db.customStatement(
          "INSERT INTO home_tab (name, sort_order, is_default) "
          "SELECT 'Default', 0, 1 WHERE NOT EXISTS "
          '(SELECT 1 FROM home_tab WHERE is_default = 1)',
        );
        await _db.customStatement(
          'INSERT OR IGNORE INTO anime_home_tab (anime_id, home_tab_id) '
          'SELECT a.id, h.id FROM anime a '
          'JOIN home_tab h ON h.is_default = 1 WHERE a.is_favorite = 1',
        );
      });
    } catch (_) {
      throw const BackupException(
        'Could not restore the backup. Your library was not changed.',
      );
    }

    try {
      final thumbnailsDirectory = Directory(_storagePaths.thumbnailsDirectory);
      thumbnailsDirectory.createSync(recursive: true);
      for (final entity in thumbnailsDirectory.listSync()) {
        entity.deleteSync(recursive: true);
      }
      for (final entry in thumbnailFiles.entries) {
        File(p.join(thumbnailsDirectory.path, entry.key))
            .writeAsBytesSync(entry.value, flush: true);
      }
    } on FileSystemException {
      throw const BackupException(
        'Your library was restored, but the thumbnails could not be '
        'replaced.',
      );
    }

    return BackupRestoreResult(
      animeCount: tables.anime.length,
      episodeCount: tables.episodes.length,
      thumbnailCount: thumbnailFiles.length,
    );
  }

  Future<int> _count(String sql) async {
    final row = await _db.customSelect(sql).getSingle();
    return row.read<int>('value');
  }

  Future<_RestoredTables> _readTables(File databaseFile) async {
    final restored = createAppDatabase(
      DatabaseConnection(
        NativeDatabase(databaseFile),
        closeStreamsSynchronously: true,
      ),
    );
    try {
      await restored.ensureInitialized();
      return _RestoredTables(
        settings: await restored.select(restored.settingTable).get(),
        categories: await restored.select(restored.categoryTable).get(),
        homeTabs: await restored.select(restored.homeTabTable).get(),
        anime: await restored.select(restored.animeTable).get(),
        animeCategories: await restored
            .select(restored.animeCategoryTable)
            .get(),
        animeHomeTabs: await restored.select(restored.animeHomeTabTable).get(),
        episodes: await restored.select(restored.episodeTable).get(),
        episodeGroups: await restored.select(restored.episodeGroupTable).get(),
      );
    } finally {
      await restored.close();
    }
  }
}

class _RestoredTables {
  const _RestoredTables({
    required this.settings,
    required this.categories,
    required this.homeTabs,
    required this.anime,
    required this.animeCategories,
    required this.animeHomeTabs,
    required this.episodes,
    required this.episodeGroups,
  });

  final List<SettingEntry> settings;
  final List<Category> categories;
  final List<HomeTab> homeTabs;
  final List<AnimeRecord> anime;
  final List<AnimeCategoryLink> animeCategories;
  final List<AnimeHomeTabLink> animeHomeTabs;
  final List<EpisodeRecord> episodes;
  final List<EpisodeGroupRecord> episodeGroups;
}

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(
    database: ref.watch(databaseProvider),
    storagePaths: ref.watch(storagePathsProvider),
  );
});

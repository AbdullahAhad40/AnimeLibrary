import 'dart:convert';
import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:path/path.dart' as p;

/// Temporary userdata and anime folder fixtures for tests.
///
/// All files live under a unique system temp directory and are removed by
/// [dispose]; real user storage is never touched.
class TestStorageFixture {
  TestStorageFixture._(this.rootDirectory);

  final Directory rootDirectory;

  static final List<int> tinyPngBytes = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhf'
    'DwAChwGA60e6kgAAAABJRU5ErkJggg==',
  );

  static TestStorageFixture create([String prefix = 'anime_library_test_']) {
    final root = Directory.systemTemp.createTempSync(prefix);
    final fixture = TestStorageFixture._(root);
    Directory(fixture.userDataDirectory).createSync(recursive: true);
    Directory(fixture.thumbnailsDirectory).createSync(recursive: true);
    return fixture;
  }

  String get userDataDirectory => p.join(rootDirectory.path, 'userdata');

  String get thumbnailsDirectory => p.join(userDataDirectory, 'thumbnails');

  String get databaseFilePath => p.join(userDataDirectory, 'library.sqlite');

  StoragePaths get storagePaths => StoragePaths(
    userDataDirectory: userDataDirectory,
    usesAppDataFallback: false,
  );

  Directory createAnimeFolder(String name, {List<String> files = const []}) {
    final folder = Directory(p.join(rootDirectory.path, 'anime_library', name))
      ..createSync(recursive: true);
    for (final fileName in files) {
      final file = File(p.join(folder.path, fileName));
      file.parent.createSync(recursive: true);
      file.writeAsBytesSync([1, 2, 3, 4]);
    }
    return folder;
  }

  File writeFile(String relativePath, List<int> bytes) {
    final file = File(p.join(rootDirectory.path, relativePath));
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(bytes);
    return file;
  }

  File writeTinyPng(String relativePath) {
    return writeFile(relativePath, tinyPngBytes);
  }

  List<FileSystemEntity> listThumbnails() {
    final directory = Directory(thumbnailsDirectory);
    if (!directory.existsSync()) {
      return const [];
    }
    return directory.listSync()..sort((a, b) => a.path.compareTo(b.path));
  }

  Map<String, List<int>> snapshotDirectory(Directory directory) {
    final snapshot = <String, List<int>>{};
    if (!directory.existsSync()) {
      return snapshot;
    }
    for (final entity in directory.listSync(recursive: true)) {
      if (entity is File) {
        snapshot[p.relative(entity.path, from: directory.path)] = entity
            .readAsBytesSync();
      }
    }
    return snapshot;
  }

  void dispose() {
    if (rootDirectory.existsSync()) {
      rootDirectory.deleteSync(recursive: true);
    }
  }
}

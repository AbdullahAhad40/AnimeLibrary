import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempRoot;

  setUp(() {
    tempRoot = Directory.systemTemp.createTempSync(
      'anime_library_storage_test_',
    );
  });

  tearDown(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
  });

  StoragePathsResolver resolver({
    required String executablePath,
    required String workingDirectory,
    String? appDataDirectory,
    String? overrideDirectory,
    bool isDebugMode = false,
    StorageFileSystem? fileSystem,
  }) {
    return StoragePathsResolver(
      executablePath: executablePath,
      workingDirectory: workingDirectory,
      appDataDirectory: appDataDirectory,
      overrideDirectory: overrideDirectory,
      isDebugMode: isDebugMode,
      fileSystem: fileSystem ?? const LocalStorageFileSystem(),
    );
  }

  group('StoragePathsResolver', () {
    test('uses the executable directory in release mode', () {
      final executablePath = p.join(tempRoot.path, 'app', 'anime_library.exe');
      final paths = resolver(
        executablePath: executablePath,
        workingDirectory: p.join(tempRoot.path, 'work'),
        appDataDirectory: p.join(tempRoot.path, 'appdata'),
      ).resolve();

      final expectedUserData = p.normalize(
        p.absolute(p.join(tempRoot.path, 'app', 'userdata')),
      );
      expect(paths.userDataDirectory, expectedUserData);
      expect(paths.usesAppDataFallback, isFalse);
      expect(
        paths.databaseFilePath,
        p.join(expectedUserData, 'library.sqlite'),
      );
      expect(paths.thumbnailsDirectory, p.join(expectedUserData, 'thumbnails'));
      expect(Directory(expectedUserData).existsSync(), isTrue);
      expect(Directory(paths.thumbnailsDirectory).existsSync(), isTrue);
    });

    test('uses project working directory in debug mode instead of build/', () {
      final buildDirectory = p.join(tempRoot.path, 'build', 'debug');
      final executablePath = p.join(buildDirectory, 'anime_library.exe');
      final workingDirectory = p.join(tempRoot.path, 'project');
      final appDataDirectory = p.join(tempRoot.path, 'appdata');

      final paths = resolver(
        executablePath: executablePath,
        workingDirectory: workingDirectory,
        appDataDirectory: appDataDirectory,
        isDebugMode: true,
      ).resolve();

      final expectedUserData = p.normalize(
        p.absolute(p.join(workingDirectory, 'userdata')),
      );
      expect(paths.userDataDirectory, expectedUserData);
      expect(paths.usesAppDataFallback, isFalse);
      expect(Directory(expectedUserData).existsSync(), isTrue);
      expect(
        Directory(p.join(buildDirectory, 'userdata')).existsSync(),
        isFalse,
      );
      expect(Directory(appDataDirectory).existsSync(), isFalse);
    });

    test('honours an explicit override in release mode', () {
      final overrideDirectory = p.join(tempRoot.path, 'custom data');
      final appDataDirectory = p.join(tempRoot.path, 'appdata');

      final paths = resolver(
        executablePath: p.join(tempRoot.path, 'app', 'anime_library.exe'),
        workingDirectory: p.join(tempRoot.path, 'work'),
        appDataDirectory: appDataDirectory,
        overrideDirectory: '  $overrideDirectory  ',
      ).resolve();

      final expectedUserData = p.normalize(p.absolute(overrideDirectory));
      expect(paths.userDataDirectory, expectedUserData);
      expect(paths.usesAppDataFallback, isFalse);
      expect(Directory(expectedUserData).existsSync(), isTrue);
      expect(Directory(paths.thumbnailsDirectory).existsSync(), isTrue);
      expect(Directory(appDataDirectory).existsSync(), isFalse);
    });

    test('honours an explicit override in debug mode', () {
      final overrideDirectory = p.join(tempRoot.path, 'override-debug');
      final workingDirectory = p.join(tempRoot.path, 'project');

      final paths = resolver(
        executablePath: p.join(tempRoot.path, 'build', 'anime_library.exe'),
        workingDirectory: workingDirectory,
        appDataDirectory: p.join(tempRoot.path, 'appdata'),
        overrideDirectory: overrideDirectory,
        isDebugMode: true,
      ).resolve();

      expect(
        paths.userDataDirectory,
        p.normalize(p.absolute(overrideDirectory)),
      );
      expect(
        Directory(p.join(workingDirectory, 'userdata')).existsSync(),
        isFalse,
      );
    });

    test('never falls back when an explicit override cannot be created', () {
      final blockedOverride = p.join(tempRoot.path, 'blocked-override');
      File(blockedOverride).writeAsStringSync('not a directory');
      final executableDirectory = p.join(tempRoot.path, 'app');
      final appDataDirectory = p.join(tempRoot.path, 'appdata');

      expect(
        () => resolver(
          executablePath: p.join(executableDirectory, 'anime_library.exe'),
          workingDirectory: p.join(tempRoot.path, 'work'),
          appDataDirectory: appDataDirectory,
          overrideDirectory: blockedOverride,
        ).resolve(),
        throwsA(isA<StorageException>()),
      );

      expect(Directory(executableDirectory).existsSync(), isFalse);
      expect(Directory(appDataDirectory).existsSync(), isFalse);
    });

    test('falls back to AppData when portable userdata is unavailable', () {
      final executableDirectory = p.join(tempRoot.path, 'app');
      Directory(executableDirectory).createSync(recursive: true);
      File(p.join(executableDirectory, 'userdata'))
          .writeAsStringSync('blocks the directory');
      final appDataDirectory = p.join(tempRoot.path, 'appdata');

      final paths = resolver(
        executablePath: p.join(executableDirectory, 'anime_library.exe'),
        workingDirectory: p.join(tempRoot.path, 'work'),
        appDataDirectory: appDataDirectory,
      ).resolve();

      final expectedFallback = p.normalize(
        p.absolute(p.join(appDataDirectory, 'AnimeLibrary', 'userdata')),
      );
      expect(paths.usesAppDataFallback, isTrue);
      expect(paths.userDataDirectory, expectedFallback);
      expect(Directory(expectedFallback).existsSync(), isTrue);
      expect(Directory(paths.thumbnailsDirectory).existsSync(), isTrue);
    });

    test('reports an error when portable and AppData fallback both fail', () {
      final executableDirectory = p.join(tempRoot.path, 'app');
      Directory(executableDirectory).createSync(recursive: true);
      File(p.join(executableDirectory, 'userdata'))
          .writeAsStringSync('blocks the directory');
      final appDataDirectory = p.join(tempRoot.path, 'appdata');
      Directory(appDataDirectory).createSync(recursive: true);
      File(p.join(appDataDirectory, 'AnimeLibrary'))
          .writeAsStringSync('blocks the fallback');

      expect(
        () => resolver(
          executablePath: p.join(executableDirectory, 'anime_library.exe'),
          workingDirectory: p.join(tempRoot.path, 'work'),
          appDataDirectory: appDataDirectory,
        ).resolve(),
        throwsA(isA<StorageException>()),
      );
    });

    test('reports an error when AppData is unavailable', () {
      final executableDirectory = p.join(tempRoot.path, 'app');
      Directory(executableDirectory).createSync(recursive: true);
      File(p.join(executableDirectory, 'userdata'))
          .writeAsStringSync('blocks the directory');

      expect(
        () => resolver(
          executablePath: p.join(executableDirectory, 'anime_library.exe'),
          workingDirectory: p.join(tempRoot.path, 'work'),
        ).resolve(),
        throwsA(
          isA<StorageException>().having(
            (error) => error.message,
            'message',
            contains('AppData'),
          ),
        ),
      );
    });

    test(
      'writability probe fails on a file path and leaves no probe files',
      () {
        const fileSystem = LocalStorageFileSystem();
        final filePath = p.join(tempRoot.path, 'existing-file');
        File(filePath).writeAsStringSync('x');

        expect(
          () => fileSystem.prepareDirectory(filePath),
          throwsA(isA<StorageException>()),
        );

        final nestedDirectory = p.join(tempRoot.path, 'nested', 'folder');
        fileSystem.prepareDirectory(nestedDirectory);
        final directory = Directory(nestedDirectory);
        expect(directory.existsSync(), isTrue);
        expect(directory.listSync(), isEmpty);
      },
    );
  });

  group('StoragePaths helpers', () {
    const paths = StoragePaths(
      userDataDirectory: r'C:\AnimeLibrary\userdata',
      usesAppDataFallback: false,
    );

    test('builds database and absolute thumbnail paths', () {
      expect(
        paths.databaseFilePath,
        p.join(r'C:\AnimeLibrary\userdata', 'library.sqlite'),
      );
      expect(
        paths.thumbnailsDirectory,
        p.join(paths.userDataDirectory, 'thumbnails'),
      );
      expect(
        paths.storedThumbnailPath('0001_abc123.jpg'),
        'thumbnails/0001_abc123.jpg',
      );
      expect(
        paths.thumbnailFilePath('thumbnails/0001_abc123.jpg'),
        p.join(paths.userDataDirectory, 'thumbnails', '0001_abc123.jpg'),
      );
      expect(
        paths.thumbnailFilePath(r'thumbnails\0001_abc123.jpg'),
        p.join(paths.userDataDirectory, 'thumbnails', '0001_abc123.jpg'),
      );
      expect(
        StoragePaths.normalizeStoredThumbnailPath(r'thumbnails\poster.png'),
        'thumbnails/poster.png',
      );
      expect(
        paths.thumbnailFilePath('thumbnails/./poster.png'),
        p.join(paths.userDataDirectory, 'thumbnails', 'poster.png'),
      );
    });

    test('rejects unsafe thumbnail names and stored relative paths', () {
      expect(
        () => paths.storedThumbnailPath(''),
        throwsA(isA<StorageException>()),
      );
      expect(
        () => paths.storedThumbnailPath('../escape.jpg'),
        throwsA(isA<StorageException>()),
      );

      const invalidStoredPaths = [
        '',
        '   ',
        'documents/poster.png',
        'other-folder/image.jpg',
        '../poster.png',
        'thumbnails/../../poster.png',
        'thumbnails/../poster.png',
        'thumbnails/',
        'thumbnails',
        'thumbnails/sub/poster.png',
        '/absolute/thumb.jpg',
        r'C:\absolute\thumb.jpg',
      ];
      for (final invalidPath in invalidStoredPaths) {
        expect(
          () => paths.thumbnailFilePath(invalidPath),
          throwsA(isA<StorageException>()),
          reason: 'Expected "$invalidPath" to be rejected',
        );
      }
    });
  });
}

import 'dart:io';
import 'dart:math';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:anime_library/data/services/thumbnail_storage_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_storage.dart';

/// Returns the same character index for every character of each generated
/// six-character token, cycling through [tokenIndexes] per attempt.
class _TokenSequenceRandom implements Random {
  _TokenSequenceRandom(this.tokenIndexes);

  final List<int> tokenIndexes;
  int _calls = 0;

  @override
  int nextInt(int max) {
    final tokenIndex = tokenIndexes[(_calls ~/ 6) % tokenIndexes.length] % max;
    _calls++;
    return tokenIndex;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

void main() {
  late TestStorageFixture fixture;
  late ThumbnailStorageService service;

  setUp(() {
    fixture = TestStorageFixture.create('anime_library_thumbnail_test_');
    service = ThumbnailStorageService(fixture.storagePaths, random: Random(7));
  });

  tearDown(() {
    fixture.dispose();
  });

  test(
    'copies supported image types byte-identically with managed naming',
    () async {
      final sources = <String, String>{
        'jpg': 'poster.JPG',
        'jpeg': 'cover.jpeg',
        'png': 'art.png',
        'webp': 'wide.WEBP',
      };

      var index = 0;
      for (final entry in sources.entries) {
        final bytes = List<int>.generate(32, (i) => (i + index * 50) % 251);
        final source = fixture.writeFile('sources/${entry.value}', bytes);

        final stored = await service.copyPoster(
          animeId: 7,
          sourcePath: source.path,
        );

        expect(
          stored,
          matches(RegExp(r'^thumbnails/7_[a-z0-9]{6}\.' + entry.key + r'$')),
        );
        expect(StoragePaths.normalizeStoredThumbnailPath(stored), stored);
        expect(stored.contains('\\'), isFalse);

        final copied = File(fixture.storagePaths.thumbnailFilePath(stored));
        expect(copied.existsSync(), isTrue);
        expect(copied.readAsBytesSync(), bytes);
        expect(source.existsSync(), isTrue);
        expect(source.readAsBytesSync(), bytes);
        index++;
      }

      expect(fixture.listThumbnails(), hasLength(sources.length));
    },
  );

  test('uses the season naming format when copying season posters', () async {
    final source = fixture.writeTinyPng('sources/season.png');

    final stored = await service.copyPoster(
      animeId: 7,
      sourcePath: source.path,
      season: true,
    );

    expect(stored, matches(RegExp(r'^thumbnails/7_s_[a-z0-9]{6}\.png$')));
    expect(StoragePaths.normalizeStoredThumbnailPath(stored), stored);
    final copied = File(fixture.storagePaths.thumbnailFilePath(stored));
    expect(copied.existsSync(), isTrue);
    expect(copied.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
    expect(source.existsSync(), isTrue);

    final existingSeason = File(
      p.join(fixture.thumbnailsDirectory, '3_s_aaaaaa.png'),
    )..writeAsBytesSync([9, 9, 9]);
    final collisionService = ThumbnailStorageService(
      fixture.storagePaths,
      random: _TokenSequenceRandom([0, 1]),
    );
    final second = await collisionService.copyPoster(
      animeId: 3,
      sourcePath: source.path,
      season: true,
    );
    expect(second, 'thumbnails/3_s_bbbbbb.png');
    expect(existingSeason.readAsBytesSync(), [9, 9, 9]);
  });

  test('rejects unsupported, missing, and directory poster sources', () async {
    final unsupported = fixture.writeFile('poster.gif', [1, 2, 3]);
    final noExtension = fixture.writeFile('poster', [1, 2, 3]);
    final directory = Directory(
      p.join(fixture.rootDirectory.path, 'folder.png'),
    )..createSync();
    final missingPath = p.join(
      fixture.rootDirectory.path,
      'missing',
      'poster.png',
    );

    for (final sourcePath in [
      unsupported.path,
      noExtension.path,
      directory.path,
      missingPath,
      '',
      '   ',
    ]) {
      await expectLater(
        service.copyPoster(animeId: 1, sourcePath: sourcePath),
        throwsA(isA<ValidationException>()),
      );
    }

    expect(fixture.listThumbnails(), isEmpty);
    expect(unsupported.existsSync(), isTrue);
    expect(directory.existsSync(), isTrue);
  });

  test('removes a partially written target when copying fails', () async {
    final source = fixture.writeTinyPng('sources/poster.png');
    final failingService = ThumbnailStorageService(
      fixture.storagePaths,
      random: _TokenSequenceRandom([0]),
      copyOperation: (sourceFile, targetFile) async {
        await targetFile.writeAsBytes([1, 2, 3]);
        throw const FileSystemException('Simulated copy failure');
      },
    );

    await expectLater(
      failingService.copyPoster(animeId: 2, sourcePath: source.path),
      throwsA(isA<PersistenceException>()),
    );

    expect(fixture.listThumbnails(), isEmpty);
    expect(source.existsSync(), isTrue);
    expect(source.readAsBytesSync(), TestStorageFixture.tinyPngBytes);
  });

  test('never overwrites an existing managed thumbnail', () async {
    final existing = File(p.join(fixture.thumbnailsDirectory, '3_aaaaaa.png'))
      ..writeAsBytesSync([9, 9, 9]);
    final source = fixture.writeTinyPng('sources/poster.png');
    final collisionService = ThumbnailStorageService(
      fixture.storagePaths,
      random: _TokenSequenceRandom([0, 1]),
    );

    final stored = await collisionService.copyPoster(
      animeId: 3,
      sourcePath: source.path,
    );

    expect(stored, 'thumbnails/3_bbbbbb.png');
    expect(existing.readAsBytesSync(), [9, 9, 9]);
    expect(
      File(fixture.storagePaths.thumbnailFilePath(stored)).readAsBytesSync(),
      TestStorageFixture.tinyPngBytes,
    );
  });

  test(
    'reports a persistence error when no unique name is available',
    () async {
      final colliding = File(
        p.join(fixture.thumbnailsDirectory, '4_aaaaaa.png'),
      )..writeAsBytesSync([1]);
      final source = fixture.writeTinyPng('sources/poster.png');
      final exhaustedService = ThumbnailStorageService(
        fixture.storagePaths,
        random: _TokenSequenceRandom([0]),
      );

      await expectLater(
        exhaustedService.copyPoster(animeId: 4, sourcePath: source.path),
        throwsA(isA<PersistenceException>()),
      );
      expect(colliding.readAsBytesSync(), [1]);
      expect(fixture.listThumbnails(), hasLength(1));
    },
  );

  test('deletes only managed thumbnails and ignores missing files', () async {
    final managed = File(p.join(fixture.thumbnailsDirectory, '5_abc123.jpg'))
      ..writeAsBytesSync([1, 2, 3]);
    final outside = File(p.join(fixture.userDataDirectory, 'outside.jpg'))
      ..writeAsBytesSync([4, 5, 6]);
    final nested = File(
      p.join(fixture.thumbnailsDirectory, 'nested', 'nested.jpg'),
    )..createSync(recursive: true);

    await service.deletePoster('thumbnails/5_abc123.jpg');
    expect(managed.existsSync(), isFalse);

    await service.deletePoster('thumbnails/5_abc123.jpg');
    await service.deletePoster(null);

    for (final invalidPath in [
      '../outside.jpg',
      'thumbnails/../outside.jpg',
      outside.path,
      'thumbnails/nested/nested.jpg',
      'other/file.jpg',
      'thumbnails/',
    ]) {
      await expectLater(
        service.deletePoster(invalidPath),
        throwsA(isA<PersistenceException>()),
      );
    }

    expect(outside.readAsBytesSync(), [4, 5, 6]);
    expect(nested.existsSync(), isTrue);
  });
}

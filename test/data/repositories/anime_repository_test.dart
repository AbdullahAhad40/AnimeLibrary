import 'dart:io';

import 'package:anime_library/core/storage/storage_paths.dart';
import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/category_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:drift/drift.dart' show Value, Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../helpers/test_database.dart';

Future<void> waitUntil(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('Timed out waiting for the stream to emit.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  late AppDatabase db;
  late AnimeRepository repository;
  late CategoryRepository categoryRepository;

  setUp(() {
    db = createTestDatabase();
    repository = AnimeRepository(db);
    categoryRepository = CategoryRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  String animeFolder(String name) {
    return p.join(Directory.systemTemp.path, 'anime-library-tests', name);
  }

  test('inserts and reads anime with nullable metadata preserved', () async {
    final lastScannedAt = DateTime.utc(2025, 2, 3, 4, 5, 6);
    final inserted = await repository.insertAnime(
      title: '  Frieren  ',
      folderPath: animeFolder('frieren'),
      thumbnailPath: r'thumbnails\frieren_abc123.jpg',
      description: 'A journey',
      episodeCurrent: 12,
      episodeTotal: 28,
      watchStatus: WatchStatusValues.watching,
      isFavorite: true,
      videoCount: 28,
      lastScannedAt: lastScannedAt,
    );

    expect(inserted.title, 'Frieren');
    expect(inserted.folderPath, p.normalize(animeFolder('frieren')));
    expect(inserted.thumbnailPath, 'thumbnails/frieren_abc123.jpg');
    expect(inserted.description, 'A journey');
    expect(inserted.episodeCurrent, 12);
    expect(inserted.episodeTotal, 28);
    expect(inserted.watchStatus, WatchStatusValues.watching);
    expect(inserted.isFavorite, isTrue);
    expect(inserted.videoCount, 28);
    expect(inserted.lastScannedAt, lastScannedAt);

    final loaded = await repository.getAnimeById(inserted.id);
    expect(loaded, isNotNull);
    expect(loaded!.id, inserted.id);
    expect(loaded.title, 'Frieren');
    expect(await repository.getAnimeById(9999), isNull);

    final raw = await db
        .customSelect(
          'SELECT typeof(created_at) AS storage_type, created_at, updated_at '
          'FROM anime WHERE id = ?',
          variables: [Variable<int>(inserted.id)],
        )
        .getSingle();
    expect(raw.read<String>('storage_type'), 'text');
    expect(
      raw.read<String>('created_at'),
      matches(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}'),
    );
    expect(raw.read<String>('created_at'), endsWith('Z'));
    expect(raw.read<String>('updated_at'), endsWith('Z'));
  });

  test('preserves NULL and zero video counts distinctly', () async {
    final nullCountAnime = await repository.insertAnime(
      title: 'Not Scanned',
      folderPath: animeFolder('not-scanned'),
    );
    final zeroCountAnime = await repository.insertAnime(
      title: 'Zero Videos',
      folderPath: animeFolder('zero-videos'),
      videoCount: 0,
    );

    expect(nullCountAnime.videoCount, isNull);
    expect(zeroCountAnime.videoCount, 0);

    final reloadedNull = await repository.getAnimeById(nullCountAnime.id);
    final reloadedZero = await repository.getAnimeById(zeroCountAnime.id);
    expect(reloadedNull!.videoCount, isNull);
    expect(reloadedZero!.videoCount, 0);
  });

  test(
    'validates title, folder path, thumbnail path, and watch status',
    () async {
      await expectLater(
        repository.insertAnime(title: '   ', folderPath: animeFolder('empty')),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.insertAnime(title: 'Valid', folderPath: 'relative/folder'),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.insertAnime(
          title: 'Valid',
          folderPath: animeFolder('bad-thumb'),
          thumbnailPath: '../escape.jpg',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.insertAnime(
          title: 'Valid',
          folderPath: animeFolder('absolute-thumb'),
          thumbnailPath: p.join(Directory.systemTemp.path, 'thumb.jpg'),
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.insertAnime(
          title: 'Valid',
          folderPath: animeFolder('bad-status'),
          watchStatus: 'paused',
        ),
        throwsA(isA<ValidationException>()),
      );

      expect(await repository.getAllAnime(), isEmpty);
    },
  );

  test('validates thumbnail paths against the thumbnails directory', () async {
    const storagePaths = StoragePaths(
      userDataDirectory: r'C:\AnimeLibrary\userdata',
      usesAppDataFallback: false,
    );

    final valid = await repository.insertAnime(
      title: 'Valid Thumbnail',
      folderPath: animeFolder('valid-thumbnail'),
      thumbnailPath: r'thumbnails\poster.png',
    );
    expect(valid.thumbnailPath, 'thumbnails/poster.png');
    expect(
      storagePaths.thumbnailFilePath(valid.thumbnailPath!),
      p.join(storagePaths.userDataDirectory, 'thumbnails', 'poster.png'),
    );

    const invalidPaths = [
      'documents/poster.png',
      'other-folder/image.jpg',
      '../poster.png',
      'thumbnails/../../poster.png',
      'thumbnails/../poster.png',
      'thumbnails/',
      'thumbnails',
      'thumbnails/sub/poster.png',
      '',
      '   ',
      '/absolute/poster.png',
      r'C:\absolute\poster.png',
    ];
    for (final invalidPath in invalidPaths) {
      expect(
        () => storagePaths.thumbnailFilePath(invalidPath),
        throwsA(isA<StorageException>()),
        reason: 'Expected storage resolution to reject "$invalidPath"',
      );
      await expectLater(
        repository.insertAnime(
          title: 'Invalid Thumbnail',
          folderPath: animeFolder('invalid-thumbnail'),
          thumbnailPath: invalidPath,
        ),
        throwsA(isA<ValidationException>()),
        reason: 'Expected repository to reject "$invalidPath"',
      );
    }

    expect(
      await repository.getAllAnime().then(
        (items) => items.map((anime) => anime.thumbnailPath).toList(),
      ),
      ['thumbnails/poster.png'],
    );

    await expectLater(
      repository.updateAnime(
        valid.copyWith(thumbnailPath: const Value('documents/poster.png')),
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(
      (await repository.getAnimeById(valid.id))!.thumbnailPath,
      'thumbnails/poster.png',
    );
  });

  test('returns all anime in deterministic order', () async {
    final first = await repository.insertAnime(
      title: 'First',
      folderPath: animeFolder('first'),
    );
    final second = await repository.insertAnime(
      title: 'Second',
      folderPath: animeFolder('second'),
    );

    final all = await repository.getAllAnime();
    expect(all.map((anime) => anime.id), [first.id, second.id]);
  });

  test('updates anime records and preserves createdAt', () async {
    final inserted = await repository.insertAnime(
      title: 'Original',
      folderPath: animeFolder('original'),
      description: 'Old description',
      videoCount: 12,
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final updated = await repository.updateAnime(
      inserted.copyWith(
        title: '  Updated  ',
        description: const Value(null),
        watchStatus: 'completed',
        isFavorite: true,
        thumbnailPath: const Value('thumbnails/updated_xyz789.jpg'),
        videoCount: const Value(0),
      ),
    );

    expect(updated.id, inserted.id);
    expect(updated.title, 'Updated');
    expect(updated.description, isNull);
    expect(updated.watchStatus, 'completed');
    expect(updated.isFavorite, isTrue);
    expect(updated.thumbnailPath, 'thumbnails/updated_xyz789.jpg');
    expect(updated.videoCount, 0);
    expect(updated.createdAt, inserted.createdAt);
    expect(updated.updatedAt.isAfter(inserted.updatedAt), isTrue);

    await expectLater(
      repository.updateAnime(inserted.copyWith(id: 9999)),
      throwsA(isA<AnimeNotFoundException>()),
    );
    await expectLater(
      repository.updateAnime(inserted.copyWith(title: '  ')),
      throwsA(isA<ValidationException>()),
    );
  });

  test(
    'deleting anime cascades links but keeps categories and home tabs',
    () async {
      final action = await categoryRepository.createCategory('Action');
      final anime = await repository.insertAnime(
        title: 'To Delete',
        folderPath: animeFolder('to-delete'),
      );
      final homeTabId = await db
          .into(db.homeTabTable)
          .insert(HomeTabTableCompanion.insert(name: 'Favourites'));
      await db
          .into(db.animeHomeTabTable)
          .insert(
            AnimeHomeTabTableCompanion.insert(
              animeId: anime.id,
              homeTabId: homeTabId,
            ),
          );
      await repository.setCategoriesForAnime(anime.id, [action.id]);

      await repository.deleteAnime(anime.id);

      expect(await repository.getAnimeById(anime.id), isNull);
      expect(await db.select(db.animeCategoryTable).get(), isEmpty);
      expect(await db.select(db.animeHomeTabTable).get(), isEmpty);
      expect(await categoryRepository.getCategories(), hasLength(1));
      // Default (seeded) and Favourites remain; only the link was cascaded.
      expect(await db.select(db.homeTabTable).get(), hasLength(2));

      await expectLater(
        repository.deleteAnime(anime.id),
        throwsA(isA<AnimeNotFoundException>()),
      );
    },
  );

  test('sets, replaces, and retrieves category associations', () async {
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    final comedy = await categoryRepository.createCategory('Comedy');
    final anime = await repository.insertAnime(
      title: 'Associations',
      folderPath: animeFolder('associations'),
    );

    expect(await repository.getCategoriesForAnime(anime.id), isEmpty);

    await repository.setCategoriesForAnime(anime.id, [
      comedy.id,
      action.id,
      comedy.id,
    ]);
    var categories = await repository.getCategoriesForAnime(anime.id);
    expect(categories.map((c) => c.name), ['Action', 'Comedy']);

    await repository.setCategoriesForAnime(anime.id, [drama.id]);
    categories = await repository.getCategoriesForAnime(anime.id);
    expect(categories.map((c) => c.name), ['Drama']);

    await repository.setCategoriesForAnime(anime.id, []);
    expect(await repository.getCategoriesForAnime(anime.id), isEmpty);
  });

  test('association updates fail atomically for missing IDs', () async {
    final action = await categoryRepository.createCategory('Action');
    final anime = await repository.insertAnime(
      title: 'Atomic',
      folderPath: animeFolder('atomic'),
    );
    await repository.setCategoriesForAnime(anime.id, [action.id]);

    await expectLater(
      repository.setCategoriesForAnime(anime.id, [action.id, 9999]),
      throwsA(isA<CategoryNotFoundException>()),
    );
    final stillAssigned = await repository.getCategoriesForAnime(anime.id);
    expect(stillAssigned.map((c) => c.id), [action.id]);

    await expectLater(
      repository.setCategoriesForAnime(9999, [action.id]),
      throwsA(isA<AnimeNotFoundException>()),
    );
    await expectLater(
      repository.getCategoriesForAnime(9999),
      throwsA(isA<AnimeNotFoundException>()),
    );
  });

  test('streams library entries with category IDs and live updates', () async {
    final action = await categoryRepository.createCategory('Action');
    final drama = await categoryRepository.createCategory('Drama');
    final first = await repository.insertAnime(
      title: 'First',
      folderPath: animeFolder('stream-first'),
    );
    final second = await repository.insertAnime(
      title: 'Second',
      folderPath: animeFolder('stream-second'),
    );
    await repository.setCategoriesForAnime(first.id, [drama.id, action.id]);

    final events = <List<AnimeLibraryEntry>>[];
    final subscription = repository.watchLibraryEntries().listen(events.add);
    addTearDown(subscription.cancel);

    await waitUntil(() => events.isNotEmpty);
    var latest = events.last;
    expect(latest.map((item) => item.anime.id), [first.id, second.id]);
    expect(latest.first.categoryIds, {action.id, drama.id});
    expect(latest.last.categoryIds, isEmpty);

    await repository.setCategoriesForAnime(second.id, [action.id]);
    await waitUntil(() => events.last.last.categoryIds.contains(action.id));
    latest = events.last;
    expect(latest.last.categoryIds, {action.id});
    expect(latest.first.categoryIds, {action.id, drama.id});

    await repository.deleteAnime(first.id);
    await waitUntil(() => events.last.length == 1);
    latest = events.last;
    expect(latest.map((item) => item.anime.id), [second.id]);
  });

  test('wraps library stream failures in PersistenceException', () async {
    await db.customStatement('DROP TABLE anime_category');
    await db.customStatement('DROP TABLE anime');

    await expectLater(
      repository.watchLibraryEntries().first,
      throwsA(isA<PersistenceException>()),
    );
  });

  group('updateAnimeScanResult', () {
    test('persists count and UTC timestamp for the exact normalized path without bumping updated_at', () async {
      final inserted = await repository.insertAnime(
        title: 'Scanned',
        folderPath: animeFolder('scan-match'),
      );
      final localScannedAt = DateTime(2025, 3, 4, 5, 6, 7);
      final normalizedVariant = p.join(inserted.folderPath, 'sub', '..');

      final updated = await repository.updateAnimeScanResult(
        animeId: inserted.id,
        expectedFolderPath: '  $normalizedVariant  ',
        videoCount: 7,
        scannedAt: localScannedAt,
      );

      expect(updated, isTrue);
      final reloaded = (await repository.getAnimeById(inserted.id))!;
      expect(reloaded.videoCount, 7);
      expect(reloaded.lastScannedAt, localScannedAt.toUtc());
      expect(reloaded.lastScannedAt!.isUtc, isTrue);
      // A background scan is not a user edit.
      expect(reloaded.updatedAt, inserted.updatedAt);
    });

    test('persists a zero count distinctly from NULL', () async {
      final inserted = await repository.insertAnime(
        title: 'Empty',
        folderPath: animeFolder('scan-zero'),
      );
      final scannedAt = DateTime.utc(2025, 6, 7, 8, 9, 10);

      final updated = await repository.updateAnimeScanResult(
        animeId: inserted.id,
        expectedFolderPath: inserted.folderPath,
        videoCount: 0,
        scannedAt: scannedAt,
      );

      expect(updated, isTrue);
      final reloaded = (await repository.getAnimeById(inserted.id))!;
      expect(reloaded.videoCount, 0);
      expect(reloaded.lastScannedAt, scannedAt);
    });

    test('rejects case-only path differences and writes nothing', () async {
      final inserted = await repository.insertAnime(
        title: 'Case Sensitive',
        folderPath: animeFolder('ScanCase'),
      );
      final lowerCasePath = inserted.folderPath.toLowerCase();
      expect(lowerCasePath, isNot(inserted.folderPath));

      final updated = await repository.updateAnimeScanResult(
        animeId: inserted.id,
        expectedFolderPath: lowerCasePath,
        videoCount: 3,
        scannedAt: DateTime.utc(2025, 1, 1),
      );

      expect(updated, isFalse);
      final reloaded = (await repository.getAnimeById(inserted.id))!;
      expect(reloaded.videoCount, isNull);
      expect(reloaded.lastScannedAt, isNull);
    });

    test(
      'rejects a different path, a deleted record, and negative counts',
      () async {
        final inserted = await repository.insertAnime(
          title: 'Stale',
          folderPath: animeFolder('scan-stale'),
        );
        final scannedAt = DateTime.utc(2025, 1, 1);

        expect(
          await repository.updateAnimeScanResult(
            animeId: inserted.id,
            expectedFolderPath: animeFolder('scan-other'),
            videoCount: 2,
            scannedAt: scannedAt,
          ),
          isFalse,
        );
        expect(
          await repository.updateAnimeScanResult(
            animeId: 9999,
            expectedFolderPath: inserted.folderPath,
            videoCount: 2,
            scannedAt: scannedAt,
          ),
          isFalse,
        );
        expect(
          () => repository.updateAnimeScanResult(
            animeId: inserted.id,
            expectedFolderPath: inserted.folderPath,
            videoCount: -1,
            scannedAt: scannedAt,
          ),
          throwsA(isA<ValidationException>()),
        );
        expect(
          () => repository.updateAnimeScanResult(
            animeId: inserted.id,
            expectedFolderPath: 'relative/folder',
            videoCount: 1,
            scannedAt: scannedAt,
          ),
          throwsA(isA<ValidationException>()),
        );

        final reloaded = (await repository.getAnimeById(inserted.id))!;
        expect(reloaded.videoCount, isNull);
        expect(reloaded.lastScannedAt, isNull);
      },
    );
  });

  group('updateAnimeFolderPath', () {
    test('changes only the folder path, clears scan metadata, and preserves all other data', () async {
      final action = await categoryRepository.createCategory('Action');
      final drama = await categoryRepository.createCategory('Drama');
      final scanTime = DateTime.utc(2025, 2, 3, 4, 5, 6);
      final inserted = await repository.insertAnime(
        title: 'Relink Me',
        folderPath: animeFolder('relink-old'),
        thumbnailPath: 'thumbnails/poster.png',
        description: 'Keep this description',
        episodeCurrent: 4,
        episodeTotal: 12,
        watchStatus: WatchStatusValues.watching,
        isFavorite: true,
        videoCount: 9,
        lastScannedAt: scanTime,
      );
      await repository.setCategoriesForAnime(inserted.id, [
        drama.id,
        action.id,
      ]);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final newPath = animeFolder('relink-new');

      final updated = await repository.updateAnimeFolderPath(
        animeId: inserted.id,
        folderPath: '  ${p.join(newPath, 'nested', '..')}  ',
      );

      expect(updated.folderPath, p.normalize(newPath));
      expect(updated.videoCount, isNull);
      expect(updated.lastScannedAt, isNull);
      expect(updated.updatedAt.isAfter(inserted.updatedAt), isTrue);
      expect(updated.createdAt, inserted.createdAt);
      expect(updated.title, 'Relink Me');
      expect(updated.thumbnailPath, 'thumbnails/poster.png');
      expect(updated.description, 'Keep this description');
      expect(updated.episodeCurrent, 4);
      expect(updated.episodeTotal, 12);
      expect(updated.watchStatus, WatchStatusValues.watching);
      expect(updated.isFavorite, isTrue);
      final categories = await repository.getCategoriesForAnime(inserted.id);
      expect(categories.map((category) => category.name), ['Action', 'Drama']);
    });

    test('rejects missing records and invalid folder paths', () async {
      final inserted = await repository.insertAnime(
        title: 'Relink Errors',
        folderPath: animeFolder('relink-errors'),
        videoCount: 3,
      );

      await expectLater(
        repository.updateAnimeFolderPath(
          animeId: 9999,
          folderPath: animeFolder('relink-missing'),
        ),
        throwsA(isA<AnimeNotFoundException>()),
      );
      await expectLater(
        repository.updateAnimeFolderPath(
          animeId: inserted.id,
          folderPath: 'relative/folder',
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.updateAnimeFolderPath(animeId: inserted.id, folderPath: ' '),
        throwsA(isA<ValidationException>()),
      );

      final reloaded = (await repository.getAnimeById(inserted.id))!;
      expect(reloaded.folderPath, inserted.folderPath);
      expect(reloaded.videoCount, 3);
      expect(reloaded.updatedAt, inserted.updatedAt);
    });
  });

  group('setAnimeFavorite', () {
    test('toggles only is_favorite and bumps updated_at', () async {
      final scanTime = DateTime.utc(2025, 4, 5, 6, 7, 8);
      final inserted = await repository.insertAnime(
        title: 'Favourite Toggle',
        folderPath: animeFolder('favourite-toggle'),
        description: 'Unchanged',
        watchStatus: WatchStatusValues.watching,
        videoCount: 5,
        lastScannedAt: scanTime,
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      final favorited = await repository.setAnimeFavorite(
        animeId: inserted.id,
        isFavorite: true,
      );

      expect(favorited.isFavorite, isTrue);
      expect(favorited.updatedAt.isAfter(inserted.updatedAt), isTrue);
      expect(favorited.title, 'Favourite Toggle');
      expect(favorited.folderPath, inserted.folderPath);
      expect(favorited.description, 'Unchanged');
      expect(favorited.watchStatus, WatchStatusValues.watching);
      expect(favorited.videoCount, 5);
      expect(favorited.lastScannedAt, scanTime);
      expect(favorited.createdAt, inserted.createdAt);

      final unfavorited = await repository.setAnimeFavorite(
        animeId: inserted.id,
        isFavorite: false,
      );
      expect(unfavorited.isFavorite, isFalse);

      await expectLater(
        repository.setAnimeFavorite(animeId: 9999, isFavorite: true),
        throwsA(isA<AnimeNotFoundException>()),
      );
    });
  });

  group('updateAnimeWithCategories scan metadata', () {
    test('preserves scan fields when the stored path is unchanged', () async {
      final scanTime = DateTime.utc(2025, 7, 8, 9, 10, 11);
      final inserted = await repository.insertAnime(
        title: 'Keep Scan',
        folderPath: animeFolder('edit-same-path'),
        videoCount: 7,
        lastScannedAt: scanTime,
      );

      final updated = await repository.updateAnimeWithCategories(
        animeId: inserted.id,
        title: 'Keep Scan Renamed',
        folderPath: p.join(inserted.folderPath, 'sub', '..'),
      );

      expect(updated.videoCount, 7);
      expect(updated.lastScannedAt, scanTime);
      expect(updated.folderPath, inserted.folderPath);
    });

    test(
      'clears scan fields when the normalized path actually changes',
      () async {
        final scanTime = DateTime.utc(2025, 7, 8, 9, 10, 11);
        final inserted = await repository.insertAnime(
          title: 'Change Path',
          folderPath: animeFolder('edit-old-path'),
          videoCount: 7,
          lastScannedAt: scanTime,
        );

        final updated = await repository.updateAnimeWithCategories(
          animeId: inserted.id,
          title: 'Change Path',
          folderPath: animeFolder('edit-new-path'),
        );

        expect(updated.videoCount, isNull);
        expect(updated.lastScannedAt, isNull);
      },
    );

    test('clears scan fields for a case-only stored path change', () async {
      final scanTime = DateTime.utc(2025, 7, 8, 9, 10, 11);
      final inserted = await repository.insertAnime(
        title: 'Case Change',
        folderPath: animeFolder('EditCase'),
        videoCount: 4,
        lastScannedAt: scanTime,
      );
      final caseChangedPath = inserted.folderPath.toLowerCase();
      expect(caseChangedPath, isNot(inserted.folderPath));

      final updated = await repository.updateAnimeWithCategories(
        animeId: inserted.id,
        title: 'Case Change',
        folderPath: caseChangedPath,
      );

      expect(updated.folderPath, p.normalize(caseChangedPath));
      expect(updated.videoCount, isNull);
      expect(updated.lastScannedAt, isNull);
    });
  });

  group('favourites sync with the Default Home collection', () {
    Future<int> defaultTabId() async {
      final tabs = await db.select(db.homeTabTable).get();
      return tabs.singleWhere((tab) => tab.isDefault).id;
    }

    Future<Set<int>> collectionIdsFor(int animeId) async {
      final links = await db.select(db.animeHomeTabTable).get();
      return {
        for (final link in links)
          if (link.animeId == animeId) link.homeTabId,
      };
    }

    test(
      'insert and create paths add Default membership only when favourite',
      () async {
        final defaultId = await defaultTabId();
        final favourite = await repository.insertAnime(
          title: 'Favourite Insert',
          folderPath: animeFolder('fav-insert'),
          isFavorite: true,
        );
        final plain = await repository.insertAnime(
          title: 'Plain Insert',
          folderPath: animeFolder('plain-insert'),
        );
        expect(await collectionIdsFor(favourite.id), {defaultId});
        expect(await collectionIdsFor(plain.id), isEmpty);

        final createdFavourite = await repository.createAnimeWithCategories(
          title: 'Favourite Create',
          folderPath: animeFolder('fav-create'),
          isFavorite: true,
        );
        final createdPlain = await repository.createAnimeWithCategories(
          title: 'Plain Create',
          folderPath: animeFolder('plain-create'),
        );
        expect(await collectionIdsFor(createdFavourite.id), {defaultId});
        expect(await collectionIdsFor(createdPlain.id), isEmpty);

        // Editing the form path toggles Default membership with the flag.
        await repository.updateAnimeWithCategories(
          animeId: createdPlain.id,
          title: 'Plain Create',
          folderPath: createdPlain.folderPath,
          isFavorite: true,
        );
        expect(await collectionIdsFor(createdPlain.id), {defaultId});
        await repository.updateAnimeWithCategories(
          animeId: createdFavourite.id,
          title: 'Favourite Create',
          folderPath: createdFavourite.folderPath,
          isFavorite: false,
        );
        expect(await collectionIdsFor(createdFavourite.id), isEmpty);
      },
    );

    test(
      'setAnimeFavorite syncs only Default and preserves custom collections',
      () async {
        final defaultId = await defaultTabId();
        final customId = await db
            .into(db.homeTabTable)
            .insert(HomeTabTableCompanion.insert(name: 'Seasonal'));
        final anime = await repository.insertAnime(
          title: 'Sync Show',
          folderPath: animeFolder('sync-show'),
          description: 'Unchanged',
          watchStatus: WatchStatusValues.watching,
          videoCount: 4,
        );
        await db
            .into(db.animeHomeTabTable)
            .insert(
              AnimeHomeTabTableCompanion.insert(
                animeId: anime.id,
                homeTabId: customId,
              ),
            );

        final favourited = await repository.setAnimeFavorite(
          animeId: anime.id,
          isFavorite: true,
        );
        expect(favourited.isFavorite, isTrue);
        expect(await collectionIdsFor(anime.id), {defaultId, customId});

        // Re-favouriting does not duplicate the link.
        await repository.setAnimeFavorite(animeId: anime.id, isFavorite: true);
        expect(await db.select(db.animeHomeTabTable).get(), hasLength(2));

        final unfavourited = await repository.setAnimeFavorite(
          animeId: anime.id,
          isFavorite: false,
        );
        expect(unfavourited.isFavorite, isFalse);
        expect(unfavourited.title, 'Sync Show');
        expect(unfavourited.description, 'Unchanged');
        expect(unfavourited.watchStatus, WatchStatusValues.watching);
        expect(unfavourited.videoCount, 4);
        // Only the Default membership is removed; the custom link stays.
        expect(await collectionIdsFor(anime.id), {customId});

        await repository.setAnimeFavorite(animeId: anime.id, isFavorite: true);
        expect(await collectionIdsFor(anime.id), {defaultId, customId});

        // The generic updateAnime and updateAnimeWithCategories paths agree.
        final stored = (await repository.getAnimeById(anime.id))!;
        await repository.updateAnime(stored.copyWith(isFavorite: false));
        expect(await collectionIdsFor(anime.id), {customId});
        await repository.updateAnime(stored.copyWith(isFavorite: true));
        expect(await collectionIdsFor(anime.id), {defaultId, customId});
      },
    );

    test(
      'deleting a favourite anime cascades all its collection links',
      () async {
        final customId = await db
            .into(db.homeTabTable)
            .insert(HomeTabTableCompanion.insert(name: 'Seasonal'));
        final anime = await repository.insertAnime(
          title: 'Delete Favourite',
          folderPath: animeFolder('delete-favourite'),
          isFavorite: true,
        );
        await db
            .into(db.animeHomeTabTable)
            .insert(
              AnimeHomeTabTableCompanion.insert(
                animeId: anime.id,
                homeTabId: customId,
              ),
            );
        expect(await db.select(db.animeHomeTabTable).get(), hasLength(2));

        await repository.deleteAnime(anime.id);

        expect(await db.select(db.animeHomeTabTable).get(), isEmpty);
        final remainingTabs = await db.select(db.homeTabTable).get();
        expect(remainingTabs, hasLength(2));
        expect(remainingTabs.where((tab) => tab.isDefault), hasLength(1));
      },
    );
  });
}

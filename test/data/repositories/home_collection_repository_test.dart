import 'dart:io';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/database_provider.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/repositories/home_collection_repository.dart';
import 'package:anime_library/data/repositories/repository_exceptions.dart';
import 'package:drift/drift.dart' show DatabaseConnection, Value;
import 'package:drift/native.dart';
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
  late HomeCollectionRepository repository;
  late AnimeRepository animeRepository;

  setUp(() {
    db = createTestDatabase();
    repository = HomeCollectionRepository(db);
    animeRepository = AnimeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  var animeCounter = 0;
  Future<AnimeRecord> insertAnime({bool favorite = false}) {
    animeCounter++;
    return animeRepository.insertAnime(
      title: 'Anime $animeCounter',
      folderPath: 'C:\\anime\\Anime$animeCounter',
      isFavorite: favorite,
    );
  }

  test(
    'fresh database always exposes a Default collection pinned first',
    () async {
      var collections = await repository.getCollections();
      expect(collections, hasLength(1));
      expect(collections.single.name, 'Default');
      expect(collections.single.isDefault, isTrue);
      expect(collections.single.sortOrder, 0);

      final ensured = await repository.ensureDefaultCollection();
      expect(ensured.id, collections.single.id);
      expect(ensured.name, 'Default');
      expect(await repository.getCollections(), hasLength(1));

      await repository.createCollection('Seasonal');
      await repository.createCollection('Action');
      collections = await repository.getCollections();
      expect(collections.map((c) => c.name), ['Default', 'Seasonal', 'Action']);
      expect(collections.map((c) => c.sortOrder), [0, 1, 2]);
      expect(collections.first.isDefault, isTrue);
      expect(collections.skip(1).every((c) => !c.isDefault), isTrue);
    },
  );

  test(
    'renames Default while keeping identity and rejects deleting it',
    () async {
      final defaultTab = await repository.ensureDefaultCollection();
      final custom = await repository.createCollection('Seasonal');

      final renamed = await repository.renameCollection(
        defaultTab.id,
        '  My Favourites  ',
      );
      expect(renamed.id, defaultTab.id);
      expect(renamed.name, 'My Favourites');
      expect(renamed.isDefault, isTrue);
      expect(renamed.sortOrder, 0);

      final collections = await repository.getCollections();
      expect(collections.first.id, defaultTab.id);
      expect(collections.first.name, 'My Favourites');
      expect(collections.map((c) => c.id), [defaultTab.id, custom.id]);

      await expectLater(
        repository.deleteCollection(defaultTab.id),
        throwsA(
          isA<ValidationException>().having(
            (error) => error.message,
            'message',
            'The Default collection cannot be deleted.',
          ),
        ),
      );
      await expectLater(
        repository.moveCollection(defaultTab.id, moveLeft: true),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.renameCollection(9999, 'Nope'),
        throwsA(isA<HomeCollectionNotFoundException>()),
      );
      expect(await repository.getCollections(), hasLength(2));
      expect((await repository.getCollections()).first.id, defaultTab.id);
    },
  );

  test('validates collection names when creating and renaming', () async {
    await expectLater(
      repository.createCollection('   '),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.message,
          'message',
          'Enter a collection name.',
        ),
      ),
    );
    await expectLater(
      repository.createCollection('a' * 41),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.message,
          'message',
          'Collection names can be at most 40 characters.',
        ),
      ),
    );
    await expectLater(
      repository.createCollection('Default'),
      throwsA(isA<DuplicateHomeCollectionNameException>()),
    );
    await expectLater(
      repository.createCollection('  default  '),
      throwsA(isA<DuplicateHomeCollectionNameException>()),
    );

    final trimmed = await repository.createCollection('  Rewatch  ');
    expect(trimmed.name, 'Rewatch');
    final maxLength = await repository.createCollection('a' * 40);
    expect(maxLength.name, 'a' * 40);

    await expectLater(
      repository.createCollection('REWATCH'),
      throwsA(isA<DuplicateHomeCollectionNameException>()),
    );
    await expectLater(
      repository.renameCollection(trimmed.id, '   '),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repository.renameCollection(trimmed.id, 'default'),
      throwsA(isA<DuplicateHomeCollectionNameException>()),
    );
    await expectLater(
      repository.renameCollection(trimmed.id, ' ${'a' * 40} '),
      throwsA(isA<DuplicateHomeCollectionNameException>()),
    );
    await expectLater(
      repository.renameCollection(9999, 'Other'),
      throwsA(isA<HomeCollectionNotFoundException>()),
    );

    final unchanged = await repository.getCollections();
    expect(unchanged.map((c) => c.name), ['Default', 'Rewatch', 'a' * 40]);
  });

  test(
    'custom collections rename, reorder, and delete without touching anime',
    () async {
      final anime = await insertAnime();
      final other = await insertAnime();
      final seasonal = await repository.createCollection('Seasonal');
      final rewatch = await repository.createCollection('Rewatch');
      final episodeId = await db
          .into(db.episodeTable)
          .insert(
            EpisodeTableCompanion.insert(
              animeId: anime.id,
              relPath: 'episode01.mp4',
              fileName: 'episode01.mp4',
              positionMs: const Value(45000),
              durationMs: const Value(120000),
              createdAt: DateTime.utc(2026, 1, 1),
            ),
          );

      await repository.applyCollectionChanges(
        animeIds: [anime.id],
        addCollectionIds: [seasonal.id, rewatch.id],
      );
      await repository.applyCollectionChanges(
        animeIds: [other.id],
        addCollectionIds: [seasonal.id],
      );

      // Move right then left reorders custom collections only.
      await repository.moveCollection(seasonal.id, moveLeft: false);
      var collections = await repository.getCollections();
      expect(collections.map((c) => c.name), [
        'Default',
        'Rewatch',
        'Seasonal',
      ]);
      expect(collections.map((c) => c.sortOrder), [0, 1, 2]);

      await repository.moveCollection(seasonal.id, moveLeft: true);
      collections = await repository.getCollections();
      expect(collections.map((c) => c.name), [
        'Default',
        'Seasonal',
        'Rewatch',
      ]);

      // Boundary moves are no-ops.
      await repository.moveCollection(seasonal.id, moveLeft: true);
      await repository.moveCollection(rewatch.id, moveLeft: false);
      collections = await repository.getCollections();
      expect(collections.map((c) => c.name), [
        'Default',
        'Seasonal',
        'Rewatch',
      ]);
      await expectLater(
        repository.moveCollection(9999, moveLeft: true),
        throwsA(isA<HomeCollectionNotFoundException>()),
      );

      final renamed = await repository.renameCollection(
        seasonal.id,
        'Season Two',
      );
      expect(renamed.name, 'Season Two');
      expect(renamed.sortOrder, 1);
      expect(renamed.isDefault, isFalse);

      final membershipsBefore = await repository.getMemberships();
      expect(membershipsBefore[anime.id], {seasonal.id, rewatch.id});
      expect(membershipsBefore[other.id], {seasonal.id});

      // Deleting a custom collection keeps anime, episodes, other collections.
      await repository.deleteCollection(rewatch.id);

      collections = await repository.getCollections();
      expect(collections.map((c) => c.name), ['Default', 'Season Two']);
      expect(await animeRepository.getAnimeById(anime.id), isNotNull);
      expect(await animeRepository.getAnimeById(other.id), isNotNull);
      final memberships = await repository.getMemberships();
      expect(memberships[anime.id], {seasonal.id});
      expect(memberships[other.id], {seasonal.id});
      final episodes = await db.select(db.episodeTable).get();
      expect(episodes, hasLength(1));
      expect(episodes.single.id, episodeId);
      expect(episodes.single.positionMs, 45000);

      await expectLater(
        repository.deleteCollection(rewatch.id),
        throwsA(isA<HomeCollectionNotFoundException>()),
      );
      await expectLater(
        repository.deleteCollection(9999),
        throwsA(isA<HomeCollectionNotFoundException>()),
      );
    },
  );

  test('assigns and unassigns multiple anime across custom collections without duplicates', () async {
    final first = await insertAnime();
    final second = await insertAnime();
    final seasonal = await repository.createCollection('Seasonal');
    final rewatch = await repository.createCollection('Rewatch');
    final defaultTab = await repository.ensureDefaultCollection();

    await repository.applyCollectionChanges(
      animeIds: [first.id, second.id],
      addCollectionIds: [seasonal.id, rewatch.id],
    );
    var memberships = await repository.getMemberships();
    expect(memberships[first.id], {seasonal.id, rewatch.id});
    expect(memberships[second.id], {seasonal.id, rewatch.id});
    expect(memberships[first.id], isNot(contains(defaultTab.id)));
    expect(await db.select(db.animeHomeTabTable).get(), hasLength(4));

    // Re-adding is idempotent and never duplicates links.
    await repository.applyCollectionChanges(
      animeIds: [first.id, second.id],
      addCollectionIds: [seasonal.id, rewatch.id],
    );
    expect(await db.select(db.animeHomeTabTable).get(), hasLength(4));

    // Unchecking removes only that membership.
    await repository.applyCollectionChanges(
      animeIds: [first.id],
      removeCollectionIds: [seasonal.id],
    );
    memberships = await repository.getMemberships();
    expect(memberships[first.id], {rewatch.id});
    expect(memberships[second.id], {seasonal.id, rewatch.id});

    await repository.setCollectionMembership(
      animeIds: [second.id],
      collectionId: rewatch.id,
      assigned: false,
    );
    memberships = await repository.getMemberships();
    expect(memberships[second.id], {seasonal.id});

    await repository.setCollectionMembership(
      animeIds: [first.id],
      collectionId: seasonal.id,
      assigned: true,
    );
    memberships = await repository.getMemberships();
    expect(memberships[first.id], {seasonal.id, rewatch.id});
  });

  test(
    'rejects invalid, default, overlapping, and missing targets atomically',
    () async {
      final first = await insertAnime();
      final second = await insertAnime();
      final seasonal = await repository.createCollection('Seasonal');
      final rewatch = await repository.createCollection('Rewatch');
      final defaultTab = await repository.ensureDefaultCollection();
      await repository.applyCollectionChanges(
        animeIds: [first.id],
        addCollectionIds: [seasonal.id],
      );

      await expectLater(
        repository.applyCollectionChanges(
          animeIds: [first.id, 9999],
          addCollectionIds: [rewatch.id],
        ),
        throwsA(isA<AnimeNotFoundException>()),
      );
      await expectLater(
        repository.applyCollectionChanges(
          animeIds: [first.id],
          addCollectionIds: [9999],
        ),
        throwsA(isA<HomeCollectionNotFoundException>()),
      );
      await expectLater(
        repository.applyCollectionChanges(
          animeIds: [first.id],
          addCollectionIds: [defaultTab.id],
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.applyCollectionChanges(
          animeIds: [first.id],
          removeCollectionIds: [defaultTab.id],
        ),
        throwsA(isA<ValidationException>()),
      );
      await expectLater(
        repository.applyCollectionChanges(
          animeIds: [first.id],
          addCollectionIds: [seasonal.id],
          removeCollectionIds: [seasonal.id],
        ),
        throwsA(isA<ValidationException>()),
      );

      // None of the rejected calls partially applied anything.
      final memberships = await repository.getMemberships();
      expect(memberships[first.id], {seasonal.id});
      expect(memberships[second.id], isNull);
      expect(await db.select(db.animeHomeTabTable).get(), hasLength(1));

      await repository.applyCollectionChanges(animeIds: const []);
      expect(await db.select(db.animeHomeTabTable).get(), hasLength(1));
    },
  );

  test('removeFromHomeMemberships unfavourites and clears all memberships but keeps records', () async {
    final favourite = await insertAnime(favorite: true);
    final plain = await insertAnime();
    final seasonal = await repository.createCollection('Seasonal');
    final defaultTab = await repository.ensureDefaultCollection();

    expect((await repository.getMemberships())[favourite.id], {defaultTab.id});
    await repository.applyCollectionChanges(
      animeIds: [favourite.id, plain.id],
      addCollectionIds: [seasonal.id],
    );
    await db
        .into(db.episodeTable)
        .insert(
          EpisodeTableCompanion.insert(
            animeId: favourite.id,
            relPath: 'episode01.mp4',
            fileName: 'episode01.mp4',
            positionMs: const Value(30000),
            createdAt: DateTime.utc(2026, 1, 1),
          ),
        );
    final before = (await animeRepository.getAnimeById(favourite.id))!;
    await Future<void>.delayed(const Duration(milliseconds: 10));

    final removed = await repository.removeFromHomeMemberships([
      favourite.id,
      plain.id,
      9999,
    ]);
    expect(removed, 2);

    final reloaded = (await animeRepository.getAnimeById(favourite.id))!;
    expect(reloaded.isFavorite, isFalse);
    expect(reloaded.title, before.title);
    expect(reloaded.folderPath, before.folderPath);
    expect(reloaded.updatedAt.isAfter(before.updatedAt), isTrue);
    expect(await animeRepository.getAnimeById(plain.id), isNotNull);
    expect(await repository.getMemberships(), isEmpty);
    final episodes = await db.select(db.episodeTable).get();
    expect(episodes, hasLength(1));
    expect(episodes.single.positionMs, 30000);
    expect(await db.select(db.homeTabTable).get(), hasLength(2));

    expect(await repository.removeFromHomeMemberships(const []), 0);
    expect(await repository.removeFromHomeMemberships([9999]), 0);
  });

  test('watch streams emit ordered collections and memberships live', () async {
    final collectionEvents = <List<String>>[];
    final membershipEvents = <Map<int, Set<int>>>[];
    final collectionSubscription = repository.watchCollections().listen(
      (rows) => collectionEvents.add(rows.map((r) => r.name).toList()),
    );
    final membershipSubscription = repository.watchMemberships().listen(
      membershipEvents.add,
    );
    addTearDown(collectionSubscription.cancel);
    addTearDown(membershipSubscription.cancel);

    await waitUntil(() => collectionEvents.isNotEmpty);
    await waitUntil(() => membershipEvents.isNotEmpty);
    expect(collectionEvents.last, ['Default']);
    expect(membershipEvents.last, isEmpty);

    final anime = await insertAnime(favorite: true);
    final custom = await repository.createCollection('Seasonal');
    await waitUntil(() => collectionEvents.last.length == 2);
    expect(collectionEvents.last, ['Default', 'Seasonal']);

    await repository.applyCollectionChanges(
      animeIds: [anime.id],
      addCollectionIds: [custom.id],
    );
    await waitUntil(
      () => membershipEvents.last[anime.id]?.contains(custom.id) ?? false,
    );
    final defaultId = (await repository.ensureDefaultCollection()).id;
    expect(membershipEvents.last[anime.id], {defaultId, custom.id});
  });

  test('collections and memberships persist across reopening', () async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'anime_library_home_collections_',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    final databaseFile = File(p.join(tempDirectory.path, 'library.sqlite'));
    AppDatabase open() {
      return createAppDatabase(
        DatabaseConnection(
          NativeDatabase(databaseFile),
          closeStreamsSynchronously: true,
        ),
      );
    }

    int animeId;
    int seasonalId;
    int renamedDefaultId;
    final firstSession = open();
    try {
      await firstSession.ensureInitialized();
      final firstRepository = HomeCollectionRepository(firstSession);
      final defaultTab = await firstRepository.ensureDefaultCollection();
      final renamed = await firstRepository.renameCollection(
        defaultTab.id,
        'Favourites',
      );
      renamedDefaultId = renamed.id;
      final seasonal = await firstRepository.createCollection('Seasonal');
      seasonalId = seasonal.id;
      final anime = await AnimeRepository(firstSession).insertAnime(
        title: 'Persisted Show',
        folderPath: r'C:\anime\Persisted',
        isFavorite: true,
      );
      animeId = anime.id;
      await firstRepository.applyCollectionChanges(
        animeIds: [anime.id],
        addCollectionIds: [seasonal.id],
      );
    } finally {
      await firstSession.close();
    }

    final secondSession = open();
    try {
      await secondSession.ensureInitialized();
      final secondRepository = HomeCollectionRepository(secondSession);
      final ensured = await secondRepository.ensureDefaultCollection();
      expect(ensured.id, renamedDefaultId);
      expect(ensured.name, 'Favourites');
      expect(ensured.isDefault, isTrue);

      final collections = await secondRepository.getCollections();
      expect(collections.map((c) => c.name), ['Favourites', 'Seasonal']);
      expect(collections.map((c) => c.sortOrder), [0, 1]);

      final memberships = await secondRepository.getMemberships();
      expect(memberships[animeId], {renamedDefaultId, seasonalId});
    } finally {
      await secondSession.close();
    }
  });
}

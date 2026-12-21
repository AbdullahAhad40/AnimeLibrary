import 'dart:async';

import 'package:anime_library/data/db/database.dart';
import 'package:anime_library/data/db/tables.dart';
import 'package:anime_library/data/repositories/anime_repository.dart';
import 'package:anime_library/data/services/folder_status_service.dart';
import 'package:anime_library/features/library/library_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_folder_status_service.dart';

const String pathA = r'C:\anime\a';
const String pathB = r'C:\anime\b';

AnimeLibraryEntry entry({required int id, required String folderPath}) {
  final now = DateTime.utc(2025, 1, 1);
  return AnimeLibraryEntry(
    anime: AnimeRecord(
      id: id,
      title: 'Anime $id',
      folderPath: folderPath,
      thumbnailPath: null,
      description: null,
      episodeCurrent: null,
      episodeTotal: null,
      watchStatus: WatchStatusValues.none,
      isFavorite: false,
      videoCount: null,
      lastScannedAt: null,
      createdAt: now,
      updatedAt: now,
    ),
    categoryIds: const <int>{},
  );
}

class _ThrowingFolderStatusService implements FolderStatusService {
  @override
  Future<Map<String, FolderAvailability>> checkFolders(
    Iterable<String> folderPaths,
  ) async {
    throw StateError('folder probe failed');
  }
}

void main() {
  late StreamController<List<AnimeLibraryEntry>> entries;
  late ControlledFolderStatusService service;
  late ProviderContainer container;

  setUp(() {
    entries = StreamController<List<AnimeLibraryEntry>>();
    service = ControlledFolderStatusService();
    container = ProviderContainer(
      overrides: [
        libraryEntriesProvider.overrideWith((ref) => entries.stream),
        folderStatusServiceProvider.overrideWithValue(service),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await entries.close();
    });
    final subscription = container.listen(
      folderAvailabilityProvider,
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);
  });

  FolderAvailabilityState readState() {
    return container.read(folderAvailabilityProvider);
  }

  test('starts a single bounded check after entries arrive', () async {
    container.read(folderAvailabilityProvider);

    entries.add([entry(id: 1, folderPath: pathA)]);
    await pumpEventQueue();

    expect(service.callCount, 1);
    expect(service.maxConcurrentChecks, 1);
    expect(readState().isChecking, isTrue);
    expect(readState().hasCompletedCheck, isFalse);

    service.completeNext();
    await pumpEventQueue();

    expect(readState().isChecking, isFalse);
    expect(readState().hasCompletedCheck, isTrue);
    expect(readState().byPath, {pathA: FolderAvailability.exists});
    expect(readState().unknownCount, 0);
  });

  test('keeps the previous snapshot while a new check is running', () async {
    container.read(folderAvailabilityProvider);
    entries.add([entry(id: 1, folderPath: pathA)]);
    await pumpEventQueue();
    service.completeNext();
    await pumpEventQueue();

    expect(readState().byPath, {pathA: FolderAvailability.exists});

    entries.add([
      entry(id: 1, folderPath: pathA),
      entry(id: 2, folderPath: pathB),
    ]);
    await pumpEventQueue();

    expect(service.callCount, 2);
    expect(readState().isChecking, isTrue);
    expect(readState().byPath, {pathA: FolderAvailability.exists});

    service.completeNext(status: FolderAvailability.missing);
    await pumpEventQueue();

    expect(readState().isChecking, isFalse);
    expect(readState().byPath, {
      pathA: FolderAvailability.missing,
      pathB: FolderAvailability.missing,
    });
  });

  test('coalesces concurrent refreshes into one follow-up batch', () async {
    container.read(folderAvailabilityProvider);
    entries.add([entry(id: 1, folderPath: pathA)]);
    await pumpEventQueue();
    expect(service.callCount, 1);

    final notifier = container.read(folderAvailabilityProvider.notifier);
    final first = notifier.refresh();
    final second = notifier.refresh();
    await pumpEventQueue();

    expect(service.callCount, 1);
    expect(service.maxConcurrentChecks, 1);

    service.completeNext();
    await pumpEventQueue();

    expect(service.callCount, 2);
    expect(service.maxConcurrentChecks, 1);

    service.completeNext();
    await pumpEventQueue();
    await Future.wait([first, second]);

    expect(readState().isChecking, isFalse);
    expect(readState().hasCompletedCheck, isTrue);
  });

  test('does not re-check unchanged paths after a completed batch', () async {
    container.read(folderAvailabilityProvider);
    final anime = entry(id: 1, folderPath: pathA);
    entries.add([anime]);
    await pumpEventQueue();
    service.completeNext();
    await pumpEventQueue();

    expect(service.callCount, 1);

    entries.add([anime]);
    await pumpEventQueue();

    expect(service.callCount, 1);
  });

  test('retains the last snapshot when the service fails', () async {
    final failing = ProviderContainer(
      overrides: [
        libraryEntriesProvider.overrideWith((ref) => entries.stream),
        folderStatusServiceProvider.overrideWithValue(
          _ThrowingFolderStatusService(),
        ),
      ],
    );
    addTearDown(failing.dispose);
    final subscription = failing.listen(
      folderAvailabilityProvider,
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(subscription.close);

    failing.read(folderAvailabilityProvider);
    entries.add([entry(id: 1, folderPath: pathA)]);
    await pumpEventQueue();

    final state = failing.read(folderAvailabilityProvider);
    expect(state.byPath, isEmpty);
    expect(state.isChecking, isFalse);
    expect(state.hasCompletedCheck, isFalse);
  });

  test('counts unknown folders in the completed snapshot', () async {
    container.read(folderAvailabilityProvider);
    entries.add([
      entry(id: 1, folderPath: pathA),
      entry(id: 2, folderPath: pathB),
    ]);
    await pumpEventQueue();

    service.completeNext(status: FolderAvailability.unknown);
    await pumpEventQueue();

    expect(readState().unknownCount, 2);
    expect(readState().byPath.values, everyElement(FolderAvailability.unknown));
  });

  test('does nothing while entries are empty', () async {
    container.read(folderAvailabilityProvider);
    entries.add(const []);
    await pumpEventQueue();

    expect(service.callCount, 0);
    expect(readState().isChecking, isFalse);
  });

  test('ignores completion after the container is disposed', () async {
    final localEntries = StreamController<List<AnimeLibraryEntry>>();
    final localService = ControlledFolderStatusService();
    final localContainer = ProviderContainer(
      overrides: [
        libraryEntriesProvider.overrideWith((ref) => localEntries.stream),
        folderStatusServiceProvider.overrideWithValue(localService),
      ],
    );
    final subscription = localContainer.listen(
      folderAvailabilityProvider,
      (previous, next) {},
      fireImmediately: true,
    );

    localContainer.read(folderAvailabilityProvider);
    localEntries.add([entry(id: 1, folderPath: pathA)]);
    await pumpEventQueue();
    expect(localService.callCount, 1);

    localContainer.dispose();
    subscription.close();
    localService.completeNext();
    await pumpEventQueue();

    await localEntries.close();
  });
}

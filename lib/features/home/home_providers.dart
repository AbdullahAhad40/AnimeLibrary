import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart' show HomeTab;
import '../../data/repositories/episode_repository.dart';
import '../../data/repositories/home_collection_repository.dart';

/// Continue Watching entries for the Home row, kept live by the repository.
final continueWatchingProvider = StreamProvider<List<ContinueWatchingEntry>>((
  ref,
) {
  return ref.watch(episodeRepositoryProvider).watchContinueWatching();
});

/// Home collections (Default first, then custom collections in user order).
final homeCollectionsProvider = StreamProvider<List<HomeTab>>((ref) {
  return ref.watch(homeCollectionRepositoryProvider).watchCollections();
});

/// Collection memberships keyed by anime id.
final homeMembershipsProvider = StreamProvider<Map<int, Set<int>>>((ref) {
  return ref.watch(homeCollectionRepositoryProvider).watchMemberships();
});

/// Currently selected Home collection id; null falls back to Default.
class SelectedHomeCollectionController extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int collectionId) {
    state = collectionId;
  }
}

final selectedHomeCollectionProvider =
    NotifierProvider<SelectedHomeCollectionController, int?>(
      SelectedHomeCollectionController.new,
    );

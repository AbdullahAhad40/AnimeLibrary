import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/db/database.dart' show EpisodeGroupRecord, EpisodeRecord;
import '../../data/repositories/episode_repository.dart';
import '../../data/services/episode_models.dart';

/// Ordered episode rows for one anime, kept live by the repository stream.
final episodeListProvider = StreamProvider.family<List<EpisodeRecord>, int>((
  ref,
  animeId,
) {
  return ref.watch(episodeRepositoryProvider).watchOrderedEpisodes(animeId);
});

/// Season groups for one anime, ordered by their stored sort order.
final episodeGroupsProvider =
    StreamProvider.family<List<EpisodeGroupRecord>, int>((ref, animeId) {
      return ref.watch(episodeRepositoryProvider).watchEpisodeGroups(animeId);
    });

/// Watched / total counts for every anime, used by badges and progress chips.
final episodeCountsProvider = StreamProvider<Map<int, EpisodeCounts>>((ref) {
  return ref.watch(episodeRepositoryProvider).watchEpisodeCounts();
});

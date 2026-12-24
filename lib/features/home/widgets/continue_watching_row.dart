import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/storage/storage_paths_provider.dart';
import '../../../data/repositories/episode_repository.dart';
import '../../../data/services/natural_sort.dart';
import '../../../shared/widgets/anime_poster_image.dart';
import '../../anime_detail/episode_list_controller.dart';
import '../home_providers.dart';

/// Horizontal list of recently played anime for the Home page.
///
/// The row is hidden while nothing has been played yet, so the Home page
/// keeps its original appearance on a fresh library.
class ContinueWatchingRow extends ConsumerWidget {
  const ContinueWatchingRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(continueWatchingProvider).value;
    if (entries == null || entries.isEmpty) {
      return const SizedBox.shrink();
    }
    final storagePaths = ref.watch(storagePathsProvider);

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              'Continue Watching',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 230,
            child: ListView.separated(
              key: const Key('continue-watching-row'),
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              itemCount: entries.length,
              separatorBuilder: (context, index) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final entry = entries[index];
                return _ContinueWatchingCard(
                  entry: entry,
                  posterPath: resolveAnimePosterPath(entry.anime, storagePaths),
                  onTap: () => unawaited(
                    context.push<void>(AppRoutes.player(entry.episode.id)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ContinueWatchingCard extends StatelessWidget {
  const _ContinueWatchingCard({
    required this.entry,
    required this.posterPath,
    required this.onTap,
  });

  final ContinueWatchingEntry entry;
  final String? posterPath;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final episode = entry.episode;
    final duration = episode.durationMs ?? 0;
    final fraction = duration > 0
        ? (episode.positionMs / duration).clamp(0.0, 1.0).toDouble()
        : 0.0;

    return SizedBox(
      width: 140,
      child: InkWell(
        key: ValueKey('continue-watching-card-${entry.anime.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AnimePosterImage(
                      anime: entry.anime,
                      posterPath: posterPath,
                      cacheWidth: 300,
                    ),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: LinearProgressIndicator(
                        key: ValueKey(
                          'continue-watching-progress-${episode.id}',
                        ),
                        value: fraction,
                        minHeight: 4,
                        backgroundColor: Colors.black.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              entry.anime.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              _episodeLine(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _episodeLine() {
    final episode = entry.episode;
    final number = episode.episodeNumber;
    final label = number != null
        ? 'Episode ${formatEpisodeNumber(number)}'
        : episodeBaseName(episode.fileName);
    return '${entry.groupDisplayName} \u00B7 $label';
  }
}

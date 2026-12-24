import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_layout.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/repositories/stats_repository.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/folder_status_service.dart';
import '../anime_detail/episode_list_controller.dart' show formatFileSize;
import '../library/library_providers.dart';
import '../settings/app_settings_provider.dart';

/// Scrollable grid of number cards computed from the library database.
class StatisticsPage extends ConsumerWidget {
  const StatisticsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statsAsync = ref.watch(statisticsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistics'),
        actions: [
          IconButton(
            key: const Key('stats-refresh-button'),
            tooltip: 'Refresh statistics',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => ref.invalidate(statisticsProvider),
          ),
        ],
      ),
      body: statsAsync.when(
        loading: () => const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
        error: (error, stackTrace) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_errorMessage(error), textAlign: TextAlign.center),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => ref.invalidate(statisticsProvider),
                  child: const Text('Try again'),
                ),
              ],
            ),
          ),
        ),
        data: (stats) {
          final missingFolders = _countMissingFolders(ref);
          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(statisticsProvider);
              await ref.read(statisticsProvider.future);
            },
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppLayout.maxStatsWidth,
                ),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: AppLayout.pageInsets,
                  children: [
                    _StatsSection(
                      title: 'Library',
                      children: [
                        _StatCard(
                          key: const Key('stat-total-anime'),
                          label: 'Total anime',
                          value: '${stats.totalAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-favourites'),
                          label: 'Favourites',
                          value: '${stats.favoriteAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-watching'),
                          label: 'Watching',
                          value: '${stats.watchingAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-completed'),
                          label: 'Completed',
                          value: '${stats.completedAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-dropped'),
                          label: 'Dropped',
                          value: '${stats.droppedAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-no-status'),
                          label: 'No status',
                          value: '${stats.noStatusAnime}',
                        ),
                        _StatCard(
                          key: const Key('stat-folders-missing'),
                          label: 'Folders missing',
                          value: '$missingFolders',
                        ),
                        _StatCard(
                          key: const Key('stat-anime-no-episodes'),
                          label: 'Anime with no episodes',
                          value: '${stats.animeWithNoEpisodes}',
                        ),
                      ],
                    ),
                    _StatsSection(
                      title: 'Episodes',
                      children: [
                        _StatCard(
                          key: const Key('stat-total-episodes'),
                          label: 'Total episodes',
                          value: '${stats.totalEpisodes}',
                        ),
                        _StatCard(
                          key: const Key('stat-watched-episodes'),
                          label: 'Watched',
                          value: '${stats.watchedEpisodes}',
                        ),
                        _StatCard(
                          key: const Key('stat-in-progress-episodes'),
                          label: 'In progress',
                          value: '${stats.inProgressEpisodes}',
                        ),
                        _StatCard(
                          key: const Key('stat-unwatched-episodes'),
                          label: 'Unwatched',
                          value: '${stats.unwatchedEpisodes}',
                        ),
                        _StatCard(
                          key: const Key('stat-percent-watched'),
                          label: 'Percent watched',
                          value: formatWatchedPercent(
                            stats.watchedEpisodes,
                            stats.totalEpisodes,
                          ),
                        ),
                      ],
                    ),
                    _StatsSection(
                      title: 'Time',
                      children: [
                        _StatCard(
                          key: const Key('stat-time-watched'),
                          label: 'Time watched',
                          value: formatWatchDuration(stats.timeWatchedMs),
                        ),
                        _StatCard(
                          key: const Key('stat-runtime-played'),
                          label: 'Runtime of played episodes',
                          value: formatWatchDuration(stats.runtimeOfPlayedMs),
                        ),
                      ],
                    ),
                    _StatsSection(
                      title: 'Organization',
                      children: [
                        _StatCard(
                          key: const Key('stat-categories'),
                          label: 'Categories',
                          value: '${stats.categoriesCount}',
                        ),
                        _StatCard(
                          key: const Key('stat-home-tabs'),
                          label: 'Home tabs',
                          value: '${stats.homeTabsCount}',
                        ),
                      ],
                    ),
                    _ListCard(
                      key: const Key('stat-anime-per-category'),
                      title: 'Anime per category',
                      emptyLabel: 'No categories yet.',
                      rows: [
                        for (final entry in stats.animePerCategory)
                          _ListRow(
                            key: ValueKey('stat-category-${entry.name}'),
                            label: entry.name,
                            value: '${entry.animeCount}',
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _ListCard(
                      key: const Key('stat-top-anime'),
                      title: 'Top anime by watched episodes',
                      emptyLabel: 'No watched episodes yet.',
                      rows: [
                        for (
                          var index = 0;
                          index < stats.topAnime.length;
                          index++
                        )
                          _ListRow(
                            key: ValueKey('stat-top-$index'),
                            label:
                                '${index + 1}. ${stats.topAnime[index].title}',
                            value: '${stats.topAnime[index].watchedCount}',
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    _StatsSection(
                      title: 'Storage',
                      children: [
                        _StatCard(
                          key: const Key('stat-database-size'),
                          label: 'Database size',
                          value: formatFileSize(stats.databaseSizeBytes),
                        ),
                        _StatCard(
                          key: const Key('stat-thumbnails'),
                          label: 'Thumbnails',
                          value:
                              '${stats.thumbnailCount} · '
                              '${formatFileSize(stats.thumbnailSizeBytes)}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Counts anime whose folder was definitively reported missing.
  ///
  /// Unknown results are never counted as missing. When folder checks are
  /// disabled in Settings the count stays at zero instead of starting a new
  /// check.
  int _countMissingFolders(WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider).value;
    final checkFolders =
        settings?.checkFoldersAtStartup ??
        AppSettingsDefaults.checkFoldersAtStartup;
    if (!checkFolders) {
      return 0;
    }
    final folderState = ref.watch(folderAvailabilityProvider);
    final entries = ref.watch(libraryEntriesProvider).value ?? const [];
    var missing = 0;
    for (final entry in entries) {
      final path = normalizeFolderStatusPath(entry.anime.folderPath);
      if (folderState.byPath[path] == FolderAvailability.missing) {
        missing++;
      }
    }
    return missing;
  }

  String _errorMessage(Object error) {
    if (error is RepositoryException) {
      return error.message;
    }
    return 'Could not load statistics. Please try again.';
  }
}

class _StatsSection extends StatelessWidget {
  const _StatsSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppLayout.sectionGap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PageSectionHeader(title: title),
          LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 12.0;
              const minCardWidth = 160.0;
              final width = constraints.maxWidth;
              final columns = ((width + spacing) / (minCardWidth + spacing))
                  .floor()
                  .clamp(2, 6);
              final cardWidth = (width - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  for (final child in children)
                    SizedBox(width: cardWidth, child: child),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _ListRow {
  const _ListRow({required this.key, required this.label, required this.value});

  final Key key;
  final String label;
  final String value;
}

class _ListCard extends StatelessWidget {
  const _ListCard({
    super.key,
    required this.title,
    required this.emptyLabel,
    required this.rows,
  });

  final String title;
  final String emptyLabel;
  final List<_ListRow> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: rows.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      emptyLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    children: [
                      for (final row in rows)
                        Padding(
                          key: row.key,
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  row.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                row.value,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

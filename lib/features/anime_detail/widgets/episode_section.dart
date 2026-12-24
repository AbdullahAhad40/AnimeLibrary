import 'dart:async';

import 'package:flutter/services.dart' show HardwareKeyboard;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../../core/services/file_open_service.dart';
import '../../../core/theme/app_theme_extensions.dart';
import '../../../data/db/database.dart' show EpisodeGroupRecord, EpisodeRecord;
import '../../../data/repositories/episode_repository.dart';
import '../../../data/repositories/repository_exceptions.dart';
import '../../../data/services/app_settings.dart';
import '../../../data/services/natural_sort.dart';
import '../../settings/app_settings_provider.dart';
import '../episode_list_controller.dart';
import '../episode_providers.dart';

/// Lazy episode list shown below the anime detail header.
///
/// The section owns the visual list, group chips, filter, sort toggle, row
/// actions, and single-row watched toggles. Selection mode state lives in
/// [controller] so the parent page can show the contextual top bar and the
/// bottom action bar.
class EpisodeSection extends ConsumerStatefulWidget {
  const EpisodeSection({
    super.key,
    required this.animeId,
    required this.folderPath,
    required this.controller,
    required this.onPlayEpisode,
  });

  final int animeId;
  final String folderPath;
  final EpisodeListController controller;
  final ValueChanged<EpisodeRecord> onPlayEpisode;

  @override
  ConsumerState<EpisodeSection> createState() => _EpisodeSectionState();
}

class _EpisodeSectionState extends ConsumerState<EpisodeSection> {
  @override
  Widget build(BuildContext context) {
    final episodesAsync = ref.watch(episodeListProvider(widget.animeId));
    final groupsAsync = ref.watch(episodeGroupsProvider(widget.animeId));
    final episodes = episodesAsync.value;
    final groups = groupsAsync.value ?? const <EpisodeGroupRecord>[];
    final showExtras =
        ref.watch(appSettingsProvider).value?.showExtras ??
        AppSettingsDefaults.showExtras;

    if (episodes != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        widget.controller.setShowExtras(showExtras);
        widget.controller.updateData(episodes: episodes, groups: groups);
      });
    }

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        if (episodes == null) {
          if (episodesAsync.hasError) {
            return const SliverToBoxAdapter(child: SizedBox(height: 8));
          }
          return const SliverToBoxAdapter(child: SizedBox(height: 8));
        }
        if (episodes.isEmpty) {
          return const SliverToBoxAdapter(child: SizedBox(height: 0));
        }
        if (!identical(widget.controller.episodes, episodes)) {
          // The post-frame callback has not pushed this snapshot yet.
          return const SliverToBoxAdapter(child: SizedBox(height: 8));
        }
        return _buildSlivers(context, widget.controller, groups);
      },
    );
  }

  Widget _buildSlivers(
    BuildContext context,
    EpisodeListController controller,
    List<EpisodeGroupRecord> groups,
  ) {
    final visible = controller.visibleEpisodes;
    return SliverMainAxisGroup(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          sliver: SliverToBoxAdapter(
            child: _buildHeader(context, controller, groups),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
          sliver: visible.isEmpty
              ? SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text(
                        'No episodes match this filter.',
                        key: const Key('episode-empty-filter'),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                )
              : SliverList.builder(
                  itemCount: visible.length,
                  itemBuilder: (context, index) =>
                      _buildRow(context, controller, visible[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context,
    EpisodeListController controller,
    List<EpisodeGroupRecord> groups,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final counts = controller.counts;
    final primary = controller.primaryAction;
    final visibleCount = controller.visibleEpisodes.length;
    final progress = counts.total == 0 ? 0.0 : counts.watched / counts.total;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (groups.length >= 2) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                key: const Key('episode-group-all'),
                label: Text('All · ${counts.total}'),
                selected: controller.selectedGroupKey == null,
                onSelected: (_) => controller.setGroup(null),
              ),
              for (final group in groups)
                ChoiceChip(
                  key: Key(
                    'episode-group-chip-${group.groupKey.isEmpty ? 'main' : group.groupKey}',
                  ),
                  label: Text(
                    '${controller.groupDisplayName(group.groupKey)} · ${controller.countsForGroup(group.groupKey).total}',
                  ),
                  selected: controller.selectedGroupKey == group.groupKey,
                  onSelected: (_) => controller.setGroup(group.groupKey),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Text(
          'Watched ${counts.watched} / ${counts.total}',
          key: const Key('episode-counts'),
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            key: const Key('episode-counts-progress'),
            value: progress,
            minHeight: 6,
            backgroundColor: colorScheme.surfaceContainerHighest,
          ),
        ),
        if (primary != null) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const Key('episode-primary-action'),
            onPressed: () => widget.onPlayEpisode(primary.episode),
            icon: Icon(switch (primary.action) {
              EpisodePrimaryAction.continueWatching => Icons.play_arrow_rounded,
              EpisodePrimaryAction.start => Icons.play_arrow_rounded,
              EpisodePrimaryAction.watchAgain => Icons.replay_rounded,
            }),
            label: Text(primary.label, overflow: TextOverflow.ellipsis),
          ),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _buildFilterMenu(context, controller),
            TextButton.icon(
              key: const Key('episode-sort-toggle'),
              onPressed: controller.toggleSort,
              icon: const Icon(Icons.swap_vert_rounded, size: 18),
              label: Text(
                controller.descending ? 'Sort: N → 1' : 'Sort: 1 → N',
              ),
            ),
            Text(
              '$visibleCount ${visibleCount == 1 ? 'episode' : 'episodes'}',
              key: const Key('episode-visible-count'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterMenu(
    BuildContext context,
    EpisodeListController controller,
  ) {
    final theme = Theme.of(context);
    return PopupMenuButton<EpisodeFilter>(
      key: const Key('episode-filter-menu'),
      tooltip: 'Filter episodes',
      onSelected: controller.setFilter,
      itemBuilder: (context) => [
        for (final filter in EpisodeFilter.values)
          CheckedPopupMenuItem<EpisodeFilter>(
            key: Key('episode-filter-${filter.name}'),
            value: filter,
            checked: controller.filter == filter,
            child: Text(episodeFilterLabel(filter)),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.filter_list_rounded, size: 18),
            const SizedBox(width: 4),
            Text(
              'Filter: ${episodeFilterLabel(controller.filter)}',
              style: theme.textTheme.labelLarge,
            ),
            const Icon(Icons.arrow_drop_down_rounded),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
    BuildContext context,
    EpisodeListController controller,
    EpisodeRecord row,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final warning =
        theme.extension<AppWarningColors>() ?? AppWarningColors.light;
    final mutedStyle = theme.textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final selected = controller.isSelected(row.id);
    final selectionActive = controller.selectionActive;
    final missing = row.isMissing;
    final inProgress = !row.isWatched && row.positionMs > 0 && !missing;
    final badge = episodeBadgeLabel(row.episodeNumber);
    final title = episodeBaseName(row.fileName);
    final secondaryParts = <String>[
      if (controller.selectedGroupKey == null)
        controller.groupDisplayName(row.groupKey),
      if (row.fileSize > 0) formatFileSize(row.fileSize),
      if (row.durationMs != null && row.durationMs! > 0)
        formatEpisodeDuration(row.durationMs!),
    ];
    final duration = row.durationMs;
    final progress = duration != null && duration > 0
        ? (row.positionMs / duration).clamp(0.0, 1.0)
        : null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected
            ? colorScheme.primaryContainer.withValues(alpha: 0.55)
            : colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: Key('episode-row-${row.id}'),
          borderRadius: BorderRadius.circular(10),
          onTap: missing ? null : () => _handleRowTap(row),
          onLongPress: missing ? null : () => _enterSelection(row),
          onSecondaryTap: missing ? null : () => _enterSelection(row),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: missing
                    ? warning.warning.withValues(alpha: 0.5)
                    : colorScheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: selectionActive
                      ? Icon(
                          selected
                              ? Icons.check_box_rounded
                              : Icons.check_box_outline_blank_rounded,
                          color: missing
                              ? colorScheme.onSurfaceVariant.withValues(
                                  alpha: 0.4,
                                )
                              : colorScheme.primary,
                          semanticLabel: selected ? 'Selected' : 'Not selected',
                        )
                      : badge == null
                      ? const SizedBox.shrink()
                      : Container(
                          key: Key('episode-badge-${row.id}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: missing
                              ? colorScheme.onSurfaceVariant
                              : (row.isWatched && !selectionActive
                                    ? colorScheme.onSurfaceVariant
                                    : null),
                        ),
                      ),
                      if (missing)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'File missing',
                            key: Key('episode-missing-${row.id}'),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: warning.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      else if (secondaryParts.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            secondaryParts.join(' · '),
                            style: mutedStyle,
                          ),
                        ),
                      if (inProgress)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(2),
                                  child: LinearProgressIndicator(
                                    key: Key('episode-progress-${row.id}'),
                                    value: progress,
                                    minHeight: 3,
                                    backgroundColor:
                                        colorScheme.surfaceContainerHighest,
                                  ),
                                ),
                              ),
                              if (progress != null) ...[
                                const SizedBox(width: 8),
                                Text(
                                  formatEpisodeDuration(row.positionMs),
                                  key: Key('episode-resume-${row.id}'),
                                  style: mutedStyle,
                                ),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: Key('episode-toggle-${row.id}'),
                  tooltip: row.isWatched
                      ? 'Mark as unwatched'
                      : 'Mark as watched',
                  onPressed: missing ? null : () => _toggleWatched(row),
                  icon: Icon(
                    row.isWatched
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: row.isWatched
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
                PopupMenuButton<String>(
                  key: Key('episode-menu-${row.id}'),
                  tooltip: 'Episode actions',
                  onSelected: (value) => _handleRowMenu(row, value),
                  itemBuilder: (context) => [
                    PopupMenuItem<String>(
                      key: Key('episode-menu-external-${row.id}'),
                      value: 'external',
                      enabled: !missing,
                      child: const Text('Open with default player'),
                    ),
                    PopupMenuItem<String>(
                      key: Key('episode-menu-explorer-${row.id}'),
                      value: 'explorer',
                      enabled: !missing,
                      child: const Text('Show file in Explorer'),
                    ),
                    PopupMenuItem<String>(
                      key: Key('episode-menu-reset-${row.id}'),
                      value: 'reset',
                      enabled: row.positionMs > 0,
                      child: const Text('Reset progress'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _handleRowTap(EpisodeRecord row) {
    final controller = widget.controller;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isShiftPressed && !row.isMissing) {
      controller.selectRange(row.id);
      return;
    }
    if (keyboard.isControlPressed && !row.isMissing) {
      if (controller.selectionActive) {
        controller.toggleSelection(row.id);
      } else {
        controller.startSelection(row.id);
      }
      return;
    }
    if (controller.selectionActive) {
      controller.toggleSelection(row.id);
      return;
    }
    if (row.isMissing) {
      return;
    }
    widget.onPlayEpisode(row);
  }

  void _enterSelection(EpisodeRecord row) {
    final controller = widget.controller;
    if (controller.selectionActive) {
      controller.toggleSelection(row.id);
    } else {
      controller.startSelection(row.id);
    }
  }

  Future<void> _toggleWatched(EpisodeRecord row) async {
    final repository = ref.read(episodeRepositoryProvider);
    try {
      final settings = await ref.read(appSettingsProvider.future);
      await repository.setEpisodeWatched(
        animeId: widget.animeId,
        episodeId: row.id,
        watched: !row.isWatched,
        autoUpdateStatus: settings.autoUpdateStatus,
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSnack(_errorMessage(error));
    }
  }

  String _absolutePath(EpisodeRecord row) {
    return p.joinAll([widget.folderPath, ...row.relPath.split('/')]);
  }

  Future<void> _handleRowMenu(EpisodeRecord row, String action) async {
    switch (action) {
      case 'external':
        final ok = await ref
            .read(fileOpenServiceProvider)
            .openWithDefaultPlayer(_absolutePath(row));
        if (!ok && mounted) {
          _showSnack('Could not open the file.');
        }
      case 'explorer':
        final ok = await ref
            .read(fileOpenServiceProvider)
            .showInExplorer(_absolutePath(row));
        if (!ok && mounted) {
          _showSnack('Could not show the file in Explorer.');
        }
      case 'reset':
        await _resetProgress(row);
    }
  }

  Future<void> _resetProgress(EpisodeRecord row) async {
    final repository = ref.read(episodeRepositoryProvider);
    try {
      final result = await repository.resetProgress(
        animeId: widget.animeId,
        episodeIds: [row.id],
      );
      if (!mounted) {
        return;
      }
      if (result.changedCount == 0) {
        _showSnack('No saved progress to reset.');
        return;
      }
      final settings = await ref.read(appSettingsProvider.future);
      if (!mounted) {
        return;
      }
      _showSnack(
        'Progress reset for ${episodeBaseName(row.fileName)}',
        onUndo: () {
          unawaited(
            repository
                .restoreEpisodeStates(
                  animeId: widget.animeId,
                  states: result.previousStates,
                  autoUpdateStatus: settings.autoUpdateStatus,
                )
                .catchError((_) {}),
          );
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSnack(_errorMessage(error));
    }
  }

  String _errorMessage(Object error) {
    if (error is RepositoryException) {
      return error.message;
    }
    return 'Something went wrong. Please try again.';
  }

  void _showSnack(String message, {VoidCallback? onUndo}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        action: onUndo == null
            ? null
            : SnackBarAction(label: 'Undo', onPressed: onUndo),
      ),
    );
  }
}

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart'
    show HardwareKeyboard, KeyDownEvent, KeyRepeatEvent, LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/router/app_router.dart';
import '../../core/services/explorer_service.dart';
import '../../core/services/file_picker_service.dart';
import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_layout.dart';
import '../../core/theme/app_theme_extensions.dart';
import '../../data/db/database.dart'
    show AnimeRecord, Category, EpisodeGroupRecord, EpisodeRecord;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/episode_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/episode_models.dart';
import '../../data/services/folder_status_service.dart';
import '../anime_form/anime_form_data.dart' show validatePosterSelection;
import '../library/library_models.dart';
import '../library/library_providers.dart';
import '../scanning/anime_scan_controller.dart';
import '../settings/app_settings_provider.dart';
import 'episode_list_controller.dart';
import 'episode_providers.dart';
import 'widgets/episode_section.dart';
import '../../shared/widgets/anime_poster_image.dart';
import '../../shared/widgets/delete_anime_dialog.dart';
import '../../shared/widgets/empty_state.dart';

/// Detached / detail view for one anime record.
///
/// Reads live data from [libraryEntriesProvider] and
/// [libraryCategoriesProvider], so edits, re-links, and deletions propagate
/// without manual refreshes. A background scan is requested once per mount and
/// can be repeated with the Re-scan action.
class AnimeDetailPage extends ConsumerStatefulWidget {
  const AnimeDetailPage({super.key, required this.animeId});

  /// Parsed route id, or `null` for an invalid/missing id.
  final int? animeId;

  @override
  ConsumerState<AnimeDetailPage> createState() => _AnimeDetailPageState();
}

class _AnimeDetailPageState extends ConsumerState<AnimeDetailPage> {
  bool _requestedInitialScan = false;
  int _lastScanErrorRevision = 0;
  bool _isTogglingFavorite = false;
  bool _isDeleting = false;
  bool _isSavingSeasonPoster = false;
  EpisodeListController? _episodeController;
  final ScrollController _infoScrollController = ScrollController();
  final ScrollController _episodeScrollController = ScrollController();
  final ScrollController _narrowScrollController = ScrollController();

  static const double _wideInfoPaneWidth = 408;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _infoScrollController.dispose();
    _episodeScrollController.dispose();
    _narrowScrollController.dispose();
    super.dispose();
  }

  /// Esc leaves episode selection mode; Ctrl+A selects all visible episodes.
  bool _handleGlobalKey(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return false;
    }
    final controller = _episodeController;
    if (controller == null || !controller.selectionActive) {
      return false;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      controller.clearSelection();
      return true;
    }
    if (event.logicalKey == LogicalKeyboardKey.keyA &&
        HardwareKeyboard.instance.isControlPressed) {
      controller.selectAll();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Map<int, AnimeScanSnapshot>>(animeScanControllerProvider, (
      previous,
      next,
    ) {
      final animeId = widget.animeId;
      if (animeId == null) {
        return;
      }
      final snapshot = next[animeId];
      if (snapshot == null || snapshot.phase != AnimeScanPhase.failed) {
        return;
      }
      if (snapshot.errorRevision <= _lastScanErrorRevision) {
        return;
      }
      _lastScanErrorRevision = snapshot.errorRevision;
      _showMessage(
        snapshot.errorMessage ??
            'Could not save the scan result. Please try again.',
      );
    });

    final animeId = widget.animeId;
    if (animeId == null) {
      _episodeController = null;
      return _buildNotFound();
    }
    final episodeController = ref.watch(episodeListControllerProvider(animeId));
    _episodeController = episodeController;

    final entriesAsync = ref.watch(libraryEntriesProvider);
    final categoriesAsync = ref.watch(libraryCategoriesProvider);
    final scanSnapshots = ref.watch(animeScanControllerProvider);
    final appSettings = ref.watch(appSettingsProvider).value;
    final checkFolders =
        appSettings?.checkFoldersAtStartup ??
        AppSettingsDefaults.checkFoldersAtStartup;
    final folderState = checkFolders
        ? ref.watch(folderAvailabilityProvider)
        : const FolderAvailabilityState();
    final storagePaths = ref.watch(storagePathsProvider);
    final episodeCounts = ref.watch(episodeCountsProvider).value;

    final entries = entriesAsync.value;
    if (entries == null) {
      if (entriesAsync.hasError) {
        return _buildLoadError(_messageForError(entriesAsync.error!));
      }
      return _buildLoading();
    }

    AnimeLibraryEntry? entry;
    for (final candidate in entries) {
      if (candidate.anime.id == animeId) {
        entry = candidate;
        break;
      }
    }
    if (entry == null) {
      return _buildNotFound();
    }

    final anime = entry.anime;
    final allCategories = categoriesAsync.value ?? const <Category>[];
    final categoryNames = <String>[
      for (final category in allCategories)
        if (entry.categoryIds.contains(category.id)) category.name,
    ];
    final snapshot = scanSnapshots[anime.id];
    final availability =
        folderState.byPath[normalizeFolderStatusPath(anime.folderPath)];
    final mainPosterPath = _resolvePosterFile(anime, storagePaths);
    final seasonGroups =
        ref.watch(episodeGroupsProvider(anime.id)).value ??
        const <EpisodeGroupRecord>[];

    if (!_requestedInitialScan) {
      _requestedInitialScan = true;
      unawaited(_requestInitialScanIfEnabled(anime.id, anime.folderPath));
    }

    final scanPhase = snapshot?.phase;
    final scanning = scanPhase == AnimeScanPhase.scanning;
    final folderMissing =
        availability == FolderAvailability.missing ||
        scanPhase == AnimeScanPhase.missing;

    return ListenableBuilder(
      listenable: episodeController,
      builder: (context, _) {
        final selectedGroupKey = episodeController.selectedGroupKey;
        final editableGroupKey =
            selectedGroupKey != null && selectedGroupKey.isNotEmpty
            ? selectedGroupKey
            : null;
        final seasonPosterPath = _resolveSeasonPosterFile(
          groups: seasonGroups,
          selectedGroupKey: editableGroupKey,
          storagePaths: storagePaths,
        );
        return Scaffold(
          appBar: episodeController.selectionActive
              ? _buildSelectionAppBar(episodeController)
              : _buildDetailAppBar(anime),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final infoPanel = _buildInfoPanel(
                context,
                anime: anime,
                posterPath: seasonPosterPath ?? mainPosterPath,
                onEditSeasonPoster: editableGroupKey == null
                    ? null
                    : () => unawaited(
                        _chooseSeasonPoster(anime, editableGroupKey),
                      ),
                isSavingSeasonPoster: _isSavingSeasonPoster,
                categoryNames: categoryNames,
                snapshot: snapshot,
                availability: availability,
                scanning: scanning,
                folderMissing: folderMissing,
                episodeCounts: episodeCounts?[anime.id],
              );
              final episodeSection = EpisodeSection(
                animeId: anime.id,
                folderPath: anime.folderPath,
                controller: episodeController,
                onPlayEpisode: _playEpisode,
              );
              final bottomSpacer = SliverToBoxAdapter(
                child: SizedBox(
                  height: episodeController.selectionActive ? 96 : 32,
                ),
              );
              final isWide = constraints.maxWidth >= AppLayout.wideBreakpoint;
              if (isWide) {
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppLayout.maxDetailWidth,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: _wideInfoPaneWidth,
                          child: Scrollbar(
                            controller: _infoScrollController,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              key: const Key('detail-info-pane'),
                              controller: _infoScrollController,
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                24,
                                16,
                                32,
                              ),
                              child: infoPanel,
                            ),
                          ),
                        ),
                        const VerticalDivider(width: 1),
                        Expanded(
                          child: Scrollbar(
                            controller: _episodeScrollController,
                            thumbVisibility: true,
                            child: CustomScrollView(
                              key: const Key('detail-episodes-pane'),
                              controller: _episodeScrollController,
                              slivers: [episodeSection, bottomSpacer],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }
              return Scrollbar(
                controller: _narrowScrollController,
                thumbVisibility: true,
                child: CustomScrollView(
                  key: const Key('detail-narrow-scroll'),
                  controller: _narrowScrollController,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
                      sliver: SliverToBoxAdapter(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxWidth: AppLayout.maxDetailWidth,
                            ),
                            child: infoPanel,
                          ),
                        ),
                      ),
                    ),
                    episodeSection,
                    bottomSpacer,
                  ],
                ),
              );
            },
          ),
          bottomNavigationBar: _buildSelectionActionBar(episodeController),
        );
      },
    );
  }

  PreferredSizeWidget _buildDetailAppBar(AnimeRecord anime) {
    return AppBar(
      leading: BackButton(
        key: const Key('detail-back-button'),
        onPressed: _goBack,
      ),
      title: Text(anime.title, overflow: TextOverflow.ellipsis),
      actions: [
        IconButton(
          key: const Key('detail-edit-button'),
          tooltip: 'Edit anime',
          onPressed: _isDeleting ? null : () => _openEdit(anime.id),
          icon: const Icon(Icons.edit_outlined),
        ),
        PopupMenuButton<String>(
          key: const Key('detail-menu'),
          tooltip: 'More actions',
          enabled: !_isDeleting,
          onSelected: (value) {
            if (value == 'delete') {
              unawaited(_confirmDelete(anime));
            }
          },
          itemBuilder: (context) => const [
            PopupMenuItem<String>(
              key: Key('detail-delete-button'),
              value: 'delete',
              child: Text('Delete anime'),
            ),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget _buildSelectionAppBar(EpisodeListController controller) {
    final hasSelectable = controller.selectableVisibleIds.isNotEmpty;
    return AppBar(
      leading: IconButton(
        key: const Key('episode-selection-close'),
        tooltip: 'Exit selection',
        icon: const Icon(Icons.close_rounded),
        onPressed: controller.clearSelection,
      ),
      title: Text(
        '${controller.selectedCount} selected',
        key: const Key('episode-selection-count'),
      ),
      actions: [
        TextButton(
          key: const Key('episode-select-all'),
          onPressed: hasSelectable ? controller.selectAll : null,
          child: const Text('Select all'),
        ),
        TextButton(
          key: const Key('episode-invert-selection'),
          onPressed: hasSelectable ? controller.invertSelection : null,
          child: const Text('Invert'),
        ),
        const SizedBox(width: 8),
      ],
    );
  }

  Widget _buildSelectionActionBar(EpisodeListController controller) {
    if (!controller.selectionActive) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    return Material(
      elevation: 8,
      color: theme.colorScheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const Key('episode-mark-watched'),
                onPressed: () => unawaited(_bulkSetWatched(controller, true)),
                icon: const Icon(Icons.check_rounded),
                label: const Text('Mark watched'),
              ),
              OutlinedButton.icon(
                key: const Key('episode-mark-unwatched'),
                onPressed: () => unawaited(_bulkSetWatched(controller, false)),
                icon: const Icon(Icons.radio_button_unchecked_rounded),
                label: const Text('Mark unwatched'),
              ),
              PopupMenuButton<String>(
                key: const Key('episode-selection-more'),
                tooltip: 'More actions',
                onSelected: (value) {
                  if (value == 'previous') {
                    unawaited(_markPreviousWatched(controller));
                  } else if (value == 'reset') {
                    unawaited(_resetSelectedProgress(controller));
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    key: const Key('episode-mark-previous'),
                    value: 'previous',
                    enabled: controller.selectedCount == 1,
                    child: const Text('Mark previous as watched'),
                  ),
                  const PopupMenuItem<String>(
                    key: Key('episode-reset-selected-progress'),
                    value: 'reset',
                    child: Text('Reset progress'),
                  ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: const [
                      Icon(Icons.more_vert_rounded),
                      SizedBox(width: 4),
                      Text('More'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _playEpisode(EpisodeRecord episode) {
    if (episode.isMissing) {
      return;
    }
    unawaited(context.push<void>(AppRoutes.player(episode.id)));
  }

  Future<void> _bulkSetWatched(
    EpisodeListController controller,
    bool watched,
  ) async {
    final animeId = widget.animeId;
    final ids = controller.selectedIds.toList();
    if (animeId == null || ids.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(episodeRepositoryProvider);
    try {
      final settings = await ref.read(appSettingsProvider.future);
      final result = await repository.bulkSetWatched(
        animeId: animeId,
        episodeIds: ids,
        watched: watched,
        autoUpdateStatus: settings.autoUpdateStatus,
      );
      controller.clearSelection();
      if (!mounted) {
        return;
      }
      if (result.changedCount == 0) {
        _showMessengerMessage(messenger, 'No episodes were changed.');
        return;
      }
      final message =
          '${_episodeCountLabel(result.changedCount)} marked as '
          '${watched ? 'watched' : 'unwatched'}';
      _showMessengerWithUndo(messenger, message, () {
        unawaited(
          _undoBulkChange(
            messenger,
            repository,
            animeId,
            result.previousStates,
            settings.autoUpdateStatus,
          ),
        );
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessengerMessage(messenger, _bulkErrorMessage(error));
    }
  }

  Future<void> _markPreviousWatched(EpisodeListController controller) async {
    final animeId = widget.animeId;
    final ids = controller.selectedIds;
    if (animeId == null || ids.length != 1) {
      return;
    }
    final episodeId = ids.single;
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(episodeRepositoryProvider);
    try {
      final settings = await ref.read(appSettingsProvider.future);
      final result = await repository.markPreviousWatched(
        animeId: animeId,
        episodeId: episodeId,
        autoUpdateStatus: settings.autoUpdateStatus,
      );
      controller.clearSelection();
      if (!mounted) {
        return;
      }
      if (result.changedCount == 0) {
        _showMessengerMessage(messenger, 'No earlier episodes to mark.');
        return;
      }
      _showMessengerWithUndo(
        messenger,
        '${_episodeCountLabel(result.changedCount)} marked as watched',
        () {
          unawaited(
            _undoBulkChange(
              messenger,
              repository,
              animeId,
              result.previousStates,
              settings.autoUpdateStatus,
            ),
          );
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessengerMessage(messenger, _bulkErrorMessage(error));
    }
  }

  Future<void> _resetSelectedProgress(EpisodeListController controller) async {
    final animeId = widget.animeId;
    final ids = controller.selectedIds.toList();
    if (animeId == null || ids.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(episodeRepositoryProvider);
    try {
      final settings = await ref.read(appSettingsProvider.future);
      final result = await repository.resetProgress(
        animeId: animeId,
        episodeIds: ids,
      );
      controller.clearSelection();
      if (!mounted) {
        return;
      }
      if (result.changedCount == 0) {
        _showMessengerMessage(messenger, 'No saved progress to reset.');
        return;
      }
      _showMessengerWithUndo(
        messenger,
        'Progress reset for ${_episodeCountLabel(result.changedCount)}',
        () {
          unawaited(
            _undoBulkChange(
              messenger,
              repository,
              animeId,
              result.previousStates,
              settings.autoUpdateStatus,
            ),
          );
        },
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showMessengerMessage(messenger, _bulkErrorMessage(error));
    }
  }

  Future<void> _undoBulkChange(
    ScaffoldMessengerState messenger,
    EpisodeRepository repository,
    int animeId,
    List<EpisodeProgressSnapshot> states,
    bool autoUpdateStatus,
  ) async {
    try {
      await repository.restoreEpisodeStates(
        animeId: animeId,
        states: states,
        autoUpdateStatus: autoUpdateStatus,
      );
      if (mounted) {
        _showMessengerMessage(messenger, 'Changes undone.');
      }
    } catch (_) {
      if (mounted) {
        _showMessengerMessage(
          messenger,
          'Could not undo the change. Please try again.',
        );
      }
    }
  }

  String _episodeCountLabel(int count) {
    return count == 1 ? '1 episode' : '$count episodes';
  }

  String _bulkErrorMessage(Object error) {
    if (error is RepositoryException) {
      return error.message;
    }
    return 'Could not update episodes. Please try again.';
  }

  void _showMessengerWithUndo(
    ScaffoldMessengerState messenger,
    String message,
    VoidCallback onUndo,
  ) {
    if (!messenger.mounted) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(label: 'Undo', onPressed: onUndo),
        ),
      );
  }

  Widget _buildInfoPanel(
    BuildContext context, {
    required AnimeRecord anime,
    required String? posterPath,
    required VoidCallback? onEditSeasonPoster,
    required bool isSavingSeasonPoster,
    required List<String> categoryNames,
    required AnimeScanSnapshot? snapshot,
    required FolderAvailability? availability,
    required bool scanning,
    required bool folderMissing,
    EpisodeCounts? episodeCounts,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final description = anime.description?.trim();
    final hasDescription = description != null && description.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final stackedPoster = constraints.maxWidth < 320;
            final poster = _DetailPoster(
              anime: anime,
              posterPath: posterPath,
              width: stackedPoster ? 200 : 180,
              onEditSeasonPoster: onEditSeasonPoster,
              isSavingSeasonPoster: isSavingSeasonPoster,
            );
            final metadata = _buildMetadata(
              context,
              anime: anime,
              categoryNames: categoryNames,
              episodeCounts: episodeCounts,
            );
            if (stackedPoster) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: poster),
                  const SizedBox(height: 16),
                  metadata,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                poster,
                const SizedBox(width: 16),
                Expanded(child: metadata),
              ],
            );
          },
        ),
        const SizedBox(height: 20),
        Text(
          'Description',
          style: theme.textTheme.labelLarge?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        if (hasDescription)
          Text(
            description,
            key: const Key('detail-description'),
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
          )
        else
          Text(
            'No description',
            key: const Key('detail-no-description'),
            style: mutedStyle,
          ),
        const SizedBox(height: 20),
        _buildFolderCard(
          context,
          anime,
          snapshot: snapshot,
          availability: availability,
          scanning: scanning,
          folderMissing: folderMissing,
        ),
      ],
    );
  }

  Widget _buildMetadata(
    BuildContext context, {
    required AnimeRecord anime,
    required List<String> categoryNames,
    required EpisodeCounts? episodeCounts,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final labelStyle = theme.textTheme.labelMedium?.copyWith(
      fontWeight: FontWeight.w600,
    );
    final progressFraction = _episodeProgressFraction(anime, episodeCounts);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          anime.title,
          key: const Key('detail-title'),
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _InfoPill(
              child: Text(
                watchStatusLabel(anime.watchStatus),
                key: const Key('detail-watch-status'),
                style: labelStyle,
              ),
            ),
            _InfoPill(
              padding: const EdgeInsets.only(left: 2, right: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: const Key('detail-favourite-toggle'),
                    tooltip: anime.isFavorite
                        ? 'Remove from favourites'
                        : 'Add to favourites',
                    onPressed: _isTogglingFavorite || _isDeleting
                        ? null
                        : () => _toggleFavorite(anime),
                    icon: Icon(
                      anime.isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 18,
                      color: anime.isFavorite
                          ? colorScheme.primary
                          : colorScheme.onSurfaceVariant,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      anime.isFavorite ? 'Favourite' : 'Not favourite',
                      key: const Key('detail-favourite-status'),
                      style: labelStyle,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          _episodeProgressLabel(anime, episodeCounts),
          key: const Key('detail-episode-progress'),
          style: theme.textTheme.titleSmall,
        ),
        if (progressFraction != null) ...[
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              key: const Key('detail-episode-progress-bar'),
              value: progressFraction,
              minHeight: 5,
              backgroundColor: colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (categoryNames.isEmpty)
          Text(
            'No categories',
            key: const Key('detail-no-categories'),
            style: mutedStyle,
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final name in categoryNames)
                Chip(
                  key: ValueKey('detail-category-$name'),
                  label: Text(name),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
            ],
          ),
      ],
    );
  }

  Widget _buildFolderCard(
    BuildContext context,
    AnimeRecord anime, {
    required AnimeScanSnapshot? snapshot,
    required FolderAvailability? availability,
    required bool scanning,
    required bool folderMissing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.folder_outlined,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text('Folder', style: theme.textTheme.titleSmall),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            anime.folderPath,
            key: const Key('detail-folder-path'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          _buildFolderActions(
            anime,
            scanning: scanning,
            folderMissing: folderMissing,
          ),
          const SizedBox(height: 14),
          _buildVideoStatus(
            context,
            anime,
            snapshot,
            availability,
            folderMissing: folderMissing,
          ),
        ],
      ),
    );
  }

  Widget _buildFolderActions(
    AnimeRecord anime, {
    required bool scanning,
    required bool folderMissing,
  }) {
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: [
        Tooltip(
          message: folderMissing
              ? "The folder can't be found. Re-link it first."
              : 'Open the folder in Windows Explorer',
          child: OutlinedButton.icon(
            key: const Key('open-in-explorer-button'),
            onPressed: folderMissing ? null : () => _openInExplorer(anime),
            icon: const Icon(Icons.folder_open_outlined),
            label: const Text('Open in Explorer'),
          ),
        ),
        Tooltip(
          message: 'Re-scan folder',
          child: OutlinedButton.icon(
            key: const Key('rescan-button'),
            onPressed: scanning ? null : () => _rescan(anime),
            icon: scanning
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
            label: const Text('Re-scan'),
          ),
        ),
      ],
    );
  }

  Widget _buildVideoStatus(
    BuildContext context,
    AnimeRecord anime,
    AnimeScanSnapshot? snapshot,
    FolderAvailability? availability, {
    required bool folderMissing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final scanPhase = snapshot?.phase;

    if (folderMissing) {
      return _MissingFolderBanner(onRelink: () => _relinkFolder(anime));
    }

    final children = <Widget>[];
    if (scanPhase == AnimeScanPhase.scanning) {
      children.add(
        Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                key: Key('detail-scan-progress'),
                strokeWidth: 2,
              ),
            ),
            const SizedBox(width: 10),
            const Expanded(child: Text('Scanning folder…')),
          ],
        ),
      );
      if (anime.videoCount != null) {
        children.add(const SizedBox(height: 6));
        children.add(
          Text(
            'Last scanned: ${_episodesLabel(anime.videoCount!)}',
            key: const Key('detail-last-known-count'),
            style: mutedStyle,
          ),
        );
      }
    } else if (scanPhase == AnimeScanPhase.unknown ||
        (scanPhase == null &&
            availability == FolderAvailability.unknown &&
            anime.videoCount == null)) {
      children.add(_buildUnknownNotice(context, anime));
    } else if (anime.videoCount == null) {
      children.add(
        Text(
          'Not scanned yet',
          key: const Key('detail-not-scanned'),
          style: mutedStyle,
        ),
      );
    } else if (anime.videoCount == 0) {
      children.add(
        Text(
          'No episodes',
          key: const Key('detail-no-episodes'),
          style: theme.textTheme.titleMedium?.copyWith(
            color: colorScheme.error,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      children.add(const SizedBox(height: 4));
      children.add(
        Text(
          'No video files were found in this folder or its subfolders.',
          key: const Key('detail-no-episodes-caption'),
          style: mutedStyle,
        ),
      );
    } else {
      children.add(
        Text(
          _episodesLabel(anime.videoCount!),
          key: const Key('detail-episode-count'),
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      if (snapshot?.incomplete ?? false) {
        children.add(const SizedBox(height: 4));
        children.add(
          Text(
            "Some subfolders couldn't be read.",
            key: const Key('detail-incomplete-note'),
            style: mutedStyle,
          ),
        );
      }
    }

    if (anime.lastScannedAt != null) {
      children.add(const SizedBox(height: 8));
      children.add(
        Text(
          'Last scanned: ${_formatLocalTimestamp(anime.lastScannedAt!)}',
          key: const Key('detail-last-scanned'),
          style: mutedStyle,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  Widget _buildUnknownNotice(BuildContext context, AnimeRecord anime) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final warningColors = _warningColors(theme);
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );

    return Container(
      key: const Key('detail-scan-unknown'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warningColors.warningContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.help_outline_rounded,
                color: warningColors.onWarningContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "Couldn't check this folder right now.",
                  style: TextStyle(color: warningColors.onWarningContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            anime.videoCount != null
                ? 'Last scanned: ${_episodesLabel(anime.videoCount!)}'
                : 'Not scanned yet',
            key: const Key('detail-unknown-cached-count'),
            style: mutedStyle,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('relink-folder-button'),
              onPressed: () => _relinkFolder(anime),
              child: const Text('Re-link folder'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoading() {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('detail-back-button'),
          onPressed: _goBack,
        ),
        title: const Text('Anime details'),
      ),
      body: const Center(
        child: CircularProgressIndicator(key: Key('detail-loading')),
      ),
    );
  }

  Widget _buildNotFound() {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('detail-back-button'),
          onPressed: _goBack,
        ),
        title: const Text('Anime details'),
      ),
      body: EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Anime not found',
        message: 'This anime may have been removed from your library.',
        action: FilledButton(
          key: const Key('detail-back-to-library'),
          onPressed: _goBack,
          child: const Text('Back to Anime'),
        ),
      ),
    );
  }

  Widget _buildLoadError(String message) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('detail-back-button'),
          onPressed: _goBack,
        ),
        title: const Text('Anime details'),
      ),
      body: EmptyState(
        icon: Icons.error_outline,
        title: "Couldn't load this anime.",
        message: message,
        action: FilledButton(
          key: const Key('detail-retry-button'),
          onPressed: () {
            ref.invalidate(libraryEntriesProvider);
            ref.invalidate(libraryCategoriesProvider);
          },
          child: const Text('Try again'),
        ),
      ),
    );
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.anime);
    }
  }

  Future<void> _openInExplorer(AnimeRecord anime) async {
    OpenFolderResult result;
    try {
      result = await ref
          .read(explorerServiceProvider)
          .openFolder(anime.folderPath);
    } catch (_) {
      result = OpenFolderResult.failed;
    }
    if (!mounted) {
      return;
    }
    switch (result) {
      case OpenFolderResult.opened:
        return;
      case OpenFolderResult.missing:
        _showMessage(
          "This folder can't be found. The drive may be disconnected or the "
          'folder moved.',
        );
      case OpenFolderResult.unavailable:
        _showMessage(
          "This folder isn't available right now. The drive may be "
          'disconnected.',
        );
      case OpenFolderResult.invalidPath:
        _showMessage('The folder path is not valid.');
      case OpenFolderResult.failed:
        _showMessage("Couldn't open Windows Explorer. Please try again.");
    }
  }

  void _rescan(AnimeRecord anime) {
    unawaited(
      ref
          .read(animeScanControllerProvider.notifier)
          .requestScan(animeId: anime.id, folderPath: anime.folderPath),
    );
  }

  /// Requests the automatic scan when "Scan episodes when opening an anime"
  /// is enabled. The Re-scan button always works regardless of this setting.
  Future<void> _requestInitialScanIfEnabled(
    int animeId,
    String folderPath,
  ) async {
    bool scanOnOpen;
    try {
      final settings = await ref.read(appSettingsProvider.future);
      scanOnOpen = settings.scanOnOpen;
    } catch (_) {
      scanOnOpen = AppSettingsDefaults.scanOnOpen;
    }
    if (!mounted || !scanOnOpen) {
      return;
    }
    await ref
        .read(animeScanControllerProvider.notifier)
        .requestScan(animeId: animeId, folderPath: folderPath);
  }

  Future<void> _toggleFavorite(AnimeRecord anime) async {
    if (_isTogglingFavorite) {
      return;
    }
    setState(() {
      _isTogglingFavorite = true;
    });
    try {
      await ref
          .read(animeManagementServiceProvider)
          .setFavorite(animeId: anime.id, isFavorite: !anime.isFavorite);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not update favourite. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isTogglingFavorite = false;
        });
      }
    }
  }

  Future<void> _openEdit(int animeId) async {
    final saved = await context.push<bool>(AppRoutes.animeEdit(animeId));
    if (saved == true && mounted) {
      _showMessage('Anime updated.');
    }
  }

  Future<void> _chooseSeasonPoster(AnimeRecord anime, String groupKey) async {
    if (_isSavingSeasonPoster) {
      return;
    }
    String? selected;
    try {
      selected = await ref
          .read(animeFilePickerProvider)
          .pickImageFile(
            title: 'Select season poster image',
            initialDirectory: _initialDirectoryFor(anime.folderPath),
          );
    } catch (_) {
      if (mounted) {
        _showMessage('Could not open the image picker. Please try again.');
      }
      return;
    }
    if (selected == null || !mounted) {
      return;
    }
    final validationError = validatePosterSelection(selected);
    if (validationError != null) {
      _showMessage(validationError);
      return;
    }
    setState(() {
      _isSavingSeasonPoster = true;
    });
    try {
      await ref
          .read(animeManagementServiceProvider)
          .setSeasonPoster(
            animeId: anime.id,
            groupKey: groupKey,
            sourcePath: selected,
          );
      if (mounted) {
        _showMessage('Season poster updated.');
      }
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not save the season poster. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSavingSeasonPoster = false;
        });
      }
    }
  }

  Future<void> _confirmDelete(AnimeRecord anime) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteAnimeDialog(context, anime);
    if (!confirmed || !mounted) {
      return;
    }
    setState(() {
      _isDeleting = true;
    });
    try {
      await ref.read(animeManagementServiceProvider).deleteAnime(anime.id);
      if (!mounted) {
        return;
      }
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(AppRoutes.anime);
      }
      _showMessengerMessage(messenger, 'Anime removed from library.');
    } on RepositoryException catch (error) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
        });
        _showMessage('Could not delete the anime. Please try again.');
      }
    }
  }

  Future<void> _relinkFolder(AnimeRecord anime) async {
    String? selected;
    try {
      selected = await ref
          .read(animeFilePickerProvider)
          .pickDirectory(
            title: 'Select replacement folder',
            initialDirectory: _initialDirectoryFor(anime.folderPath),
          );
    } catch (_) {
      if (mounted) {
        _showMessage("Couldn't open the folder picker. Please try again.");
      }
      return;
    }
    if (selected == null || !mounted) {
      return;
    }
    final trimmed = selected.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final normalized = p.isAbsolute(trimmed) ? p.normalize(trimmed) : trimmed;

    try {
      final service = ref.read(animeManagementServiceProvider);
      final duplicate = await service.findDuplicateFolder(
        normalized,
        excludingAnimeId: anime.id,
      );
      if (!mounted) {
        return;
      }
      if (duplicate != null) {
        final confirmed = await _confirmDuplicateRelink(duplicate.title);
        if (confirmed != true || !mounted) {
          return;
        }
      }
      final saved = await service.relinkFolder(
        animeId: anime.id,
        newFolderPath: normalized,
      );
      if (!mounted) {
        return;
      }
      _showMessage('Folder re-linked.');
      unawaited(
        ref
            .read(animeScanControllerProvider.notifier)
            .requestScan(animeId: saved.id, folderPath: saved.folderPath),
      );
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not re-link the folder. Please try again.');
      }
    }
  }

  Future<bool?> _confirmDuplicateRelink(String title) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Folder already linked'),
        content: Text(
          'This folder is already linked to "$title". Link it anyway?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm-relink-duplicate-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Link folder'),
          ),
        ],
      ),
    );
  }

  String? _initialDirectoryFor(String folderPath) {
    try {
      var current = p.dirname(folderPath);
      for (var depth = 0; depth < 6; depth++) {
        if (current.isEmpty) {
          return null;
        }
        if (Directory(current).existsSync()) {
          return current;
        }
        final parent = p.dirname(current);
        if (parent == current) {
          return null;
        }
        current = parent;
      }
    } catch (_) {
      // Fall through to the default picker location.
    }
    return null;
  }

  String? _resolvePosterFile(AnimeRecord anime, StoragePaths storagePaths) {
    final stored = anime.thumbnailPath;
    if (stored == null) {
      return null;
    }
    try {
      return storagePaths.thumbnailFilePath(stored);
    } catch (_) {
      return null;
    }
  }

  /// Absolute file of the selected subfolder group's season poster.
  ///
  /// Returns `null` for All, Main, a season without a poster, or a poster file
  /// that no longer exists on disk, so the caller falls back to the main poster.
  String? _resolveSeasonPosterFile({
    required List<EpisodeGroupRecord> groups,
    required String? selectedGroupKey,
    required StoragePaths storagePaths,
  }) {
    if (selectedGroupKey == null || selectedGroupKey.isEmpty) {
      return null;
    }
    for (final group in groups) {
      if (group.groupKey != selectedGroupKey) {
        continue;
      }
      final stored = group.thumbnailPath;
      if (stored == null) {
        return null;
      }
      try {
        final absolute = storagePaths.thumbnailFilePath(stored);
        if (!File(absolute).existsSync()) {
          return null;
        }
        return absolute;
      } catch (_) {
        return null;
      }
    }
    return null;
  }

  double? _episodeProgressFraction(AnimeRecord anime, EpisodeCounts? counts) {
    if (counts != null && counts.hasEpisodes && counts.total > 0) {
      return (counts.watched / counts.total).clamp(0.0, 1.0).toDouble();
    }
    final current = anime.episodeCurrent;
    final total = anime.episodeTotal;
    if (current != null && total != null && total > 0) {
      return (current / total).clamp(0.0, 1.0).toDouble();
    }
    return null;
  }

  String _episodeProgressLabel(AnimeRecord anime, EpisodeCounts? counts) {
    // Live episode rows win over the legacy counters so the header follows
    // playback and bulk marking without a manual refresh.
    if (counts != null && counts.hasEpisodes) {
      return '${counts.watched} of ${counts.total} watched';
    }
    final current = anime.episodeCurrent;
    final total = anime.episodeTotal;
    if (current != null && total != null) {
      return 'Episode $current of $total';
    }
    if (current != null) {
      return 'Episode $current';
    }
    if (total != null) {
      return 'Total: $total episodes';
    }
    return 'Not tracked yet';
  }

  String _episodesLabel(int count) {
    return count == 1 ? '1 episode' : '$count episodes';
  }

  String _formatLocalTimestamp(DateTime storedUtc) {
    final local = storedUtc.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    final year = local.year.toString().padLeft(4, '0');
    return '$year-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  AppWarningColors _warningColors(ThemeData theme) {
    return theme.extension<AppWarningColors>() ??
        (theme.brightness == Brightness.dark
            ? AppWarningColors.dark
            : AppWarningColors.light);
  }

  String _messageForError(Object error) {
    var rootError = error;
    while (rootError is ProviderException) {
      rootError = rootError.exception;
    }
    if (rootError is RepositoryException) {
      return rootError.message;
    }
    return 'Could not load this anime. Please try again.';
  }

  void _showMessage(String message) {
    _showMessengerMessage(ScaffoldMessenger.of(context), message);
  }

  void _showMessengerMessage(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DetailPoster extends StatelessWidget {
  const _DetailPoster({
    required this.anime,
    required this.posterPath,
    required this.width,
    this.onEditSeasonPoster,
    this.isSavingSeasonPoster = false,
  });

  final AnimeRecord anime;
  final String? posterPath;
  final double width;
  final VoidCallback? onEditSeasonPoster;
  final bool isSavingSeasonPoster;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ClipRRect(
              key: const Key('detail-poster'),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: [...previousChildren, ?currentChild],
                ),
                child: AnimePosterImage(
                  key: ValueKey<String>(posterPath ?? 'placeholder'),
                  anime: anime,
                  posterPath: posterPath,
                  cacheWidth: 600,
                ),
              ),
            ),
            if (onEditSeasonPoster != null)
              Positioned(
                top: 8,
                right: 8,
                child: _SeasonPosterEditButton(
                  onPressed: isSavingSeasonPoster ? null : onEditSeasonPoster,
                  isSaving: isSavingSeasonPoster,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _SeasonPosterEditButton extends StatelessWidget {
  const _SeasonPosterEditButton({
    required this.onPressed,
    required this.isSaving,
  });

  final VoidCallback? onPressed;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      child: IconButton(
        key: const Key('detail-season-poster-edit'),
        tooltip: 'Change season poster',
        onPressed: onPressed,
        constraints: const BoxConstraints.tightFor(width: 34, height: 34),
        padding: EdgeInsets.zero,
        iconSize: 18,
        icon: isSaving
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.photo_camera_outlined),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: child,
    );
  }
}

class _MissingFolderBanner extends StatelessWidget {
  const _MissingFolderBanner({required this.onRelink});

  final VoidCallback onRelink;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final warningColors =
        theme.extension<AppWarningColors>() ??
        (theme.brightness == Brightness.dark
            ? AppWarningColors.dark
            : AppWarningColors.light);

    return Container(
      key: const Key('detail-missing-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warningColors.warningContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: warningColors.onWarningContainer,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  "This folder can't be found. The drive may be disconnected "
                  'or the folder moved.',
                  key: const Key('detail-missing-message'),
                  style: TextStyle(color: warningColors.onWarningContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.tonalIcon(
              key: const Key('relink-folder-button'),
              onPressed: onRelink,
              icon: const Icon(Icons.drive_file_move_outline),
              label: const Text('Re-link folder'),
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_layout.dart';
import '../../data/db/database.dart' show HomeTab;
import '../../data/repositories/home_collection_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/folder_status_service.dart';
import '../../data/services/home_collection_service.dart';
import '../../shared/selection/anime_selection.dart';
import '../../shared/widgets/anime_poster_card.dart';
import '../../shared/widgets/anime_poster_image.dart';
import '../../shared/widgets/bulk_delete_dialog.dart';
import '../../shared/widgets/empty_state.dart';
import '../anime_detail/episode_providers.dart';
import '../library/library_providers.dart';
import '../library/widgets/library_loading_grid.dart';
import '../settings/app_settings_provider.dart';
import 'home_providers.dart';
import 'widgets/collection_dialogs.dart';
import 'widgets/continue_watching_row.dart';
import 'widgets/home_collection_filter_dialog.dart';
import 'widgets/home_collection_tabs.dart';
import 'widgets/home_collection_toolbar.dart';
import 'widgets/home_selection_bar.dart';

/// Home page with Continue Watching above horizontal anime collections.
///
/// The Default collection (renamable, undeletable) mirrors favourites; custom
/// collections are user-managed. Search, sorting, filtering, bulk selection,
/// and bulk actions work on every collection, scoped to the active
/// collection's visible entries.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  late final TextEditingController _searchController;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(homeCollectionFilterControllerProvider).query,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _enterSelectionMode() {
    ref.read(homeSelectionProvider.notifier).enterSelection();
  }

  void _handleLongPress(int animeId) {
    final controller = ref.read(homeSelectionProvider.notifier);
    if (ref.read(homeSelectionProvider).selectionMode) {
      controller.toggleSelected(animeId);
    } else {
      controller.startSelectionWith(animeId);
    }
  }

  void _toggleSelected(int animeId) {
    ref.read(homeSelectionProvider.notifier).toggleSelected(animeId);
  }

  void _exitSelectionMode() {
    ref.read(homeSelectionProvider.notifier).exitSelection();
  }

  void _selectCollection(int collectionId) {
    ref.read(homeSelectionProvider.notifier).exitSelection();
    ref.read(selectedHomeCollectionProvider.notifier).select(collectionId);
  }

  void _openFilters() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => const HomeCollectionFilterDialog(
        key: Key('home-collection-filter-dialog'),
      ),
    );
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    ref.read(homeCollectionFilterControllerProvider.notifier).clearAll();
  }

  @override
  Widget build(BuildContext context) {
    final collectionsAsync = ref.watch(homeCollectionsProvider);
    final membershipsAsync = ref.watch(homeMembershipsProvider);
    final entriesAsync = ref.watch(libraryEntriesProvider);
    final collections = collectionsAsync.value;
    final memberships = membershipsAsync.value;
    final libraryEntries = entriesAsync.value;
    final selectedId = ref.watch(selectedHomeCollectionProvider);
    final homeView = ref.watch(homeCollectionViewProvider);
    final homeFilters = ref.watch(homeCollectionFilterControllerProvider);
    final selection = ref.watch(homeSelectionProvider);
    final storagePaths = ref.watch(storagePathsProvider);
    final appSettings = ref.watch(appSettingsProvider).value;
    final checkFolders =
        appSettings?.checkFoldersAtStartup ??
        AppSettingsDefaults.checkFoldersAtStartup;
    final folderState = checkFolders
        ? ref.watch(folderAvailabilityProvider)
        : const FolderAvailabilityState();
    final episodeCounts = ref.watch(episodeCountsProvider).value;

    ref.listen<HomeCollectionView?>(homeCollectionViewProvider, (
      previous,
      next,
    ) {
      if (next == null) {
        return;
      }
      ref.read(homeSelectionProvider.notifier).retainVisible(next.visibleIds);
    });

    final slivers = <Widget>[
      const SliverToBoxAdapter(child: ContinueWatchingRow()),
    ];

    if (collections == null) {
      slivers.add(
        SliverToBoxAdapter(
          child: collectionsAsync.hasError
              ? _HomeLoadError(
                  message: _messageForError(collectionsAsync.error!),
                  onRetry: _retryCollections,
                )
              : const _HomeLoading(),
        ),
      );
    } else if (collections.isEmpty) {
      // Defensive: bootstrap and migrations always seed the Default collection.
      slivers.add(
        SliverFillRemaining(
          hasScrollBody: false,
          child: _HomeLoadError(
            message: 'Could not load your Home collections. Please try again.',
            onRetry: _retryCollections,
          ),
        ),
      );
    } else {
      final defaultCollection = collections.firstWhere(
        (collection) => collection.isDefault,
        orElse: () => collections.first,
      );
      final selectedCollection = collections.firstWhere(
        (collection) => collection.id == selectedId,
        orElse: () => defaultCollection,
      );

      slivers.add(
        SliverToBoxAdapter(
          child: HomeCollectionTabs(
            collections: collections,
            selectedCollection: selectedCollection,
            isSelecting: selection.selectionMode,
            onSelect: (collection) => _selectCollection(collection.id),
            onNewCollection: _createCollection,
            onRename: _renameCollection,
            onDelete: (collection) =>
                _deleteCollection(collection, defaultCollection),
            onMoveLeft: () =>
                _moveCollection(selectedCollection, moveLeft: true),
            onMoveRight: () =>
                _moveCollection(selectedCollection, moveLeft: false),
            onStartSelection: _enterSelectionMode,
          ),
        ),
      );

      if (memberships == null || libraryEntries == null) {
        final error = membershipsAsync.error ?? entriesAsync.error;
        if (error != null) {
          slivers.add(
            SliverFillRemaining(
              hasScrollBody: false,
              child: _HomeLoadError(
                message: _messageForError(error),
                onRetry: _retryContent,
              ),
            ),
          );
        } else {
          slivers.add(const SliverToBoxAdapter(child: _HomeLoading()));
        }
      } else if (homeView == null) {
        slivers.add(const SliverToBoxAdapter(child: _HomeLoading()));
      } else {
        final visibleIds = homeView.visibleIds;
        final isDefaultCollection = homeView.isDefault;
        final selectionActive = selection.selectionMode;
        final Set<int> selectedVisibleIds = selectionActive
            ? selection.selectedIds.intersection(visibleIds)
            : const <int>{};
        final entries = homeView.visible;

        if (homeView.total > 0) {
          slivers.add(
            SliverToBoxAdapter(
              child: HomeCollectionToolbar(
                searchController: _searchController,
                visibleCount: entries.length,
                totalCount: homeView.total,
                onOpenFilters: _openFilters,
              ),
            ),
          );
        }

        if (selectionActive) {
          slivers.add(
            SliverToBoxAdapter(
              child: HomeSelectionBar(
                selectedCount: selectedVisibleIds.length,
                visibleCount: visibleIds.length,
                isDefaultCollection: isDefaultCollection,
                onSelectAll: () => ref
                    .read(homeSelectionProvider.notifier)
                    .selectAll(visibleIds),
                onClearSelection: () =>
                    ref.read(homeSelectionProvider.notifier).clearSelection(),
                onFavouriteSelected: () =>
                    _setFavouriteSelected(selectedVisibleIds, isFavorite: true),
                onUnfavouriteSelected: () => _setFavouriteSelected(
                  selectedVisibleIds,
                  isFavorite: false,
                ),
                onDeleteSelected: () => _deleteSelected(selectedVisibleIds),
                onAddToCollections: () =>
                    _openAddToCollections(selectedVisibleIds),
                onRemoveFromHome: () =>
                    _confirmRemoveFromHome(selectedVisibleIds),
                onRemoveFromCollection: () => _removeSelectedFromCollection(
                  selectedCollection,
                  selectedVisibleIds,
                ),
                onClear: _exitSelectionMode,
              ),
            ),
          );
        }

        if (homeView.total == 0) {
          slivers.add(
            SliverFillRemaining(
              hasScrollBody: false,
              child: isDefaultCollection
                  ? const EmptyState(
                      key: ValueKey('home-empty-default'),
                      icon: Icons.home_outlined,
                      title: 'No favourites yet',
                      message:
                          'Mark anime as favourites in your library or on the '
                          'detail page to see them here.',
                    )
                  : EmptyState(
                      key: const ValueKey('home-empty-collection'),
                      icon: Icons.collections_bookmark_outlined,
                      title: 'No anime in this collection',
                      message:
                          'Go to ${defaultCollection.name} and use Add to '
                          'collections to put anime here.',
                      action: OutlinedButton.icon(
                        key: const Key('home-empty-go-default'),
                        onPressed: () =>
                            _selectCollection(defaultCollection.id),
                        icon: const Icon(Icons.star_rounded, size: 18),
                        label: Text('Go to ${defaultCollection.name}'),
                      ),
                    ),
            ),
          );
        } else if (entries.isEmpty) {
          slivers.add(
            SliverFillRemaining(
              hasScrollBody: false,
              child: _HomeNoResults(
                hasQuery: homeFilters.hasQuery,
                hasFilters: homeFilters.hasActiveFilters,
                onClear: _clearSearchAndFilters,
              ),
            ),
          );
        } else {
          slivers.add(
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppLayout.pagePadding,
                8,
                AppLayout.pagePadding,
                96,
              ),
              sliver: SliverGrid(
                key: const Key('home-collection-grid'),
                gridDelegate: libraryGridDelegate,
                delegate: SliverChildBuilderDelegate((context, index) {
                  final anime = entries[index].anime;
                  return AnimePosterCard(
                    key: ValueKey('home-anime-card-${anime.id}'),
                    anime: anime,
                    posterPath: resolveAnimePosterPath(anime, storagePaths),
                    folderAvailability: folderState
                        .byPath[normalizeFolderStatusPath(anime.folderPath)],
                    episodeCounts: episodeCounts?[anime.id],
                    onOpen: () => _openDetail(anime.id),
                    selectionMode: selectionActive,
                    selected:
                        selectionActive &&
                        selectedVisibleIds.contains(anime.id),
                    onToggleSelected: selectionActive
                        ? () => _toggleSelected(anime.id)
                        : null,
                    onLongPress: () => _handleLongPress(anime.id),
                    showMenu: false,
                  );
                }, childCount: entries.length),
              ),
            ),
          );
        }
      }
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): _exitSelectionMode,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(title: const Text('Home')),
          body: CustomScrollView(slivers: slivers),
        ),
      ),
    );
  }

  void _retryCollections() {
    ref.invalidate(homeCollectionsProvider);
    ref.invalidate(homeMembershipsProvider);
  }

  void _retryContent() {
    ref.invalidate(homeMembershipsProvider);
    ref.invalidate(libraryEntriesProvider);
  }

  Future<void> _openDetail(int animeId) async {
    await context.push<void>(AppRoutes.animeDetail(animeId));
  }

  Future<void> _createCollection() async {
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(homeCollectionRepositoryProvider);
    final created = await showCollectionNameDialog(
      context,
      title: 'New collection',
      initialName: '',
      confirmLabel: 'Create',
      onSave: (name) async {
        await repository.createCollection(name);
      },
    );
    if (created != null) {
      _showMessengerMessage(messenger, 'Collection "$created" created.');
    }
  }

  Future<void> _renameCollection(HomeTab collection) async {
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(homeCollectionRepositoryProvider);
    final previousName = collection.name;
    final renamed = await showCollectionNameDialog(
      context,
      title: 'Rename collection',
      initialName: collection.name,
      confirmLabel: 'Save',
      onSave: (name) async {
        await repository.renameCollection(collection.id, name);
      },
    );
    if (renamed != null && renamed != previousName) {
      _showMessengerMessage(messenger, 'Collection renamed to "$renamed".');
    }
  }

  Future<void> _deleteCollection(
    HomeTab collection,
    HomeTab defaultCollection,
  ) async {
    if (collection.isDefault) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteCollectionDialog(
      context,
      collectionName: collection.name,
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      await ref
          .read(homeCollectionRepositoryProvider)
          .deleteCollection(collection.id);
      if (!mounted) {
        return;
      }
      _selectCollection(defaultCollection.id);
      _showMessengerMessage(
        messenger,
        'Collection "${collection.name}" deleted.',
      );
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not delete the collection. Please try again.',
      );
    }
  }

  Future<void> _moveCollection(
    HomeTab collection, {
    required bool moveLeft,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(homeCollectionRepositoryProvider)
          .moveCollection(collection.id, moveLeft: moveLeft);
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not reorder collections. Please try again.',
      );
    }
  }

  Future<void> _openAddToCollections(Set<int> animeIds) async {
    if (animeIds.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ids = animeIds.toList()..sort();
    final applied = await showAssignCollectionsDialog(context, animeIds: ids);
    if (!applied || !mounted) {
      return;
    }
    _exitSelectionMode();
    _showMessengerMessage(messenger, 'Collections updated.');
  }

  Future<void> _confirmRemoveFromHome(Set<int> animeIds) async {
    if (animeIds.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ids = animeIds.toList()..sort();
    final alsoDelete = await showRemoveHomeDialog(context, count: ids.length);
    if (alsoDelete == null || !mounted) {
      return;
    }
    if (alsoDelete) {
      final confirmed = await showDeleteHomeDatabaseDialog(
        context,
        count: ids.length,
      );
      if (!confirmed || !mounted) {
        return;
      }
    }
    try {
      final result = await ref
          .read(homeCollectionServiceProvider)
          .removeFromHome(ids, deleteFromDatabase: alsoDelete);
      if (!mounted) {
        return;
      }
      _exitSelectionMode();
      _showMessengerMessage(
        messenger,
        alsoDelete
            ? '${result.deletedCount} anime deleted from the database.'
            : '${result.removedCount} anime removed from Home.',
      );
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not remove anime from Home. Please try again.',
      );
    }
  }

  Future<void> _removeSelectedFromCollection(
    HomeTab collection,
    Set<int> animeIds,
  ) async {
    if (collection.isDefault || animeIds.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ids = animeIds.toList()..sort();
    try {
      await ref
          .read(homeCollectionRepositoryProvider)
          .setCollectionMembership(
            animeIds: ids,
            collectionId: collection.id,
            assigned: false,
          );
      if (!mounted) {
        return;
      }
      _exitSelectionMode();
      _showMessengerMessage(
        messenger,
        '${ids.length} anime removed from ${collection.name}.',
      );
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not remove the selected anime from this collection. '
        'Please try again.',
      );
    }
  }

  Future<void> _setFavouriteSelected(
    Set<int> animeIds, {
    required bool isFavorite,
  }) async {
    if (animeIds.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ids = animeIds.toList()..sort();
    try {
      final result = await ref
          .read(animeManagementServiceProvider)
          .setFavorites(animeIds: ids, isFavorite: isFavorite);
      if (!mounted) {
        return;
      }
      _exitSelectionMode();
      final baseMessage = isFavorite
          ? (result.changedCount == 0
                ? 'Selected anime were already favourites.'
                : '${result.changedCount} anime added to favourites.')
          : (result.changedCount == 0
                ? 'Selected anime were not favourites.'
                : '${result.changedCount} anime removed from favourites.');
      final missingMessage = result.missingCount > 0
          ? ' ${result.missingCount} selected anime were no longer available.'
          : '';
      _showMessengerMessage(messenger, '$baseMessage$missingMessage');
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showMessengerMessage(
        messenger,
        'Could not update the selected anime. Please try again.',
      );
    }
  }

  Future<void> _deleteSelected(Set<int> animeIds) async {
    if (animeIds.isEmpty) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final ids = animeIds.toList()..sort();
    final confirmed = await showBulkDeleteAnimeDialog(
      context,
      count: ids.length,
    );
    if (!confirmed || !mounted) {
      return;
    }
    try {
      final result = await ref
          .read(animeManagementServiceProvider)
          .deleteAnimes(ids);
      if (!mounted) {
        return;
      }
      _exitSelectionMode();
      final missingMessage = result.missingCount > 0
          ? ' ${result.missingCount} selected anime were no longer available.'
          : '';
      _showMessengerMessage(
        messenger,
        '${result.deletedCount} anime deleted from the library.$missingMessage',
      );
    } catch (_) {
      if (!mounted) {
        return;
      }
      _showMessengerMessage(
        messenger,
        'Could not delete the selected anime. Please try again.',
      );
    }
  }

  void _showMessengerMessage(ScaffoldMessengerState messenger, String message) {
    if (!messenger.mounted) {
      return;
    }
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  String _messageForError(Object error) {
    var rootError = error;
    while (rootError is ProviderException) {
      rootError = rootError.exception;
    }
    if (rootError is RepositoryException) {
      return rootError.message;
    }
    return 'Could not load your Home collections. Please try again.';
  }
}

class _HomeNoResults extends StatelessWidget {
  const _HomeNoResults({
    required this.hasQuery,
    required this.hasFilters,
    required this.onClear,
  });

  final bool hasQuery;
  final bool hasFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final title = hasQuery && hasFilters
        ? 'No anime match your search and filters'
        : hasQuery
        ? 'No anime match your search'
        : 'No anime match these filters';
    final message = hasQuery
        ? 'Try a different title or clear your search and filters.'
        : 'Adjust or clear the filters to see more of this collection.';
    return EmptyState(
      key: const Key('home-collection-no-results'),
      icon: Icons.search_off_rounded,
      title: title,
      message: message,
      action: FilledButton.icon(
        key: const Key('home-clear-search-and-filters'),
        onPressed: onClear,
        icon: const Icon(Icons.filter_alt_off_rounded),
        label: const Text('Clear search and filters'),
      ),
    );
  }
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        24,
        AppLayout.pagePadding,
        96,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 16.0;
          const minCardWidth = 160.0;
          final maxWidth = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 0.0;
          final columns = ((maxWidth + spacing) / (minCardWidth + spacing))
              .floor()
              .clamp(2, 8);
          final cardWidth = (maxWidth - spacing * (columns - 1)) / columns;
          return Wrap(
            spacing: spacing,
            runSpacing: 20,
            children: [
              for (var i = 0; i < columns * 2; i++)
                SizedBox(
                  width: cardWidth,
                  child: AspectRatio(
                    aspectRatio: 2 / 3,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _HomeLoadError extends StatelessWidget {
  const _HomeLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}

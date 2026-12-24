import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_layout.dart';
import '../../data/db/database.dart' show HomeTab;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/home_collection_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/folder_status_service.dart';
import '../../data/services/home_collection_service.dart';
import '../../shared/widgets/anime_poster_card.dart';
import '../../shared/widgets/anime_poster_image.dart';
import '../../shared/widgets/empty_state.dart';
import '../anime_detail/episode_providers.dart';
import '../library/library_providers.dart';
import '../library/widgets/library_loading_grid.dart';
import '../settings/app_settings_provider.dart';
import 'home_providers.dart';
import 'widgets/collection_dialogs.dart';
import 'widgets/continue_watching_row.dart';
import 'widgets/home_collection_tabs.dart';
import 'widgets/home_selection_bar.dart';

/// Home page with Continue Watching above horizontal anime collections.
///
/// The Default collection (renamable, undeletable) mirrors favourites; custom
/// collections are user-managed. Selection mode enables bulk assignment to
/// collections and removal from Home without touching library files.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _selectionMode = false;
  final Set<int> _selectedIds = <int>{};

  void _enterSelectionMode() {
    if (_selectionMode) {
      return;
    }
    setState(() => _selectionMode = true);
  }

  void _startSelectionWith(int animeId) {
    setState(() {
      _selectionMode = true;
      _selectedIds.add(animeId);
    });
  }

  void _toggleSelected(int animeId) {
    setState(() {
      if (!_selectedIds.remove(animeId)) {
        _selectedIds.add(animeId);
      }
    });
  }

  void _exitSelectionMode() {
    if (!_selectionMode && _selectedIds.isEmpty) {
      return;
    }
    setState(() {
      _selectionMode = false;
      _selectedIds.clear();
    });
  }

  void _selectCollection(int collectionId) {
    if (_selectionMode || _selectedIds.isNotEmpty) {
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
      });
    }
    ref.read(selectedHomeCollectionProvider.notifier).select(collectionId);
  }

  List<AnimeLibraryEntry> _entriesFor(
    HomeTab collection,
    List<AnimeLibraryEntry> libraryEntries,
    Map<int, Set<int>> memberships,
  ) {
    final entries = <AnimeLibraryEntry>[];
    for (final entry in libraryEntries) {
      final collectionIds = memberships[entry.anime.id];
      if (collectionIds != null && collectionIds.contains(collection.id)) {
        entries.add(entry);
      }
    }
    entries.sort((a, b) {
      final byTitle = a.anime.title.toLowerCase().compareTo(
        b.anime.title.toLowerCase(),
      );
      if (byTitle != 0) {
        return byTitle;
      }
      return a.anime.id.compareTo(b.anime.id);
    });
    return entries;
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
    final storagePaths = ref.watch(storagePathsProvider);
    final appSettings = ref.watch(appSettingsProvider).value;
    final checkFolders =
        appSettings?.checkFoldersAtStartup ??
        AppSettingsDefaults.checkFoldersAtStartup;
    final folderState = checkFolders
        ? ref.watch(folderAvailabilityProvider)
        : const FolderAvailabilityState();
    final episodeCounts = ref.watch(episodeCountsProvider).value;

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
            isSelecting: _selectionMode,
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
      } else {
        final entries = _entriesFor(
          selectedCollection,
          libraryEntries,
          memberships,
        );
        final visibleIds = {for (final entry in entries) entry.anime.id};
        final selectedVisibleIds = _selectedIds.intersection(visibleIds);

        if (_selectionMode) {
          slivers.add(
            SliverToBoxAdapter(
              child: HomeSelectionBar(
                selectedCount: selectedVisibleIds.length,
                onAddToCollections: () =>
                    _openAddToCollections(selectedVisibleIds),
                onRemoveFromHome: () =>
                    _confirmRemoveFromHome(selectedVisibleIds),
                onClear: _exitSelectionMode,
              ),
            ),
          );
        }

        if (entries.isEmpty) {
          slivers.add(
            SliverFillRemaining(
              hasScrollBody: false,
              child: selectedCollection.isDefault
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
                    selectionMode: _selectionMode,
                    selected: selectedVisibleIds.contains(anime.id),
                    onToggleSelected: () => _toggleSelected(anime.id),
                    onLongPress: () => _startSelectionWith(anime.id),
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

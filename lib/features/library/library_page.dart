import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models/library_sort.dart';
import '../../core/router/app_router.dart';
import '../../core/storage/storage_paths.dart';
import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_layout.dart';
import '../../data/db/database.dart' show AnimeRecord, Category;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../data/services/app_settings.dart';
import '../../data/services/episode_models.dart';
import '../../data/services/folder_status_service.dart';
import '../../shared/widgets/anime_poster_card.dart';
import '../../shared/widgets/anime_poster_image.dart';
import '../../shared/widgets/delete_anime_dialog.dart';
import '../../shared/widgets/empty_state.dart';
import '../anime_detail/episode_providers.dart';
import '../settings/app_settings_provider.dart';
import 'library_providers.dart';
import 'library_query.dart';
import 'widgets/library_filter_dialog.dart';
import 'widgets/library_loading_grid.dart';
import 'widgets/library_toolbar.dart';

/// Poster-based anime library with search, filters, sorting, and folder status.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key});

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  late final TextEditingController _searchController;
  final ScrollController _gridScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(libraryFilterControllerProvider).query,
    );
  }

  @override
  void dispose() {
    _gridScrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(libraryEntriesProvider);
    final categoriesAsync = ref.watch(libraryCategoriesProvider);
    final filters = ref.watch(libraryFilterControllerProvider);
    final sort = ref.watch(librarySortControllerProvider);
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

    final Widget body;
    if (entries == null && entriesAsync.hasError) {
      // Errors take precedence over a retrying loading state so the page does
      // not flash back to the skeleton after a failure.
      body = _LoadError(
        message: _messageForError(entriesAsync.error!),
        onRetry: () => ref.invalidate(libraryEntriesProvider),
      );
    } else if (entries == null && entriesAsync.isLoading) {
      body = _buildLoadingBody();
    } else {
      final items = entries ?? const <AnimeLibraryEntry>[];
      if (items.isEmpty) {
        body = _EmptyLibrary(onAdd: () => _openAdd(context));
      } else {
        final categories = categoriesAsync.value ?? const <Category>[];
        final view = buildLibraryView(
          entries: items,
          filters: filters,
          sort: sort,
          folderAvailability: folderState.byPath,
          existingCategoryIds: categories
              .map((category) => category.id)
              .toSet(),
        );
        body = Column(
          children: [
            LibraryToolbar(
              searchController: _searchController,
              visibleCount: view.visible.length,
              totalCount: view.total,
              enabled: true,
              onOpenFilters: _openFilters,
              onSortSelected: _selectSort,
            ),
            Expanded(
              child: view.visible.isEmpty
                  ? _NoResults(
                      hasQuery: filters.hasQuery,
                      onClear: _clearSearchAndFilters,
                    )
                  : _buildGrid(
                      view.visible,
                      storagePaths,
                      folderState,
                      episodeCounts,
                    ),
            ),
          ],
        );
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Anime')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-anime-button'),
        onPressed: () => _openAdd(context),
        icon: const Icon(Icons.add),
        label: const Text('Add anime'),
      ),
      body: body,
    );
  }

  Widget _buildLoadingBody() {
    return Column(
      children: [
        LibraryToolbar(
          searchController: _searchController,
          visibleCount: 0,
          totalCount: 0,
          enabled: false,
          onOpenFilters: () {},
          onSortSelected: (_) async {},
        ),
        const Expanded(child: LibraryLoadingGrid()),
      ],
    );
  }

  Widget _buildGrid(
    List<AnimeLibraryEntry> entries,
    StoragePaths storagePaths,
    FolderAvailabilityState folderState,
    Map<int, EpisodeCounts>? episodeCounts,
  ) {
    return Scrollbar(
      controller: _gridScrollController,
      thumbVisibility: true,
      child: GridView.builder(
        key: const Key('library-grid'),
        controller: _gridScrollController,
        padding: const EdgeInsets.fromLTRB(
          AppLayout.pagePadding,
          20,
          AppLayout.pagePadding,
          96,
        ),
        gridDelegate: libraryGridDelegate,
        itemCount: entries.length,
        itemBuilder: (context, index) {
          final anime = entries[index].anime;
          return AnimePosterCard(
            key: ValueKey('anime-card-${anime.id}'),
            anime: anime,
            posterPath: resolveAnimePosterPath(anime, storagePaths),
            folderAvailability: _folderStatusFor(anime, folderState),
            episodeCounts: episodeCounts?[anime.id],
            onOpen: () => _openDetail(context, anime.id),
            onEdit: () => _openEdit(context, anime.id),
            onDelete: () => _confirmDelete(context, anime),
          );
        },
      ),
    );
  }

  FolderAvailability? _folderStatusFor(
    AnimeRecord anime,
    FolderAvailabilityState folderState,
  ) {
    return folderState.byPath[normalizeFolderStatusPath(anime.folderPath)];
  }

  void _openFilters() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => const LibraryFilterDialog(),
    );
  }

  void _clearSearchAndFilters() {
    _searchController.clear();
    ref.read(libraryFilterControllerProvider.notifier).clearAll();
  }

  Future<void> _selectSort(LibrarySortOption option) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(librarySortControllerProvider.notifier).setSort(option);
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not save the sort preference. Please try again.',
      );
    }
  }

  Future<void> _openAdd(BuildContext context) async {
    final saved = await context.push<bool>(AppRoutes.animeNew);
    if (saved == true && context.mounted) {
      _showMessage(context, 'Anime added.');
    }
  }

  Future<void> _openDetail(BuildContext context, int animeId) async {
    await context.push<void>(AppRoutes.animeDetail(animeId));
  }

  Future<void> _openEdit(BuildContext context, int animeId) async {
    final saved = await context.push<bool>(AppRoutes.animeEdit(animeId));
    if (saved == true && context.mounted) {
      _showMessage(context, 'Anime updated.');
    }
  }

  Future<void> _confirmDelete(BuildContext context, AnimeRecord anime) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDeleteAnimeDialog(context, anime);
    if (!confirmed) {
      return;
    }

    try {
      await ref.read(animeManagementServiceProvider).deleteAnime(anime.id);
      _showMessengerMessage(messenger, 'Anime removed from library.');
    } on RepositoryException catch (error) {
      _showMessengerMessage(messenger, error.message);
    } catch (_) {
      _showMessengerMessage(
        messenger,
        'Could not delete the anime. Please try again.',
      );
    }
  }

  void _showMessage(BuildContext context, String message) {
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

  String _messageForError(Object error) {
    var rootError = error;
    while (rootError is ProviderException) {
      rootError = rootError.exception;
    }
    if (rootError is RepositoryException) {
      return rootError.message;
    }
    return 'Could not load anime records. Please try again.';
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.video_library_outlined,
      title: 'Your library is empty',
      message: 'Add an anime folder to start building your library.',
      action: FilledButton.icon(
        key: const Key('empty-add-anime-button'),
        onPressed: onAdd,
        icon: const Icon(Icons.add),
        label: const Text('Add anime'),
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  const _NoResults({required this.hasQuery, required this.onClear});

  final bool hasQuery;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return EmptyState(
      icon: Icons.search_off_rounded,
      title: hasQuery
          ? 'No anime match your search'
          : 'No anime match these filters',
      message: hasQuery
          ? 'Try a different title or clear your filters.'
          : 'Adjust or clear the filters to see more of your library.',
      action: FilledButton.icon(
        key: const Key('clear-search-and-filters-button'),
        onPressed: onClear,
        icon: const Icon(Icons.filter_alt_off_rounded),
        label: const Text('Clear search and filters'),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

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

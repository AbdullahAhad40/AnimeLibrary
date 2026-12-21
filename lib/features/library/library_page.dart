import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../data/db/database.dart' show AnimeRecord;
import '../../data/db/tables.dart';
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../shared/widgets/empty_state.dart';

/// Reactive list used by the Phase 3 Anime management page.
final animeListProvider = StreamProvider<List<AnimeRecord>>((ref) {
  return ref.watch(animeRepositoryProvider).watchAllAnime();
});

/// Minimal Phase 3 management list for registered anime records.
///
/// This is intentionally a simple list with Add, Edit, and Delete actions; the
/// poster grid, search, filters, and sorting arrive in Phase 4.
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final anime = ref.watch(animeListProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Anime')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add-anime-button'),
        onPressed: () => _openAdd(context),
        icon: const Icon(Icons.add),
        label: const Text('Add anime'),
      ),
      body: anime.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stackTrace) => _LoadError(
          message: _messageForError(error),
          onRetry: () => ref.invalidate(animeListProvider),
        ),
        data: (items) {
          if (items.isEmpty) {
            return EmptyState(
              icon: Icons.video_library_outlined,
              title: 'Your library is empty',
              message: 'Add an anime folder to start building your library.',
              action: FilledButton.icon(
                key: const Key('empty-add-anime-button'),
                onPressed: () => _openAdd(context),
                icon: const Icon(Icons.add),
                label: const Text('Add anime'),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: items.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final item = items[index];
              return Card(
                key: ValueKey('anime-row-${item.id}'),
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  onTap: () => _openEdit(context, item.id),
                  leading: const Icon(Icons.movie_outlined),
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.folderPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(watchStatusLabel(item.watchStatus)),
                    ],
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (item.isFavorite)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Tooltip(
                            message: 'Favourite',
                            child: Icon(
                              Icons.star_rounded,
                              key: ValueKey('favourite-indicator-${item.id}'),
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ),
                      IconButton(
                        key: ValueKey('edit-anime-${item.id}'),
                        tooltip: 'Edit ${item.title}',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _openEdit(context, item.id),
                      ),
                      IconButton(
                        key: ValueKey('delete-anime-${item.id}'),
                        tooltip: 'Delete ${item.title}',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _confirmDelete(context, ref, item),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _openAdd(BuildContext context) async {
    final saved = await context.push<bool>(AppRoutes.animeNew);
    if (saved == true && context.mounted) {
      _showMessage(context, 'Anime added.');
    }
  }

  Future<void> _openEdit(BuildContext context, int animeId) async {
    final saved = await context.push<bool>(AppRoutes.animeEdit(animeId));
    if (saved == true && context.mounted) {
      _showMessage(context, 'Anime updated.');
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    AnimeRecord anime,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete anime?'),
        content: Text(
          'Remove "${anime.title}" from your library?\n\n'
          'Only removes it from the library. Your files are not deleted. '
          "The library's copied poster is also removed, while the original "
          'anime folder and its files remain untouched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('confirm-delete-anime-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) {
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

String watchStatusLabel(String status) {
  return switch (status) {
    WatchStatusValues.watching => 'Watching',
    WatchStatusValues.completed => 'Completed',
    WatchStatusValues.dropped => 'Dropped',
    _ => 'None',
  };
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

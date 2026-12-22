import 'dart:async';
import 'dart:io';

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
import '../../core/theme/app_theme_extensions.dart';
import '../../data/db/database.dart' show AnimeRecord, Category;
import '../../data/repositories/anime_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../../data/services/anime_management_service.dart';
import '../../data/services/folder_status_service.dart';
import '../library/library_models.dart';
import '../library/library_providers.dart';
import '../scanning/anime_scan_controller.dart';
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
      return _buildNotFound();
    }

    final entriesAsync = ref.watch(libraryEntriesProvider);
    final categoriesAsync = ref.watch(libraryCategoriesProvider);
    final scanSnapshots = ref.watch(animeScanControllerProvider);
    final folderState = ref.watch(folderAvailabilityProvider);
    final storagePaths = ref.watch(storagePathsProvider);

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
    final posterPath = _resolvePosterFile(anime, storagePaths);

    if (!_requestedInitialScan) {
      _requestedInitialScan = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        unawaited(
          ref
              .read(animeScanControllerProvider.notifier)
              .requestScan(animeId: anime.id, folderPath: anime.folderPath),
        );
      });
    }

    final scanPhase = snapshot?.phase;
    final scanning = scanPhase == AnimeScanPhase.scanning;
    final folderMissing =
        availability == FolderAvailability.missing ||
        scanPhase == AnimeScanPhase.missing;

    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
          key: const Key('detail-back-button'),
          onPressed: _goBack,
        ),
        title: Text(anime.title, overflow: TextOverflow.ellipsis),
        actions: [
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
            ),
          ),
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
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 720;
                final poster = _DetailPoster(
                  anime: anime,
                  posterPath: posterPath,
                  width: isWide ? 260 : 220,
                );
                final info = _buildInfoColumn(
                  context,
                  anime: anime,
                  categoryNames: categoryNames,
                  snapshot: snapshot,
                  availability: availability,
                  scanning: scanning,
                  folderMissing: folderMissing,
                );
                if (isWide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      poster,
                      const SizedBox(width: 28),
                      Expanded(child: info),
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: poster),
                    const SizedBox(height: 20),
                    info,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoColumn(
    BuildContext context, {
    required AnimeRecord anime,
    required List<String> categoryNames,
    required AnimeScanSnapshot? snapshot,
    required FolderAvailability? availability,
    required bool scanning,
    required bool folderMissing,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: colorScheme.onSurfaceVariant,
    );
    final description = anime.description?.trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          anime.title,
          key: const Key('detail-title'),
          style: theme.textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        _DetailSection(
          label: 'Watch status',
          child: Text(
            watchStatusLabel(anime.watchStatus),
            key: const Key('detail-watch-status'),
          ),
        ),
        _DetailSection(
          label: 'Favourite',
          child: Text(
            anime.isFavorite ? 'Favourite' : 'Not favourite',
            key: const Key('detail-favourite-status'),
          ),
        ),
        _DetailSection(
          label: 'Categories',
          child: categoryNames.isEmpty
              ? Text(
                  'No categories',
                  key: const Key('detail-no-categories'),
                  style: mutedStyle,
                )
              : Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final name in categoryNames)
                      Chip(
                        key: ValueKey('detail-category-$name'),
                        label: Text(name),
                      ),
                  ],
                ),
        ),
        _DetailSection(
          label: 'Episode progress',
          child: Text(
            _episodeProgressLabel(anime),
            key: const Key('detail-episode-progress'),
          ),
        ),
        _DetailSection(
          label: 'Description',
          child: description == null || description.isEmpty
              ? Text(
                  'No description',
                  key: const Key('detail-no-description'),
                  style: mutedStyle,
                )
              : Text(description, key: const Key('detail-description')),
        ),
        _DetailSection(
          label: 'Folder',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableText(
                anime.folderPath,
                key: const Key('detail-folder-path'),
              ),
              const SizedBox(height: 12),
              _buildFolderActions(
                anime,
                scanning: scanning,
                folderMissing: folderMissing,
              ),
              const SizedBox(height: 16),
              _buildVideoStatus(
                context,
                anime,
                snapshot,
                availability,
                folderMissing: folderMissing,
              ),
            ],
          ),
        ),
      ],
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

  String _episodeProgressLabel(AnimeRecord anime) {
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
  });

  final AnimeRecord anime;
  final String? posterPath;
  final double width;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: AspectRatio(
        aspectRatio: 2 / 3,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AnimePosterImage(
            key: const Key('detail-poster'),
            anime: anime,
            posterPath: posterPath,
            cacheWidth: 600,
          ),
        ),
      ),
    );
  }
}

class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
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

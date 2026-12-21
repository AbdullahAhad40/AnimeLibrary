import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme_extensions.dart';
import '../../data/db/database.dart' show AnimeRecord;
import '../../data/db/tables.dart';
import '../../data/services/folder_status_service.dart';
import '../../features/library/library_models.dart';

/// Actions available from a poster card's overflow menu.
enum AnimePosterCardAction { edit, delete }

/// A responsive 2:3 poster card used by the library grid.
///
/// The card renders stored posters defensively: a missing path, unreadable
/// file, or decode failure falls back to a tonal first-letter placeholder
/// instead of throwing. Badges are text labels with tooltips, so state is never
/// conveyed by color alone.
class AnimePosterCard extends StatefulWidget {
  const AnimePosterCard({
    super.key,
    required this.anime,
    required this.posterPath,
    required this.folderAvailability,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final AnimeRecord anime;

  /// Absolute poster path, already resolved and validated by the caller.
  final String? posterPath;

  /// `missing` shows the orange folder badge; `exists`, `unknown`, and `null`
  /// show no badge.
  final FolderAvailability? folderAvailability;

  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  State<AnimePosterCard> createState() => _AnimePosterCardState();
}

class _AnimePosterCardState extends State<AnimePosterCard> {
  bool _hovered = false;
  bool _focused = false;

  bool get _highlighted => _hovered || _focused;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final anime = widget.anime;

    return Semantics(
      container: true,
      label: _semanticsLabel(),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedScale(
          key: ValueKey('anime-card-scale-${anime.id}'),
          scale: _highlighted ? 1.03 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOutCubic,
          child: Material(
            color: colorScheme.surfaceContainerHigh,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color: _highlighted
                    ? colorScheme.primary.withValues(alpha: 0.85)
                    : colorScheme.outlineVariant,
              ),
            ),
            child: InkWell(
              onTap: widget.onOpen,
              onFocusChange: (value) => setState(() => _focused = value),
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildPoster(context),
                  _buildBottomOverlay(context),
                  if (anime.isFavorite)
                    Positioned(
                      top: 8,
                      left: 8,
                      child: _FavouriteBadge(animeId: anime.id),
                    ),
                  Positioned(
                    top: 6,
                    right: 6,
                    child: _buildTopRightControls(context),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPoster(BuildContext context) {
    final path = widget.posterPath;
    if (path == null) {
      return _PosterPlaceholder(
        key: ValueKey('poster-placeholder-${widget.anime.id}'),
        initial: _initial,
      );
    }
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      cacheWidth: 400,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => _PosterPlaceholder(
        key: ValueKey('poster-placeholder-${widget.anime.id}'),
        initial: _initial,
      ),
    );
  }

  Widget _buildBottomOverlay(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final anime = widget.anime;
    final warningColors =
        theme.extension<AppWarningColors>() ??
        (theme.brightness == Brightness.dark
            ? AppWarningColors.dark
            : AppWarningColors.light);

    final badges = <Widget>[
      if (anime.videoCount == 0)
        _StatusBadge(
          key: ValueKey('no-episodes-chip-${anime.id}'),
          label: 'No episodes',
          background: colorScheme.errorContainer,
          foreground: colorScheme.onErrorContainer,
          tooltip: 'The last scan found no video files in this folder.',
        ),
      if (widget.folderAvailability == FolderAvailability.missing)
        _StatusBadge(
          key: ValueKey('missing-folder-chip-${anime.id}'),
          label: 'Folder missing',
          background: warningColors.warningContainer,
          foreground: warningColors.onWarningContainer,
          tooltip: 'Folder not found: ${anime.folderPath}',
        ),
    ];

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 40, 12, 12),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0x00000000), Color(0xD9000000)],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (badges.isNotEmpty) ...[
              Wrap(spacing: 6, runSpacing: 4, children: badges),
              const SizedBox(height: 8),
            ],
            Text(
              anime.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _metadataLabel(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopRightControls(BuildContext context) {
    final anime = widget.anime;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (anime.watchStatus != WatchStatusValues.none)
          Tooltip(
            message: watchStatusLabel(anime.watchStatus),
            child: Container(
              key: ValueKey('watch-status-indicator-${anime.id}'),
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: _watchStatusColor(context, anime.watchStatus),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: 0.8)),
              ),
            ),
          ),
        if (anime.watchStatus != WatchStatusValues.none)
          const SizedBox(width: 6),
        Container(
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: PopupMenuButton<AnimePosterCardAction>(
            key: ValueKey('anime-menu-${anime.id}'),
            tooltip: 'More actions for ${anime.title}',
            padding: EdgeInsets.zero,
            iconSize: 18,
            icon: const Icon(Icons.more_horiz_rounded, color: Colors.white),
            onSelected: (action) {
              switch (action) {
                case AnimePosterCardAction.edit:
                  widget.onEdit();
                case AnimePosterCardAction.delete:
                  widget.onDelete();
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<AnimePosterCardAction>(
                key: ValueKey('anime-menu-edit-${anime.id}'),
                value: AnimePosterCardAction.edit,
                child: const Text('Edit'),
              ),
              PopupMenuItem<AnimePosterCardAction>(
                key: ValueKey('anime-menu-delete-${anime.id}'),
                value: AnimePosterCardAction.delete,
                child: const Text('Delete'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _watchStatusColor(BuildContext context, String status) {
    final colorScheme = Theme.of(context).colorScheme;
    return switch (status) {
      WatchStatusValues.watching => colorScheme.primary,
      WatchStatusValues.completed => const Color(0xFF4CAF50),
      WatchStatusValues.dropped => colorScheme.error,
      _ => colorScheme.outline,
    };
  }

  String _metadataLabel() {
    final anime = widget.anime;
    final parts = <String>[];
    if (anime.watchStatus != WatchStatusValues.none) {
      parts.add(watchStatusLabel(anime.watchStatus));
    }

    final current = anime.episodeCurrent;
    final total = anime.episodeTotal;
    if (current != null && total != null) {
      parts.add('$current / $total episodes');
    } else if (total != null) {
      parts.add('$total episodes');
    } else if (current != null) {
      parts.add('$current episodes');
    }

    if (parts.isEmpty) {
      parts.add('No progress yet');
    }
    return parts.join(' \u00B7 ');
  }

  String get _initial {
    final runes = widget.anime.title.runes;
    return runes.isEmpty ? '?' : String.fromCharCode(runes.first);
  }

  String _semanticsLabel() {
    final anime = widget.anime;
    final parts = <String>[anime.title];
    if (anime.isFavorite) {
      parts.add('Favourite');
    }
    if (anime.watchStatus != WatchStatusValues.none) {
      parts.add(watchStatusLabel(anime.watchStatus));
    }
    if (anime.videoCount == 0) {
      parts.add('No episodes');
    }
    if (widget.folderAvailability == FolderAvailability.missing) {
      parts.add('Folder missing');
    }
    return parts.join('. ');
  }
}

class _PosterPlaceholder extends StatelessWidget {
  const _PosterPlaceholder({super.key, required this.initial});

  final String initial;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colorScheme.primaryContainer,
            colorScheme.secondaryContainer,
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.movie_outlined,
            size: 34,
            color: colorScheme.onPrimaryContainer.withValues(alpha: 0.8),
          ),
          const SizedBox(height: 8),
          Text(
            initial,
            style: theme.textTheme.displaySmall?.copyWith(
              color: colorScheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _FavouriteBadge extends StatelessWidget {
  const _FavouriteBadge({required this.animeId});

  final int animeId;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Favourite',
      child: Container(
        key: ValueKey('favourite-indicator-$animeId'),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.star_rounded,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    super.key,
    required this.label,
    required this.background,
    required this.foreground,
    required this.tooltip,
  });

  final String label;
  final Color background;
  final Color foreground;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }
}

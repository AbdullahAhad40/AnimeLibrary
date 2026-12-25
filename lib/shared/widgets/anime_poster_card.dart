import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme_extensions.dart';
import '../../data/db/database.dart' show AnimeRecord;
import '../../data/db/tables.dart';
import '../../data/services/episode_models.dart';
import '../../data/services/folder_status_service.dart';
import '../../features/library/library_models.dart';
import 'anime_poster_image.dart';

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
    this.episodeCounts,
    required this.onOpen,
    this.onEdit,
    this.onDelete,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelected,
    this.onLongPress,
    this.showMenu = true,
    this.selectionCheckboxKey,
  });

  final AnimeRecord anime;

  /// Absolute poster path, already resolved and validated by the caller.
  final String? posterPath;

  /// `missing` shows the orange folder badge; `exists`, `unknown`, and `null`
  /// show no badge.
  final FolderAvailability? folderAvailability;

  /// Watched / total episode counts shown as a progress chip. The chip and the
  /// thin bottom progress bar are hidden while the counts are unknown or the
  /// library has no episodes yet.
  final EpisodeCounts? episodeCounts;

  final VoidCallback onOpen;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// Whether the card shows a selection checkbox and toggles selection on tap.
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelected;
  final VoidCallback? onLongPress;

  /// Whether the always-visible overflow menu is shown (off on Home cards).
  final bool showMenu;

  /// Optional key override for the selection checkbox. Defaults to
  /// `home-card-checkbox-<animeId>` to preserve existing Home keys.
  final Key? selectionCheckboxKey;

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
                color: widget.selected || _highlighted
                    ? colorScheme.primary.withValues(alpha: 0.9)
                    : colorScheme.outlineVariant,
                width: widget.selected ? 2 : 1,
              ),
            ),
            child: InkWell(
              onTap: widget.selectionMode
                  ? (widget.onToggleSelected ?? widget.onOpen)
                  : widget.onOpen,
              onLongPress: widget.onLongPress,
              onSecondaryTap: widget.onLongPress,
              onFocusChange: (value) => setState(() => _focused = value),
              hoverColor: Colors.transparent,
              focusColor: Colors.transparent,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildPoster(context),
                  _buildBottomOverlay(context),
                  if (_hasEpisodeProgress)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _PosterProgressBar(
                        key: ValueKey('episode-progress-bar-${anime.id}'),
                        fraction:
                            widget.episodeCounts!.watched /
                            widget.episodeCounts!.total,
                      ),
                    ),
                  if (widget.selectionMode)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _SelectionCheckbox(
                        animeId: anime.id,
                        selected: widget.selected,
                        onChanged: widget.onToggleSelected,
                        checkboxKey: widget.selectionCheckboxKey,
                      ),
                    ),
                  if (anime.isFavorite)
                    Positioned(
                      top: widget.selectionMode ? 46 : 8,
                      left: 8,
                      child: _FavouriteBadge(animeId: anime.id),
                    ),
                  if (!widget.selectionMode)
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

  bool get _hasEpisodeProgress {
    final counts = widget.episodeCounts;
    return counts != null && counts.hasEpisodes;
  }

  Widget _buildPoster(BuildContext context) {
    return AnimePosterImage(anime: widget.anime, posterPath: widget.posterPath);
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

    final folderMissing =
        widget.folderAvailability == FolderAvailability.missing;
    final counts = widget.episodeCounts;
    final badges = <Widget>[
      if (counts != null && counts.hasEpisodes)
        _StatusBadge(
          key: ValueKey('episode-progress-chip-${anime.id}'),
          label: '${counts.watched}/${counts.total}',
          background: Colors.black.withValues(alpha: 0.7),
          foreground: Colors.white,
          tooltip: '${counts.watched} of ${counts.total} episodes watched',
        ),
      // A missing folder must never be labelled "No episodes": the cached
      // zero came from an older scan and the folder is currently unavailable.
      if (anime.videoCount == 0 && !folderMissing)
        _StatusBadge(
          key: ValueKey('no-episodes-chip-${anime.id}'),
          label: 'No episodes',
          background: colorScheme.errorContainer,
          foreground: colorScheme.onErrorContainer,
          tooltip: 'The last scan found no video files in this folder.',
        ),
      if (folderMissing)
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
    final showStatusDot = anime.watchStatus != WatchStatusValues.none;
    final showMenu =
        widget.showMenu && (widget.onEdit != null || widget.onDelete != null);
    if (!showStatusDot && !showMenu) {
      return const SizedBox.shrink();
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showStatusDot)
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
        if (showStatusDot && showMenu) const SizedBox(width: 6),
        if (showMenu)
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
                    widget.onEdit?.call();
                  case AnimePosterCardAction.delete:
                    widget.onDelete?.call();
                }
              },
              itemBuilder: (context) => [
                if (widget.onEdit != null)
                  PopupMenuItem<AnimePosterCardAction>(
                    key: ValueKey('anime-menu-edit-${anime.id}'),
                    value: AnimePosterCardAction.edit,
                    child: const Text('Edit'),
                  ),
                if (widget.onDelete != null)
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

  String _semanticsLabel() {
    final anime = widget.anime;
    final folderMissing =
        widget.folderAvailability == FolderAvailability.missing;
    final parts = <String>[anime.title];
    if (anime.isFavorite) {
      parts.add('Favourite');
    }
    if (widget.selected) {
      parts.add('Selected');
    }
    if (anime.watchStatus != WatchStatusValues.none) {
      parts.add(watchStatusLabel(anime.watchStatus));
    }
    final counts = widget.episodeCounts;
    if (counts != null && counts.hasEpisodes) {
      parts.add('${counts.watched} of ${counts.total} episodes watched');
    }
    if (anime.videoCount == 0 && !folderMissing) {
      parts.add('No episodes');
    }
    if (folderMissing) {
      parts.add('Folder missing');
    }
    return parts.join('. ');
  }
}

class _PosterProgressBar extends StatelessWidget {
  const _PosterProgressBar({super.key, required this.fraction});

  /// Watched share of the episodes in the range 0.0 to 1.0.
  final double fraction;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 3,
      child: ColoredBox(
        color: Colors.black.withValues(alpha: 0.45),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.0, 1.0).toDouble(),
            heightFactor: 1,
            child: ColoredBox(color: Theme.of(context).colorScheme.primary),
          ),
        ),
      ),
    );
  }
}

class _SelectionCheckbox extends StatelessWidget {
  const _SelectionCheckbox({
    required this.animeId,
    required this.selected,
    this.onChanged,
    this.checkboxKey,
  });

  final int animeId;
  final bool selected;
  final VoidCallback? onChanged;
  final Key? checkboxKey;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: Checkbox(
        key: checkboxKey ?? ValueKey('home-card-checkbox-$animeId'),
        value: selected,
        onChanged: onChanged == null ? null : (_) => onChanged?.call(),
        activeColor: colorScheme.primary,
        checkColor: colorScheme.onPrimary,
        side: const BorderSide(color: Colors.white, width: 1.5),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        semanticLabel: selected ? 'Deselect anime' : 'Select anime',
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

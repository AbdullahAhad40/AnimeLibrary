import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/db/database.dart' show AnimeRecord;

/// Renders a stored anime poster with the library's tonal placeholder.
///
/// A missing path, unreadable file, or decode failure falls back to the
/// placeholder instead of throwing. Both the poster card and the detail page
/// use this widget so their fallback behavior and keys stay identical.
class AnimePosterImage extends StatelessWidget {
  const AnimePosterImage({
    super.key,
    required this.anime,
    required this.posterPath,
    this.cacheWidth = 400,
  });

  final AnimeRecord anime;

  /// Absolute poster path, already resolved and validated by the caller.
  final String? posterPath;

  /// Decode width used to bound memory for large source images.
  final int? cacheWidth;

  @override
  Widget build(BuildContext context) {
    final path = posterPath;
    if (path == null) {
      return _PosterPlaceholder(
        key: ValueKey('poster-placeholder-${anime.id}'),
        initial: _initial,
      );
    }
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      cacheWidth: cacheWidth,
      filterQuality: FilterQuality.medium,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => _PosterPlaceholder(
        key: ValueKey('poster-placeholder-${anime.id}'),
        initial: _initial,
      ),
    );
  }

  String get _initial {
    final runes = anime.title.runes;
    return runes.isEmpty ? '?' : String.fromCharCode(runes.first);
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

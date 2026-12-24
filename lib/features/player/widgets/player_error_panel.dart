import 'package:material_ui/material_ui.dart';

import '../player_logic.dart';

/// Friendly full-screen panel shown when an episode cannot be displayed.
///
/// It never crashes and never marks the episode watched; it offers the ways
/// out that make sense for each [PlayerFailureKind].
class PlayerErrorPanel extends StatelessWidget {
  const PlayerErrorPanel({
    super.key,
    required this.kind,
    required this.rescanning,
    required this.onRescan,
    required this.onOpenExternal,
    required this.onShowInExplorer,
    required this.onBack,
  });

  final PlayerFailureKind kind;

  /// `true` while a folder re-scan is running.
  final bool rescanning;

  final VoidCallback onRescan;
  final VoidCallback onOpenExternal;
  final VoidCallback onShowInExplorer;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (IconData icon, String title, String body) = switch (kind) {
      PlayerFailureKind.episodeMissing => (
        Icons.movie_filter_outlined,
        'Episode not found',
        'This episode is no longer in your library.',
      ),
      PlayerFailureKind.notFound => (
        Icons.folder_off_outlined,
        "This file can't be found",
        'The episode file is missing from its folder. Check that the drive '
            'is connected, then re-scan the folder.',
      ),
      PlayerFailureKind.unplayable => (
        Icons.error_outline_rounded,
        "This file can't be played in the app",
        'The format or codec is not supported, or the file is damaged. You '
            'can try opening it in your default player.',
      ),
    };

    return Center(
      key: const Key('player-error-panel'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 56, color: Colors.white70),
              const SizedBox(height: 16),
              Text(
                title,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.white70,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (kind == PlayerFailureKind.notFound)
                    FilledButton.icon(
                      key: const Key('player-error-rescan'),
                      onPressed: rescanning ? null : onRescan,
                      icon: rescanning
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.refresh_rounded),
                      label: Text(rescanning ? 'Re-scanning…' : 'Re-scan'),
                    ),
                  if (kind == PlayerFailureKind.unplayable) ...[
                    FilledButton.icon(
                      key: const Key('player-error-open-external'),
                      onPressed: onOpenExternal,
                      icon: const Icon(Icons.open_in_new_rounded),
                      label: const Text('Open with default player'),
                    ),
                    OutlinedButton.icon(
                      key: const Key('player-error-show-explorer'),
                      onPressed: onShowInExplorer,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                      ),
                      icon: const Icon(Icons.folder_open_rounded),
                      label: const Text('Show in Explorer'),
                    ),
                  ],
                  TextButton(
                    key: const Key('player-error-back'),
                    onPressed: onBack,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                    ),
                    child: const Text('Back'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

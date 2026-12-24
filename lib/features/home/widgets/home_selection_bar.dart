import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_layout.dart';

/// Bulk-action toolbar shown on Home while selection mode is active.
class HomeSelectionBar extends StatelessWidget {
  const HomeSelectionBar({
    super.key,
    required this.selectedCount,
    required this.onAddToCollections,
    required this.onRemoveFromHome,
    required this.onClear,
  });

  final int selectedCount;
  final VoidCallback onAddToCollections;
  final VoidCallback onRemoveFromHome;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasSelection = selectedCount > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        0,
        AppLayout.pagePadding,
        8,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorScheme.outlineVariant),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              Text(
                '$selectedCount selected',
                key: const Key('home-selection-count'),
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(width: 16),
              FilledButton.tonalIcon(
                key: const Key('home-add-to-collections-button'),
                onPressed: hasSelection ? onAddToCollections : null,
                icon: const Icon(Icons.playlist_add_rounded, size: 18),
                label: const Text('Add to collections'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                key: const Key('home-remove-from-home-button'),
                onPressed: hasSelection ? onRemoveFromHome : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.error,
                ),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
                label: const Text('Remove from Home'),
              ),
              const SizedBox(width: 8),
              TextButton(
                key: const Key('home-selection-clear'),
                onPressed: onClear,
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

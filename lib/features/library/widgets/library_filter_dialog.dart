import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show Category;
import '../../../data/db/tables.dart';
import '../library_models.dart';
import '../library_providers.dart';

/// Desktop-friendly modal containing category, watch-status, and quick filters.
///
/// Selections are applied immediately through [libraryFilterControllerProvider];
/// the dialog only offers explicit `Clear all` and `Done` actions.
class LibraryFilterDialog extends ConsumerWidget {
  const LibraryFilterDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final filters = ref.watch(libraryFilterControllerProvider);
    final controller = ref.read(libraryFilterControllerProvider.notifier);
    final categories =
        ref.watch(libraryCategoriesProvider).value ?? const <Category>[];
    final folderState = ref.watch(folderAvailabilityProvider);

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Filters', style: textTheme.titleLarge)),
                  IconButton(
                    key: const Key('filter-dialog-close'),
                    tooltip: 'Close filters',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Categories', style: textTheme.titleSmall),
                      const SizedBox(height: 8),
                      if (categories.isEmpty)
                        Text(
                          'No categories yet. Add them in Settings.',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (final category in categories)
                              FilterChip(
                                key: ValueKey('filter-category-${category.id}'),
                                label: Text(category.name),
                                selected: filters.categoryIds.contains(
                                  category.id,
                                ),
                                onSelected: (_) =>
                                    controller.toggleCategory(category.id),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      SegmentedButton<CategoryMatchMode>(
                        key: const Key('filter-category-match-mode'),
                        segments: const [
                          ButtonSegment(
                            value: CategoryMatchMode.any,
                            label: Text('Any'),
                          ),
                          ButtonSegment(
                            value: CategoryMatchMode.all,
                            label: Text('All'),
                          ),
                        ],
                        selected: {filters.categoryMatchMode},
                        showSelectedIcon: false,
                        onSelectionChanged: (selection) =>
                            controller.setCategoryMatchMode(selection.first),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Any matches at least one selected category; All '
                        'requires every selected category.',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('Watch status', style: textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final status in WatchStatusValues.all)
                            FilterChip(
                              key: ValueKey('filter-status-$status'),
                              label: Text(watchStatusLabel(status)),
                              selected: filters.watchStatuses.contains(status),
                              onSelected: (_) =>
                                  controller.toggleWatchStatus(status),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      Text('Quick filters', style: textTheme.titleSmall),
                      SwitchListTile(
                        key: const Key('filter-favorites-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Favourites only'),
                        value: filters.favoritesOnly,
                        onChanged: controller.setFavoritesOnly,
                      ),
                      SwitchListTile(
                        key: const Key('filter-no-episodes-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('No episodes only'),
                        subtitle: const Text(
                          'Only anime with a completed scan can match. '
                          'Scanning arrives in Phase 5.',
                        ),
                        value: filters.noEpisodesOnly,
                        onChanged: controller.setNoEpisodesOnly,
                      ),
                      SwitchListTile(
                        key: const Key('filter-missing-folder-switch'),
                        contentPadding: EdgeInsets.zero,
                        title: Row(
                          children: [
                            const Expanded(child: Text('Folder missing only')),
                            if (folderState.isChecking)
                              Tooltip(
                                message: 'Checking folders\u2026',
                                child: const Icon(
                                  Icons.hourglass_top_rounded,
                                  size: 16,
                                ),
                              ),
                          ],
                        ),
                        subtitle: Text(
                          !folderState.hasCompletedCheck
                              ? 'Checking folders\u2026'
                              : folderState.unknownCount > 0
                              ? 'Some folders could not be checked.'
                              : 'Matches only anime whose folder is confirmed '
                                    'missing.',
                        ),
                        value: filters.missingFolderOnly,
                        onChanged: folderState.hasCompletedCheck
                            ? controller.setMissingFolderOnly
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    key: const Key('filter-dialog-clear-all'),
                    onPressed: controller.clearFilters,
                    child: const Text('Clear all'),
                  ),
                  FilledButton(
                    key: const Key('filter-dialog-done'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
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

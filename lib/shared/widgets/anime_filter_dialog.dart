import 'package:material_ui/material_ui.dart';

import '../../data/db/database.dart' show Category;
import '../../data/db/tables.dart';
import '../../features/library/library_models.dart';

/// Configurable widget keys for [AnimeFilterDialog].
class AnimeFilterDialogKeys {
  const AnimeFilterDialogKeys({
    required this.close,
    required this.categoryPrefix,
    required this.matchMode,
    required this.statusPrefix,
    required this.clearAll,
    required this.done,
    this.favoritesSwitch = const Key('filter-favorites-switch'),
    this.noEpisodesSwitch = const Key('filter-no-episodes-switch'),
    this.missingFolderSwitch = const Key('filter-missing-folder-switch'),
  });

  final Key close;
  final String categoryPrefix;
  final Key matchMode;
  final String statusPrefix;
  final Key clearAll;
  final Key done;
  final Key favoritesSwitch;
  final Key noEpisodesSwitch;
  final Key missingFolderSwitch;

  Key categoryKey(int categoryId) => ValueKey('$categoryPrefix$categoryId');

  Key statusKey(String status) => ValueKey('$statusPrefix$status');
}

/// Provider-free desktop filter dialog supporting categories, watch status,
/// and optional Library quick filters.
class AnimeFilterDialog extends StatelessWidget {
  const AnimeFilterDialog({
    super.key,
    required this.filters,
    required this.categories,
    required this.keys,
    required this.onToggleCategory,
    required this.onSetCategoryMatchMode,
    required this.onToggleWatchStatus,
    required this.onClearFilters,
    this.showQuickFilters = false,
    this.onSetFavoritesOnly,
    this.onSetNoEpisodesOnly,
    this.onSetMissingFolderOnly,
    this.folderChecking = false,
    this.folderHasCompletedCheck = false,
    this.folderUnknownCount = 0,
  });

  final LibraryFilterState filters;
  final List<Category> categories;
  final AnimeFilterDialogKeys keys;
  final ValueChanged<int> onToggleCategory;
  final ValueChanged<CategoryMatchMode> onSetCategoryMatchMode;
  final ValueChanged<String> onToggleWatchStatus;
  final VoidCallback onClearFilters;
  final bool showQuickFilters;
  final ValueChanged<bool>? onSetFavoritesOnly;
  final ValueChanged<bool>? onSetNoEpisodesOnly;
  final ValueChanged<bool>? onSetMissingFolderOnly;
  final bool folderChecking;
  final bool folderHasCompletedCheck;
  final int folderUnknownCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;
    final switchMissingFolder = onSetMissingFolderOnly;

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
                    key: keys.close,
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
                                key: keys.categoryKey(category.id),
                                label: Text(category.name),
                                selected: filters.categoryIds.contains(
                                  category.id,
                                ),
                                onSelected: (_) =>
                                    onToggleCategory(category.id),
                              ),
                          ],
                        ),
                      const SizedBox(height: 12),
                      SegmentedButton<CategoryMatchMode>(
                        key: keys.matchMode,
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
                            onSetCategoryMatchMode(selection.first),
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
                              key: keys.statusKey(status),
                              label: Text(watchStatusLabel(status)),
                              selected: filters.watchStatuses.contains(status),
                              onSelected: (_) => onToggleWatchStatus(status),
                            ),
                        ],
                      ),
                      if (showQuickFilters) ...[
                        const SizedBox(height: 20),
                        Text('Quick filters', style: textTheme.titleSmall),
                        SwitchListTile(
                          key: keys.favoritesSwitch,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Favourites only'),
                          value: filters.favoritesOnly,
                          onChanged: onSetFavoritesOnly,
                        ),
                        SwitchListTile(
                          key: keys.noEpisodesSwitch,
                          contentPadding: EdgeInsets.zero,
                          title: const Text('No episodes only'),
                          subtitle: const Text(
                            'Only anime with a completed scan that found no '
                            'video files can match.',
                          ),
                          value: filters.noEpisodesOnly,
                          onChanged: onSetNoEpisodesOnly,
                        ),
                        SwitchListTile(
                          key: keys.missingFolderSwitch,
                          contentPadding: EdgeInsets.zero,
                          title: Row(
                            children: [
                              const Expanded(
                                child: Text('Folder missing only'),
                              ),
                              if (folderChecking)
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
                            !folderHasCompletedCheck
                                ? 'Checking folders\u2026'
                                : folderUnknownCount > 0
                                ? 'Some folders could not be checked.'
                                : 'Matches only anime whose folder is '
                                      'confirmed missing.',
                          ),
                          value: filters.missingFolderOnly,
                          onChanged:
                              folderHasCompletedCheck && switchMissingFolder != null
                              ? switchMissingFolder
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    key: keys.clearAll,
                    onPressed: onClearFilters,
                    child: const Text('Clear all'),
                  ),
                  FilledButton(
                    key: keys.done,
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

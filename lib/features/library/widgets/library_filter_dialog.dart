import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show Category;
import '../../../shared/widgets/anime_filter_dialog.dart';
import '../library_providers.dart';

const _libraryFilterDialogKeys = AnimeFilterDialogKeys(
  close: Key('filter-dialog-close'),
  categoryPrefix: 'filter-category-',
  matchMode: Key('filter-category-match-mode'),
  statusPrefix: 'filter-status-',
  clearAll: Key('filter-dialog-clear-all'),
  done: Key('filter-dialog-done'),
);

/// Desktop-friendly modal containing category, watch-status, and quick filters.
///
/// Selections are applied immediately through [libraryFilterControllerProvider];
/// the dialog only offers explicit `Clear all` and `Done` actions.
class LibraryFilterDialog extends ConsumerWidget {
  const LibraryFilterDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(libraryFilterControllerProvider);
    final controller = ref.read(libraryFilterControllerProvider.notifier);
    final categories =
        ref.watch(libraryCategoriesProvider).value ?? const <Category>[];
    final folderState = ref.watch(folderAvailabilityProvider);

    return AnimeFilterDialog(
      filters: filters,
      categories: categories,
      keys: _libraryFilterDialogKeys,
      onToggleCategory: controller.toggleCategory,
      onSetCategoryMatchMode: controller.setCategoryMatchMode,
      onToggleWatchStatus: controller.toggleWatchStatus,
      onClearFilters: controller.clearFilters,
      showQuickFilters: true,
      onSetFavoritesOnly: controller.setFavoritesOnly,
      onSetNoEpisodesOnly: controller.setNoEpisodesOnly,
      onSetMissingFolderOnly: controller.setMissingFolderOnly,
      folderChecking: folderState.isChecking,
      folderHasCompletedCheck: folderState.hasCompletedCheck,
      folderUnknownCount: folderState.unknownCount,
    );
  }
}

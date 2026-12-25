import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show Category;
import '../../../shared/widgets/anime_filter_dialog.dart';
import '../../library/library_providers.dart';
import '../home_providers.dart';

const _homeFilterDialogKeys = AnimeFilterDialogKeys(
  close: Key('home-filter-dialog-close'),
  categoryPrefix: 'home-filter-category-',
  matchMode: Key('home-filter-category-match-mode'),
  statusPrefix: 'home-filter-status-',
  clearAll: Key('home-filter-dialog-clear-all'),
  done: Key('home-filter-dialog-done'),
);

/// Home collection filter dialog with categories and watch status only.
///
/// Changes apply immediately through [homeCollectionFilterControllerProvider];
/// the dialog only offers explicit `Clear all` and `Done` actions.
class HomeCollectionFilterDialog extends ConsumerWidget {
  const HomeCollectionFilterDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(homeCollectionFilterControllerProvider);
    final controller = ref.read(homeCollectionFilterControllerProvider.notifier);
    final categories =
        ref.watch(libraryCategoriesProvider).value ?? const <Category>[];

    return AnimeFilterDialog(
      filters: filters,
      categories: categories,
      keys: _homeFilterDialogKeys,
      onToggleCategory: controller.toggleCategory,
      onSetCategoryMatchMode: controller.setCategoryMatchMode,
      onToggleWatchStatus: controller.toggleWatchStatus,
      onClearFilters: controller.clearFilters,
    );
  }
}

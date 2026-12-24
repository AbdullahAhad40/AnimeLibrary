import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../data/db/database.dart' show Category;
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/repository_exceptions.dart';

final animeFormCategoriesProvider = StreamProvider<List<Category>>((ref) {
  return ref.watch(categoryRepositoryProvider).watchCategories();
});

/// Multi-select category chips used by the Add/Edit anime form.
class CategorySelectionField extends ConsumerWidget {
  const CategorySelectionField({
    super.key,
    required this.selectedCategoryIds,
    required this.onChanged,
    this.enabled = true,
  });

  final Set<int> selectedCategoryIds;
  final ValueChanged<Set<int>> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categories = ref.watch(animeFormCategoriesProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Categories', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        categories.when(
          loading: () => const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
          error: (error, stackTrace) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_messageForError(error)),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => ref.invalidate(animeFormCategoriesProvider),
                child: const Text('Try again'),
              ),
            ],
          ),
          data: (items) {
            if (items.isEmpty) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'No categories yet. Add some in More → Categories',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('open-categories-button'),
                    onPressed: () => context.go(AppRoutes.moreCategories),
                    icon: const Icon(Icons.sell_outlined),
                    label: const Text('Open Categories'),
                  ),
                ],
              );
            }

            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final category in items)
                  FilterChip(
                    key: ValueKey('category-chip-${category.id}'),
                    label: Text(category.name),
                    selected: selectedCategoryIds.contains(category.id),
                    onSelected: enabled
                        ? (selected) {
                            final next = {...selectedCategoryIds};
                            if (selected) {
                              next.add(category.id);
                            } else {
                              next.remove(category.id);
                            }
                            onChanged(next);
                          }
                        : null,
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  String _messageForError(Object error) {
    var rootError = error;
    while (rootError is ProviderException) {
      rootError = rootError.exception;
    }
    if (rootError is RepositoryException) {
      return rootError.message;
    }
    return 'Could not load categories. Please try again.';
  }
}

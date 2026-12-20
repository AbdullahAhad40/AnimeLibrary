import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show Category;
import '../../../data/repositories/category_repository.dart';
import '../../../data/repositories/repository_exceptions.dart';
import 'category_name_dialog.dart';

final categoriesWithAnimeCountsProvider =
    StreamProvider<List<CategoryWithAnimeCount>>((ref) {
      return ref
          .watch(categoryRepositoryProvider)
          .watchCategoriesWithAnimeCounts();
    });

class CategoriesSection extends ConsumerStatefulWidget {
  const CategoriesSection({super.key});

  @override
  ConsumerState<CategoriesSection> createState() => _CategoriesSectionState();
}

class _CategoriesSectionState extends ConsumerState<CategoriesSection> {
  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final colorScheme = Theme.of(context).colorScheme;
    final categories = ref.watch(categoriesWithAnimeCountsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text('Categories', style: textTheme.titleMedium)),
            FilledButton.tonalIcon(
              key: const Key('add-category-button'),
              onPressed: _addCategory,
              icon: const Icon(Icons.add),
              label: const Text('Add category'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Group anime into categories. Drag the handle to change their order.',
          style: textTheme.bodyMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: categories.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
              error: (error, stackTrace) => Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_messageForError(error)),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(categoriesWithAnimeCountsProvider),
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('No categories yet', style: textTheme.titleSmall),
                        const SizedBox(height: 4),
                        Text(
                          'Add a category to start organizing your library.',
                          style: textTheme.bodyMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  buildDefaultDragHandles: false,
                  itemCount: items.length,
                  onReorderItem: _onReorderItem,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final category = item.category;
                    return ListTile(
                      key: ValueKey('category-${category.id}'),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                      ),
                      title: Text(category.name),
                      subtitle: Text(_animeCountLabel(item.animeCount)),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Rename ${category.name}',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _renameCategory(category),
                          ),
                          IconButton(
                            tooltip: 'Delete ${category.name}',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => _deleteCategory(category),
                          ),
                          Tooltip(
                            message: 'Drag to reorder',
                            child: ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  Icons.drag_handle,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _addCategory() async {
    final name = await showCategoryNameDialog(
      context,
      title: 'Add category',
      confirmLabel: 'Add',
    );
    if (name == null || !mounted) {
      return;
    }

    try {
      await ref.read(categoryRepositoryProvider).createCategory(name);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not create the category. Please try again.');
      }
    }
  }

  Future<void> _renameCategory(Category category) async {
    final name = await showCategoryNameDialog(
      context,
      title: 'Rename category',
      confirmLabel: 'Rename',
      initialName: category.name,
    );
    if (name == null || !mounted) {
      return;
    }

    try {
      await ref
          .read(categoryRepositoryProvider)
          .renameCategory(category.id, name);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not rename the category. Please try again.');
      }
    }
  }

  Future<void> _deleteCategory(Category category) async {
    final int animeCount;
    try {
      animeCount = await ref
          .read(categoryRepositoryProvider)
          .countAnime(category.id);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
      return;
    } catch (_) {
      if (mounted) {
        _showMessage('Could not check category usage. Please try again.');
      }
      return;
    }
    if (!mounted) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete category?'),
        content: Text(
          'Deleting "${category.name}" will remove it from $animeCount anime. '
          'Anime records are preserved; only their category assignment is '
          'removed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    try {
      await ref.read(categoryRepositoryProvider).deleteCategory(category.id);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not delete the category. Please try again.');
      }
    }
  }

  void _onReorderItem(int oldIndex, int newIndex) {
    final items = ref.read(categoriesWithAnimeCountsProvider).value;
    if (items == null) {
      return;
    }
    if (oldIndex == newIndex) {
      return;
    }

    final reordered = [...items];
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);
    final orderedIds = [for (final item in reordered) item.category.id];
    unawaited(_saveOrder(orderedIds));
  }

  Future<void> _saveOrder(List<int> orderedIds) async {
    try {
      await ref.read(categoryRepositoryProvider).reorderCategories(orderedIds);
    } on RepositoryException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not reorder categories. Please try again.');
      }
    }
  }

  String _animeCountLabel(int count) {
    return '$count anime';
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

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

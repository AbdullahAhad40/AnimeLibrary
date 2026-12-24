import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_layout.dart';
import '../../data/repositories/category_repository.dart';
import '../../data/repositories/repository_exceptions.dart';
import '../settings/widgets/categories_section.dart';

/// Standard genre names offered by the optional Quick add action.
const List<String> quickGenreNames = [
  'Action',
  'Adventure',
  'Comedy',
  'Drama',
  'Fantasy',
  'Horror',
  'Mystery',
  'Romance',
  'Sci-Fi',
  'Slice of Life',
  'Sports',
  'Supernatural',
  'Shonen',
  'Seinen',
  'Isekai',
];

/// Category manager moved from Settings into More.
class CategoriesPage extends ConsumerWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxListWidth),
          child: ListView(
            padding: AppLayout.pageInsets,
            children: [
              Text(
                'Categories appear as options when adding or editing an anime',
                key: const Key('categories-helper'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              const CategoriesSection(),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('quick-add-genres-button'),
                  onPressed: () => _addCommonGenres(context, ref),
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: const Text('Quick add genres'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Creates every missing standard genre, skipping names that already exist.
  Future<void> _addCommonGenres(BuildContext context, WidgetRef ref) async {
    final repository = ref.read(categoryRepositoryProvider);
    var added = 0;
    try {
      final existing = {
        for (final category in await repository.getCategories())
          category.name.toLowerCase(),
      };
      for (final name in quickGenreNames) {
        if (existing.contains(name.toLowerCase())) {
          continue;
        }
        try {
          await repository.createCategory(name);
          added++;
        } on DuplicateCategoryNameException {
          // Already present; nothing to do.
        }
      }
    } on RepositoryException catch (error) {
      if (context.mounted) {
        _showMessage(context, error.message);
      }
      return;
    } catch (_) {
      if (context.mounted) {
        _showMessage(context, 'Could not add genres. Please try again.');
      }
      return;
    }
    if (!context.mounted) {
      return;
    }
    _showMessage(
      context,
      added == 0
          ? 'All common genres are already in your list.'
          : 'Added $added ${added == 1 ? 'genre' : 'genres'}.',
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

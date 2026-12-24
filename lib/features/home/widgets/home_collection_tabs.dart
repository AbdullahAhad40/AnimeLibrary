import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_layout.dart';
import '../../../data/db/database.dart' show HomeTab;

/// Actions available from the Home collection overflow menu.
enum HomeCollectionMenuAction { rename, moveLeft, moveRight, delete }

/// Horizontal row of Home collection tabs with creation, management and
/// selection controls.
class HomeCollectionTabs extends StatelessWidget {
  const HomeCollectionTabs({
    super.key,
    required this.collections,
    required this.selectedCollection,
    required this.isSelecting,
    required this.onSelect,
    required this.onNewCollection,
    required this.onRename,
    required this.onDelete,
    required this.onMoveLeft,
    required this.onMoveRight,
    required this.onStartSelection,
  });

  final List<HomeTab> collections;
  final HomeTab selectedCollection;
  final bool isSelecting;
  final ValueChanged<HomeTab> onSelect;
  final VoidCallback onNewCollection;
  final ValueChanged<HomeTab> onRename;
  final ValueChanged<HomeTab> onDelete;
  final VoidCallback onMoveLeft;
  final VoidCallback onMoveRight;
  final VoidCallback onStartSelection;

  @override
  Widget build(BuildContext context) {
    final isCustom = !selectedCollection.isDefault;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppLayout.pagePadding,
        16,
        AppLayout.pagePadding,
        12,
      ),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              key: const Key('home-collection-tabs'),
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final collection in collections)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _CollectionTab(
                        collection: collection,
                        selected: collection.id == selectedCollection.id,
                        onTap: () => onSelect(collection),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            key: const Key('home-new-collection-button'),
            tooltip: 'New collection',
            onPressed: onNewCollection,
            icon: const Icon(Icons.add_rounded),
          ),
          PopupMenuButton<HomeCollectionMenuAction>(
            key: const Key('home-collection-menu'),
            tooltip: 'Collection actions',
            icon: const Icon(Icons.more_horiz_rounded),
            onSelected: (action) {
              switch (action) {
                case HomeCollectionMenuAction.rename:
                  onRename(selectedCollection);
                case HomeCollectionMenuAction.moveLeft:
                  onMoveLeft();
                case HomeCollectionMenuAction.moveRight:
                  onMoveRight();
                case HomeCollectionMenuAction.delete:
                  onDelete(selectedCollection);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem<HomeCollectionMenuAction>(
                key: Key('home-collection-rename'),
                value: HomeCollectionMenuAction.rename,
                child: _MenuItemContent(
                  icon: Icons.edit_outlined,
                  label: 'Rename',
                ),
              ),
              if (isCustom) ...[
                const PopupMenuItem<HomeCollectionMenuAction>(
                  key: Key('home-collection-move-left'),
                  value: HomeCollectionMenuAction.moveLeft,
                  child: _MenuItemContent(
                    icon: Icons.chevron_left_rounded,
                    label: 'Move left',
                  ),
                ),
                const PopupMenuItem<HomeCollectionMenuAction>(
                  key: Key('home-collection-move-right'),
                  value: HomeCollectionMenuAction.moveRight,
                  child: _MenuItemContent(
                    icon: Icons.chevron_right_rounded,
                    label: 'Move right',
                  ),
                ),
                PopupMenuItem<HomeCollectionMenuAction>(
                  key: const Key('home-collection-delete'),
                  value: HomeCollectionMenuAction.delete,
                  child: _MenuItemContent(
                    icon: Icons.delete_outline_rounded,
                    label: 'Delete',
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
            ],
          ),
          if (!isSelecting) ...[
            const SizedBox(width: 8),
            OutlinedButton.icon(
              key: const Key('home-select-button'),
              onPressed: onStartSelection,
              icon: const Icon(Icons.checklist_rounded, size: 18),
              label: const Text('Select'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CollectionTab extends StatelessWidget {
  const _CollectionTab({
    required this.collection,
    required this.selected,
    required this.onTap,
  });

  final HomeTab collection;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final foreground = selected
        ? colorScheme.onPrimaryContainer
        : colorScheme.onSurfaceVariant;
    final tabKey = collection.isDefault
        ? const Key('home-collection-tab-default')
        : ValueKey('home-collection-tab-${collection.id}');
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        key: tabKey,
        color: selected
            ? colorScheme.primaryContainer
            : colorScheme.surfaceContainerHigh,
        shape: StadiumBorder(
          side: BorderSide(
            color: selected ? colorScheme.primary : colorScheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (collection.isDefault)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: foreground,
                    ),
                  ),
                Text(
                  collection.name,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuItemContent extends StatelessWidget {
  const _MenuItemContent({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 10),
        Text(label, style: TextStyle(color: color)),
      ],
    );
  }
}

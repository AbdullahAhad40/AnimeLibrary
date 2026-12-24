import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/db/database.dart' show HomeTab;
import '../../../data/repositories/home_collection_repository.dart';
import '../../../data/repositories/repository_exceptions.dart';
import '../home_providers.dart';

/// Shows the create/rename dialog backed by a repository save call.
///
/// Returns the trimmed saved name, or null when the dialog was cancelled.
Future<String?> showCollectionNameDialog(
  BuildContext context, {
  required String title,
  required String initialName,
  required String confirmLabel,
  required Future<void> Function(String name) onSave,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _CollectionNameDialog(
      title: title,
      initialName: initialName,
      confirmLabel: confirmLabel,
      onSave: onSave,
    ),
  );
}

class _CollectionNameDialog extends StatefulWidget {
  const _CollectionNameDialog({
    required this.title,
    required this.initialName,
    required this.confirmLabel,
    required this.onSave,
  });

  final String title;
  final String initialName;
  final String confirmLabel;
  final Future<void> Function(String name) onSave;

  @override
  State<_CollectionNameDialog> createState() => _CollectionNameDialogState();
}

class _CollectionNameDialogState extends State<_CollectionNameDialog> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving) {
      return;
    }
    final name = _controller.text.trim();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(name);
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(name);
    } on RepositoryException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save the collection. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return AlertDialog(
      key: const Key('collection-name-dialog'),
      title: Text(widget.title),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('collection-name-field'),
              controller: _controller,
              autofocus: true,
              enabled: !_saving,
              maxLength: HomeCollectionRepository.maxNameLength,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(labelText: 'Collection name'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _error!,
                  key: const Key('collection-name-error'),
                  style: TextStyle(color: colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('collection-name-cancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(null),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('collection-name-save'),
          onPressed: _saving ? null : _submit,
          child: Text(widget.confirmLabel),
        ),
      ],
    );
  }
}

/// Asks before deleting a custom collection. Returns true when confirmed.
Future<bool> showDeleteCollectionDialog(
  BuildContext context, {
  required String collectionName,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        key: const Key('delete-collection-dialog'),
        title: const Text('Delete collection?'),
        content: Text(
          '"$collectionName" will be deleted and removed from Home. Anime in '
          'it are not deleted from your library or from other collections.',
        ),
        actions: [
          TextButton(
            key: const Key('delete-collection-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('delete-collection-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

/// Shows the Add to collections dialog for [animeIds].
Future<bool> showAssignCollectionsDialog(
  BuildContext context, {
  required List<int> animeIds,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => AssignCollectionsDialog(animeIds: animeIds),
  );
  return result ?? false;
}

/// Lets the user assign or unassign [animeIds] to custom collections with
/// tristate checkboxes. The Default collection is not listed because its
/// membership follows the favourite flag.
class AssignCollectionsDialog extends ConsumerStatefulWidget {
  const AssignCollectionsDialog({super.key, required this.animeIds});

  final List<int> animeIds;

  @override
  ConsumerState<AssignCollectionsDialog> createState() =>
      _AssignCollectionsDialogState();
}

class _AssignCollectionsDialogState
    extends ConsumerState<AssignCollectionsDialog> {
  final Map<int, bool> _overrides = <int, bool>{};
  bool _saving = false;
  String? _error;

  void _toggle(int collectionId, bool currentChecked) {
    setState(() {
      _error = null;
      // Mixed (null) or unchecked -> checked; checked -> unchecked.
      _overrides[collectionId] = !currentChecked;
    });
  }

  int _assignedCount(int collectionId, Map<int, Set<int>> memberships) {
    var count = 0;
    for (final animeId in widget.animeIds) {
      if ((memberships[animeId] ?? const <int>{}).contains(collectionId)) {
        count++;
      }
    }
    return count;
  }

  bool? _baseline(int collectionId, Map<int, Set<int>> memberships) {
    final count = _assignedCount(collectionId, memberships);
    if (count == 0) {
      return false;
    }
    if (count == widget.animeIds.length) {
      return true;
    }
    return null;
  }

  Future<void> _createCollection() async {
    final repository = ref.read(homeCollectionRepositoryProvider);
    await showCollectionNameDialog(
      context,
      title: 'New collection',
      initialName: '',
      confirmLabel: 'Create',
      onSave: (name) async {
        await repository.createCollection(name);
      },
    );
  }

  Future<void> _confirm() async {
    if (_saving) {
      return;
    }
    final collections =
        ref.read(homeCollectionsProvider).value ?? const <HomeTab>[];
    final memberships =
        ref.read(homeMembershipsProvider).value ?? const <int, Set<int>>{};
    final addIds = <int>[];
    final removeIds = <int>[];
    for (final entry in _overrides.entries) {
      final collectionId = entry.key;
      final exists = collections.any(
        (collection) => collection.id == collectionId && !collection.isDefault,
      );
      if (!exists) {
        continue;
      }
      final assignedCount = _assignedCount(collectionId, memberships);
      final baseline = _baseline(collectionId, memberships);
      if (entry.value && baseline != true) {
        addIds.add(collectionId);
      } else if (!entry.value && assignedCount > 0) {
        removeIds.add(collectionId);
      }
    }
    if (addIds.isEmpty && removeIds.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(homeCollectionRepositoryProvider)
          .applyCollectionChanges(
            animeIds: widget.animeIds,
            addCollectionIds: addIds,
            removeCollectionIds: removeIds,
          );
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(true);
    } on RepositoryException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not update collections. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final collections = ref.watch(homeCollectionsProvider).value;
    final memberships = ref.watch(homeMembershipsProvider).value;

    final Widget content;
    if (collections == null || memberships == null) {
      content = const SizedBox(
        height: 80,
        child: Center(child: CircularProgressIndicator()),
      );
    } else {
      final custom = collections
          .where((collection) => !collection.isDefault)
          .toList();
      if (custom.isEmpty) {
        content = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'No custom collections yet. Create one to organise anime on Home.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.tonalIcon(
              key: const Key('assign-create-collection-button'),
              onPressed: _saving ? null : _createCollection,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New collection'),
            ),
          ],
        );
      } else {
        content = Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final collection in custom)
                _buildCollectionTile(collection, memberships),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _error!,
                    style: TextStyle(color: colorScheme.error),
                  ),
                ),
            ],
          ),
        );
      }
    }

    return AlertDialog(
      key: const Key('assign-collections-dialog'),
      title: const Text('Add to collections'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.animeIds.length} anime selected',
              key: const Key('assign-collections-count'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            content,
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('assign-collections-cancel'),
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('assign-collections-confirm'),
          onPressed: _saving ? null : _confirm,
          child: const Text('Apply'),
        ),
      ],
    );
  }

  Widget _buildCollectionTile(
    HomeTab collection,
    Map<int, Set<int>> memberships,
  ) {
    final baseline = _baseline(collection.id, memberships);
    final current = _overrides[collection.id] ?? baseline;
    return CheckboxListTile(
      key: ValueKey('assign-collection-checkbox-${collection.id}'),
      value: current,
      tristate: true,
      onChanged: (_) => _toggle(collection.id, current == true),
      title: Text(collection.name),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
    );
  }
}

/// Asks whether to remove selected anime from Home.
///
/// Returns null on cancel, false for the non-destructive removal, and true
/// when the user also wants to delete the selected anime from the database.
Future<bool?> showRemoveHomeDialog(BuildContext context, {required int count}) {
  return showDialog<bool>(
    context: context,
    builder: (_) => _RemoveHomeDialog(count: count),
  );
}

class _RemoveHomeDialog extends StatefulWidget {
  const _RemoveHomeDialog({required this.count});

  final int count;

  @override
  State<_RemoveHomeDialog> createState() => _RemoveHomeDialogState();
}

class _RemoveHomeDialogState extends State<_RemoveHomeDialog> {
  bool _alsoDelete = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return AlertDialog(
      key: const Key('remove-home-dialog'),
      title: const Text('Remove from Home?'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Selected anime will be unfavourited and removed from all Home '
              'collections. They stay in your Anime library, and your folders '
              'and video files are never changed.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              key: const Key('remove-also-delete-checkbox'),
              value: _alsoDelete,
              onChanged: (value) =>
                  setState(() => _alsoDelete = value ?? false),
              title: const Text('Also delete selected anime from the database'),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
            ),
            if (_alsoDelete)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'You will be asked to confirm the permanent deletion next.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('remove-home-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('remove-home-confirm'),
          onPressed: () => Navigator.of(context).pop(_alsoDelete),
          child: const Text('Remove'),
        ),
      ],
    );
  }
}

/// Final confirmation before deleting selected anime from the database.
Future<bool> showDeleteHomeDatabaseDialog(
  BuildContext context, {
  required int count,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      final colorScheme = Theme.of(dialogContext).colorScheme;
      return AlertDialog(
        key: const Key('delete-home-database-dialog'),
        icon: Icon(Icons.warning_amber_rounded, color: colorScheme.error),
        title: const Text('Delete from the database?'),
        content: Text(
          'This permanently deletes the $count selected anime record(s), their '
          'watch progress and managed posters from the Anime Library database. '
          'It cannot be undone. Original folders and video files are never '
          'changed.',
        ),
        actions: [
          TextButton(
            key: const Key('delete-home-database-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('delete-home-database-confirm'),
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete permanently'),
          ),
        ],
      );
    },
  );
  return confirmed ?? false;
}

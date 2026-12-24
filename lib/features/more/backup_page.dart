import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/bootstrap/app_bootstrap.dart';
import '../../core/services/file_picker_service.dart';
import '../../core/theme/app_layout.dart';
import '../../data/repositories/stats_repository.dart';
import '../../data/services/backup_service.dart';
import '../anime_detail/episode_providers.dart';
import '../home/home_providers.dart';
import '../library/library_providers.dart';
import '../settings/app_settings_provider.dart';
import '../settings/widgets/categories_section.dart';
import '../settings/widgets/storage_fallback_notice.dart';

/// Export and restore the whole `userdata` state as one zip file.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _isBusy = false;
  String? _busyLabel;

  Future<void> _exportBackup() async {
    if (_isBusy) {
      return;
    }
    final directory = await ref
        .read(animeFilePickerProvider)
        .pickDirectory(title: 'Select backup folder');
    if (directory == null || !mounted) {
      return;
    }
    setState(() {
      _isBusy = true;
      _busyLabel = 'Exporting backup…';
    });
    try {
      final result = await ref
          .read(backupServiceProvider)
          .exportBackup(directory);
      if (!mounted) {
        return;
      }
      _showMessage('Backup saved to ${result.filePath}');
    } on BackupException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not save the backup. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _busyLabel = null;
        });
      }
    }
  }

  Future<void> _restoreBackup() async {
    if (_isBusy) {
      return;
    }
    final path = await ref
        .read(animeFilePickerProvider)
        .pickZipFile(title: 'Select backup file');
    if (path == null || !mounted) {
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Restore backup?'),
        content: const Text(
          'This replaces your current library, categories, settings, and '
          'watch progress with the backup. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('restore-confirm-button'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() {
      _isBusy = true;
      _busyLabel = 'Restoring backup…';
    });
    try {
      final result = await ref.read(backupServiceProvider).restoreBackup(path);
      if (!mounted) {
        return;
      }
      _refreshAfterRestore();
      _showMessage(
        'Backup restored: ${result.animeCount} anime and '
        '${result.episodeCount} episodes.',
      );
    } on BackupException catch (error) {
      if (mounted) {
        _showMessage(error.message);
      }
    } catch (_) {
      if (mounted) {
        _showMessage('Could not restore the backup. Please try again.');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _busyLabel = null;
        });
      }
    }
  }

  /// Reloads every provider that caches library or settings data.
  void _refreshAfterRestore() {
    ref.invalidate(appBootstrapProvider);
    ref.invalidate(appSettingsProvider);
    ref.invalidate(storageFallbackNoticeDismissedProvider);
    ref.invalidate(libraryEntriesProvider);
    ref.invalidate(libraryCategoriesProvider);
    ref.invalidate(categoriesWithAnimeCountsProvider);
    ref.invalidate(episodeCountsProvider);
    ref.invalidate(statisticsProvider);
    ref.invalidate(homeCollectionsProvider);
    ref.invalidate(homeMembershipsProvider);
    ref.invalidate(continueWatchingProvider);
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mutedStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxFormWidth),
          child: ListView(
            padding: AppLayout.pageInsets,
            children: [
              Text(
                'Watch progress is included. If your anime folders moved, '
                're-link them and progress is kept.',
                key: const Key('backup-help-text'),
                style: mutedStyle,
              ),
              const SizedBox(height: 20),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Export backup', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Save your library, categories, settings, and watch '
                        'progress as one zip file.',
                        style: mutedStyle,
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const Key('export-backup-button'),
                        onPressed: _isBusy ? null : _exportBackup,
                        icon: const Icon(Icons.download_rounded),
                        label: const Text('Export backup'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Restore backup',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Replace your library and watch progress with a backup '
                        'zip. You will be asked to confirm first.',
                        style: mutedStyle,
                      ),
                      const SizedBox(height: 16),
                      OutlinedButton.icon(
                        key: const Key('restore-backup-button'),
                        onPressed: _isBusy ? null : _restoreBackup,
                        icon: const Icon(Icons.restore_rounded),
                        label: const Text('Restore backup'),
                      ),
                    ],
                  ),
                ),
              ),
              if (_isBusy) ...[
                const SizedBox(height: 20),
                Row(
                  children: [
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        key: Key('backup-progress'),
                        strokeWidth: 2,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(_busyLabel ?? 'Working…', style: mutedStyle),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

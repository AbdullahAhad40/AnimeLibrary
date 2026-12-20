import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/storage/storage_paths_provider.dart';
import '../../../core/theme/app_theme_extensions.dart';
import '../../../data/repositories/repository_exceptions.dart';
import '../../../data/repositories/settings_repository.dart';

final storageFallbackNoticeDismissedProvider = FutureProvider<bool>((ref) {
  return ref.watch(settingsRepositoryProvider).isFallbackNoticeDismissed();
});

/// One-time notice shown when portable storage had to fall back to AppData.
class StorageFallbackNotice extends ConsumerWidget {
  const StorageFallbackNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storagePaths = ref.watch(storagePathsProvider);
    if (!storagePaths.usesAppDataFallback) {
      return const SizedBox.shrink();
    }

    final dismissed = ref.watch(storageFallbackNoticeDismissedProvider);
    return dismissed.when(
      loading: () => const SizedBox.shrink(),
      error: (error, stackTrace) => const SizedBox.shrink(),
      data: (isDismissed) {
        if (isDismissed) {
          return const SizedBox.shrink();
        }

        final theme = Theme.of(context);
        final warningColors =
            theme.extension<AppWarningColors>() ??
            (theme.brightness == Brightness.dark
                ? AppWarningColors.dark
                : AppWarningColors.light);
        final textTheme = theme.textTheme;

        return Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Card(
            color: warningColors.warningContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: warningColors.warning.withValues(alpha: 0.55),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: warningColors.warning,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Local data is stored in AppData',
                          style: textTheme.titleMedium?.copyWith(
                            color: warningColors.onWarningContainer,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'The application folder is not writable, so Anime '
                          'Library is using this folder for its database and '
                          'thumbnails:',
                          style: textTheme.bodyMedium?.copyWith(
                            color: warningColors.onWarningContainer,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          storagePaths.userDataDirectory,
                          style: textTheme.bodySmall?.copyWith(
                            color: warningColors.onWarningContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: () => _dismiss(context, ref),
                            child: const Text('Dismiss'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _dismiss(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(settingsRepositoryProvider).dismissFallbackNotice();
      if (!context.mounted) {
        return;
      }
      ref.invalidate(storageFallbackNoticeDismissedProvider);
    } on RepositoryException catch (error) {
      if (!context.mounted) {
        return;
      }
      _showMessage(context, error.message);
    } catch (_) {
      if (!context.mounted) {
        return;
      }
      _showMessage(context, 'Could not dismiss the notice. Please try again.');
    }
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

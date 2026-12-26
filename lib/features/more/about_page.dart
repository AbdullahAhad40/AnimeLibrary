import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/storage/storage_paths_provider.dart';
import '../../core/theme/app_layout.dart';
import '../../shared/widgets/app_brand_mark.dart';
import 'app_version.dart';

/// Version and data-folder information.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final version = ref.watch(appVersionProvider).value ?? fallbackAppVersion;
    final storagePaths = ref.watch(storagePathsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxListWidth),
          child: ListView(
            padding: AppLayout.pageInsets,
            children: [
              const Center(child: AppFullLogo(width: 180)),
              const SizedBox(height: 16),
              Text(
                'Anime Library',
                textAlign: TextAlign.center,
                style: theme.textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(
                'Version $version',
                key: const Key('about-version'),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 24),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Data folder', style: theme.textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Your library database, watch progress, and thumbnails '
                        'are stored in this folder.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        storagePaths.userDataDirectory,
                        key: const Key('about-data-folder'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  key: const Key('about-licenses'),
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('Open source licenses'),
                  subtitle: const Text(
                    'Licenses for bundled fonts and packages.',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'Anime Library',
                    applicationVersion: version,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'A local-first Windows app for cataloging anime folders, '
                'tracking episodes, and watching your videos.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

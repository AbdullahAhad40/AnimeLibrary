import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_layout.dart';
import '../../shared/widgets/app_brand_mark.dart';
import 'app_version.dart';

/// Landing page of the More destination: categories, statistics, backup,
/// settings, and about.
class MorePage extends ConsumerWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final version = ref.watch(appVersionProvider).value ?? fallbackAppVersion;

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppLayout.maxListWidth),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppLayout.pagePadding,
              AppLayout.pagePadding,
              AppLayout.pagePadding,
              32,
            ),
            children: [
              const Center(
                child: AppFullLogo(key: Key('more-logo'), width: 140),
              ),
              const SizedBox(height: 12),
              Center(
                child: Text(
                  'アニメライブラリ  v$version',
                  key: const Key('more-version'),
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: AppLayout.sectionGap),
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      key: const Key('more-row-categories'),
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.sell_outlined),
                      title: const Text('Categories'),
                      subtitle: const Text('Genres and custom'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.moreCategories),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('more-row-stats'),
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.bar_chart_rounded),
                      title: const Text('Statistics'),
                      subtitle: const Text('Numbers about your library'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.moreStats),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      key: const Key('more-row-backup'),
                      visualDensity: VisualDensity.compact,
                      leading: const Icon(Icons.backup_outlined),
                      title: const Text('Backup & restore'),
                      subtitle: const Text('Export or import zip'),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.moreBackup),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppLayout.itemGap),
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const Key('more-row-settings'),
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('Settings'),
                  subtitle: const Text('Theme, library, tracking'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(AppRoutes.moreSettings),
                ),
              ),
              const SizedBox(height: AppLayout.itemGap),
              Card(
                clipBehavior: Clip.antiAlias,
                child: ListTile(
                  key: const Key('more-row-about'),
                  visualDensity: VisualDensity.compact,
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('About'),
                  subtitle: const Text('Version, data folder'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(AppRoutes.moreAbout),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

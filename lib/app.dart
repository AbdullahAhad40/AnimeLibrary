import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:material_ui/material_ui.dart';

import 'core/bootstrap/app_bootstrap.dart';
import 'core/router/app_router.dart';
import 'core/storage/storage_paths.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/font_controller.dart';
import 'core/theme/theme_controller.dart';
import 'core/theme/theme_palette_controller.dart';
import 'core/theme/windows_accent_color.dart';
import 'data/repositories/repository_exceptions.dart';
import 'features/settings/app_settings_provider.dart';

/// Root widget of the Anime Library application.
class AnimeLibraryApp extends ConsumerWidget {
  const AnimeLibraryApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bootstrap = ref.watch(appBootstrapProvider);

    return bootstrap.when(
      loading: () => _buildStandaloneApp(
        home: const _StartupLoadingScreen(),
        themeMode: ThemeMode.system,
      ),
      error: (error, stackTrace) => _buildStandaloneApp(
        home: _StartupErrorScreen(message: _startupErrorMessage(error)),
        themeMode: ThemeMode.system,
      ),
      data: (boot) {
        final themeMode = ref.watch(themeModeControllerProvider);
        final palettes = ref.watch(themePaletteControllerProvider);
        final font = ref.watch(appFontControllerProvider);
        final router = ref.watch(routerProvider);
        final settings = ref.watch(appSettingsProvider);
        final useWindowsAccent =
            settings.value?.useWindowsAccent ?? boot.initialUseWindowsAccent;
        final accentColor = useWindowsAccent
            ? ref.watch(windowsAccentColorProvider)
            : null;
        final lightSeedColor = accentColor ?? palettes.light.seed;
        final darkSeedColor = accentColor ?? palettes.dark.seed;
        return MaterialApp.router(
          title: 'Anime Library',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(
            seedColor: lightSeedColor,
            fontFamily: font.family,
            fontFamilyFallback: font.fontFamilyFallback,
          ),
          darkTheme: AppTheme.dark(
            seedColor: darkSeedColor,
            fontFamily: font.family,
            fontFamilyFallback: font.fontFamilyFallback,
          ),
          themeMode: themeMode,
          routerConfig: router,
        );
      },
    );
  }

  static Widget _buildStandaloneApp({
    required Widget home,
    required ThemeMode themeMode,
  }) {
    return MaterialApp(
      title: 'Anime Library',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: home,
    );
  }

  static String _startupErrorMessage(Object error) {
    final rootError = _unwrapError(error);
    if (rootError is StorageException) {
      return rootError.message;
    }
    if (rootError is RepositoryException) {
      return rootError.message;
    }
    return 'Anime Library could not open its local data folder. Check that '
        'the folder is writable, then restart the application.';
  }

  static Object _unwrapError(Object error) {
    var current = error;
    while (current is ProviderException) {
      current = current.exception;
    }
    return current;
  }
}

class _StartupLoadingScreen extends StatelessWidget {
  const _StartupLoadingScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(body: Center(child: CircularProgressIndicator()));
  }
}

class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final textTheme = theme.textTheme;
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 48, color: colorScheme.error),
                const SizedBox(height: 16),
                Text(
                  'Anime Library could not start',
                  style: textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  message,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'Your library data was not changed. Fix the issue above and '
                  'reopen the application.',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

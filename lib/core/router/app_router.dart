import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/anime_detail/anime_detail_page.dart';
import '../../features/anime_form/anime_form_page.dart';
import '../../features/home/home_page.dart';
import '../../features/library/library_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/shell/app_shell.dart';

/// Route paths for the top-level navigation destinations and anime forms.
abstract final class AppRoutes {
  static const String home = '/home';
  static const String anime = '/anime';
  static const String animeNew = '/anime/new';
  static const String settings = '/settings';

  static String animeDetail(int animeId) => '/anime/$animeId';
  static String animeEdit(int animeId) => '/anime/$animeId/edit';
}

/// Provides the application's router.
///
/// Kept in a provider so each [ProviderScope] (including widget tests) owns
/// its own navigation state.
final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppRoutes.home,
    redirect: (context, state) {
      if (state.uri.path == '/') {
        return AppRoutes.home;
      }
      return null;
    },
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomePage(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.anime,
                builder: (context, state) => const LibraryPage(),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => const AnimeFormPage.create(),
                  ),
                  GoRoute(
                    path: ':animeId/edit',
                    builder: (context, state) => AnimeFormPage.edit(
                      animeId:
                          int.tryParse(state.pathParameters['animeId'] ?? '') ??
                          -1,
                    ),
                  ),
                  // Declared after `new` and `:animeId/edit` so `/anime/new`
                  // is never captured as an anime id.
                  GoRoute(
                    path: ':animeId',
                    builder: (context, state) => AnimeDetailPage(
                      animeId: int.tryParse(
                        state.pathParameters['animeId'] ?? '',
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.settings,
                builder: (context, state) => const SettingsPage(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(router.dispose);
  return router;
});

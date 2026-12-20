# Anime Library

A local-first Windows desktop app that catalogs anime folders scattered across
your drives into one searchable poster library. The app stores its own records
and thumbnails; it never moves, renames, or deletes your anime files.

> Status: Phase 1 (theme and navigation shell) is complete. Database, library
> grid, anime CRUD, folder scanning, AniList autofill, and backup/restore are
> planned for later phases.

## Tech stack

- Flutter 3.50.3 / Dart 3.14.3 targeting Windows desktop only
- Material 3 via `material_ui` (the current official Flutter Material library)
- `flutter_riverpod` 3.x for state management
- `go_router` for navigation with `StatefulShellRoute.indexedStack`
- `window_manager` for native window sizing, centering, and title

## Phase 1 features

- AMOLED dark theme (pure `#000000` surfaces) and Porcelain light theme
  (`#F7F5F0` background), both derived from a cyan seed color
- System / Light / Dark theme modes, switchable from Settings (kept in memory
  until the database-backed settings arrive in Phase 2)
- Collapsible `NavigationRail` with Home, Anime, and Settings destinations
- Placeholder pages built with a reusable `EmptyState` widget
- Warning color `ThemeExtension` ready for missing-folder states
- Window opens centered at 1280 x 720 with a 900 x 600 minimum size and the
  title "Anime Library"

## Getting started

Requirements:

- Flutter 3.50+ with Windows desktop enabled
- Visual Studio with the "Desktop development with C++" workload

Commands:

```powershell
flutter pub get
flutter run -d windows
flutter analyze
flutter test
```

## Project structure

```
lib/
├─ main.dart                     # Window setup, ProviderScope, app bootstrap
├─ app.dart                      # MaterialApp.router, themes, theme mode
├─ core/
│  ├─ router/app_router.dart     # GoRouter + StatefulShellRoute
│  └─ theme/                     # AppTheme, AMOLED, Porcelain, warning
│                                # extension, theme mode controller
├─ features/
│  ├─ shell/app_shell.dart       # Collapsible NavigationRail shell
│  ├─ home/home_page.dart        # Placeholder Home page
│  ├─ library/library_page.dart  # Placeholder Anime page
│  └─ settings/settings_page.dart # Theme selector + placeholder Settings
└─ shared/
   └─ widgets/empty_state.dart   # Reusable empty state
```

## Documentation

- [Project specification](docs/PROJECT_SPECIFICATION.md)
- [Development roadmap](docs/DEVELOPMENT_ROADMAP.md)

## Data and privacy

All user data (SQLite database, thumbnails, backups) will live under a
`userdata/` folder next to the application executable, with an AppData fallback
for read-only install locations. Phase 1 does not create any persistent data.

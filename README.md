# Anime Library

A local-first Windows desktop app that catalogs anime folders scattered across
your drives into one searchable poster library. The app stores its own records
and thumbnails; it never moves, renames, or deletes your anime files.

> Status: Phase 2 (database architecture and category management) is complete.
> The library grid, anime registration UI, folder scanning, video counting,
> Home tab management, AniList autofill, and backup/restore are planned for
> later phases.

## Tech stack

- Flutter 3.50.3 / Dart 3.14.3 targeting Windows desktop only
- Material 3 via `material_ui` (the current official Flutter Material library)
- `flutter_riverpod` 3.x for state management
- `go_router` for navigation with `StatefulShellRoute.indexedStack`
- `window_manager` for native window sizing, centering, and title
- `drift` + `sqlite3` (SQLite native assets) for local persistence
- `path` for portable path handling
- `drift_dev` + `build_runner` for code generation

## Features

### Phase 1 foundation

- AMOLED dark theme (pure `#000000` surfaces) and Porcelain light theme
  (`#F7F5F0` background), both derived from a cyan seed color
- System / Light / Dark theme modes, selectable from Settings
- Collapsible `NavigationRail` with Home, Anime, and Settings destinations
- Placeholder Home and Anime pages built with a reusable `EmptyState` widget
- Warning color `ThemeExtension` used by the storage fallback notice
- Window opens centered at 1280 x 720 with a 900 x 600 minimum size and the
  title "Anime Library"

### Phase 2 database and categories

- Shared Drift database (`library.sqlite`) with schema version 1, migrations
  (`onCreate`, `onUpgrade`, `beforeOpen`), and foreign keys enabled on every
  connection
- Production connections use `NativeDatabase.createInBackground`
- Complete schema with `anime`, `category`, `anime_category`, `home_tab`,
  `anime_home_tab`, and `setting` tables
- Portable storage resolution with directory creation, writability probing,
  typed storage errors, and a one-time AppData fallback notice in Settings
- Theme selection is persisted in the `setting` table and survives restarts
- Category management in Settings: list, add, rename, delete with associated
  anime counts and preservation wording, and drag-and-drop reordering
- Repository layer with typed domain exceptions for categories, minimal anime
  data operations, and settings
- Startup errors for storage or database initialization show a small readable
  error screen instead of crashing

## Database architecture

The schema is defined as Drift Dart tables in `lib/data/db/tables.dart`:

- `anime` — integer primary key; title, absolute `folder_path`, relative
  `thumbnail_path`, optional metadata, validated `watch_status`
  (`none`, `watching`, `completed`, `dropped`), favourite flag, nullable
  `video_count` (distinct from `0`), `last_scanned_at`, and UTC timestamps
- `category` and `home_tab` — integer primary key, case-insensitive unique
  `name` (`COLLATE NOCASE`), and `sort_order`
- `anime_category` and `anime_home_tab` — composite primary keys with foreign
  keys that cascade when an anime is deleted; deleting a category or Home tab
  removes only its relationship rows
- `setting` — key/value store used for the theme mode and fallback notice
  dismissal

DateTime columns are stored as ISO-8601 text in UTC. Indexes exist on the anime
title (case-insensitive) and favourite flag. The schema baseline snapshot is
checked in at `drift_schemas/app_database/drift_schema_v1.json`.

Key modules:

- `lib/data/db/database.dart` — `AppDatabase` and migration strategy
- `lib/data/db/database_connection.dart` — background SQLite connection
- `lib/data/db/database_provider.dart` — single shared database provider with
  disposal
- `lib/data/repositories/` — `CategoryRepository`, `SettingsRepository`,
  `AnimeRepository`, and typed exceptions

## Storage locations

Portable data lives in a `userdata/` folder containing `library.sqlite` and
`thumbnails/`.

Resolution order:

1. Explicit `ANIME_LIBRARY_DATA_DIR` override (if set). This is strict: if the
   folder cannot be created or written to, the app shows an error and never
   silently falls back.
2. In debug builds (when running from the project, e.g. `flutter run`), the
   project working directory's `userdata/` folder is used. This avoids writing
   the database under `build/`.
3. In release builds, `userdata/` next to `anime_library.exe` is used.
4. If the executable directory is unavailable or not writable, the app falls
   back to `%APPDATA%/AnimeLibrary/userdata/` and shows a one-time notice in
   Settings. Dismissing the notice is stored in the `setting` table.

`/userdata/` is ignored by Git. Tests use in-memory or temporary databases and
injected paths; they never touch real AppData or the user's actual data folder.

### Configuring `ANIME_LIBRARY_DATA_DIR`

Pass an environment variable when launching from a terminal:

```powershell
$env:ANIME_LIBRARY_DATA_DIR = 'D:\AnimeLibraryData'
flutter run -d windows
```

Or bake it in at build/run time with a Dart define:

```powershell
flutter run -d windows --dart-define=ANIME_LIBRARY_DATA_DIR=D:\AnimeLibraryData
```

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

## Drift code generation

Generated database code lives in `lib/data/db/database.g.dart` and should be
regenerated after changing tables or database configuration (see `build.yaml`):

```powershell
dart run build_runner build
```

After intentional schema changes, update the migration baseline snapshot with:

```powershell
dart run drift_dev make-migrations
```

## Running tests

Run the complete suite with:

```powershell
flutter test
```

The tests cover storage path resolution and fallback, database schema and
constraints, repositories, persistence across reconnects, Settings category UI,
theme persistence, the fallback notice, and the Phase 1 navigation/themes.

## Project structure

```
lib/
├─ main.dart                        # Window setup, ProviderScope, app bootstrap
├─ app.dart                         # Startup loading/error states, router, themes
├─ core/
│  ├─ bootstrap/app_bootstrap.dart  # Storage/DB initialization + initial theme
│  ├─ router/app_router.dart        # GoRouter + StatefulShellRoute
│  ├─ storage/                      # StoragePaths resolver and provider
│  └─ theme/                        # AppTheme, AMOLED, Porcelain, warning
│                                   # extension, theme mode controller
├─ data/
│  ├─ db/                           # Drift tables, AppDatabase, connection,
│  │                                # providers, generated database.g.dart
│  └─ repositories/                 # Category, Settings, Anime repositories
│                                   # and domain exceptions
├─ features/
│  ├─ shell/app_shell.dart          # Collapsible NavigationRail shell
│  ├─ home/home_page.dart           # Placeholder Home page
│  ├─ library/library_page.dart     # Placeholder Anime page
│  └─ settings/                     # Theme selector, categories section,
│                                   # dialogs, fallback notice
└─ shared/
   └─ widgets/empty_state.dart      # Reusable empty state
```

## Documentation

- [Project specification](docs/PROJECT_SPECIFICATION.md)
- [Development roadmap](docs/DEVELOPMENT_ROADMAP.md)

## Data and privacy

All user data (SQLite database, thumbnails, and future backups) lives under the
resolved `userdata/` folder, with the AppData fallback for read-only install
locations. Anime record insert/update/delete and category associations are
implemented in the data layer only; folder scanning, video counting, and
thumbnail copying are not yet implemented.

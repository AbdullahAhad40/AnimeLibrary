# Anime Library

A local-first Windows desktop app that catalogs anime folders scattered across
your drives into one searchable poster library. The app stores its own records
and thumbnails; it never moves, renames, or deletes your anime files.

> Status: Phase 3 (anime registration and management) is complete. The library
> poster grid, folder scanning, video counting, Home tab management, AniList
> autofill, and backup/restore are planned for later phases.

## Tech stack

- Flutter 3.50.3 / Dart 3.14.3 targeting Windows desktop only
- Material 3 via `material_ui` (the current official Flutter Material library)
- `flutter_riverpod` 3.x for state management
- `go_router` for navigation with `StatefulShellRoute.indexedStack`
- `window_manager` for native window sizing, centering, and title
- `drift` + `sqlite3` (SQLite native assets) for local persistence
- `path` for portable path handling
- `win32` + `ffi` for the native Windows folder/file picker dialog
  (see [File picker implementation](#file-picker-implementation))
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

### Phase 3 anime registration and management

- Minimal Anime management list (temporary Phase 3 surface until the Phase 4
  poster grid): Add anime FAB, record rows with watch status, favourite
  indicator, and categories, plus Edit and Delete actions, live-updating
  through a Drift stream
- Full-page Add/Edit form at `/anime/new` and `/anime/:animeId/edit` with
  title, folder path (with native folder browse), poster (with native image
  browse and 2:3 preview), category multi-select, watch status, current/total
  episodes, description, and favourite switch
- Field validation for required title, absolute existing folder, non-negative
  whole-number episodes, and JPG/JPEG/PNG/WebP posters; `episode_current` may
  exceed `episode_total`; duplicate folder paths show a non-blocking warning
- Poster files are copied as-is (byte-identical, no downscaling or re-encoding)
  into `userdata/thumbnails/` as `<animeId>_<random6>.<ext>`; the database
  stores only `thumbnails/<file name>`
- Poster lifecycle safety: copy and database changes happen in one transaction,
  newly copied files are removed if persistence fails, and existing managed
  posters are deleted only after the database update commits
- Delete confirmation clearly states that only the library record and copied
  poster are removed; original anime folders and files are never touched
- Missing existing posters show a placeholder notice instead of crashing;
  saving without a new image leaves the record unchanged, and selecting a new
  image repairs it
- Video scanning remains deferred to Phase 5: new records keep `video_count` and
  `last_scanned_at` as `NULL`, and edits preserve any existing values
- Branding derived from the original `docs/` SVGs: multi-resolution Windows
  app icon, native window title `Anime Library`, compact sidebar brand mark
  (collapsed icon, expanded icon + `Anime Library` text), and the full logo on
  the Home page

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
  `AnimeRepository` (including reactive listing, duplicate-folder lookup, and
  transactional anime + category saves), and typed exceptions
- `lib/data/services/` — `ThumbnailStorageService` (managed poster copy and
  delete) and `AnimeManagementService` (validated create/update/delete with
  poster lifecycle orchestration)
- `lib/core/services/file_picker_service.dart` — injectable folder/image picker
  interface and Windows implementation
- `lib/features/anime_form/` — Add/Edit form page, form data/validation helpers,
  poster picker field, and category selection field
- `lib/shared/widgets/app_brand_mark.dart` — compact brand mark and full logo
  widgets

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
theme persistence, the fallback notice, Phase 1 navigation/themes, Phase 3
poster storage and management services (including database-failure rollback and
poster-replacement failure paths), the Anime management list, the Add/Edit form,
branding, and a file-backed integration flow across database restarts.

Additional verification commands:

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build windows --debug
flutter build windows --release
```

## File picker implementation

The Add/Edit form uses a native Windows common-item dialog through `win32` and
`ffi` instead of the `file_picker` plugin. The plugin relies on a Windows
symlink for its `windows/flutter/ephemeral/.plugin_symlinks` entry, which fails
on Windows without Developer Mode enabled. The injectable `AnimeFilePicker`
abstraction keeps the picker fakeable in widget tests; the real dialog is only
invoked in the running Windows app.

## Project structure

```
assets/
└─ branding/                        # Rasterized icon/logo derived from docs/ SVGs
lib/
├─ main.dart                        # Window setup, ProviderScope, app bootstrap
├─ app.dart                         # Startup loading/error states, router, themes
├─ core/
│  ├─ bootstrap/app_bootstrap.dart  # Storage/DB initialization + initial theme
│  ├─ router/app_router.dart        # GoRouter + StatefulShellRoute + anime routes
│  ├─ services/file_picker_service.dart # Injectable folder/image picker
│  ├─ storage/                      # StoragePaths resolver and provider
│  └─ theme/                        # AppTheme, AMOLED, Porcelain, warning
│                                   # extension, theme mode controller
├─ data/
│  ├─ db/                           # Drift tables, AppDatabase, connection,
│  │                                # providers, generated database.g.dart
│  ├─ repositories/                 # Category, Settings, Anime repositories
│  │                                # and domain exceptions
│  └─ services/                     # Thumbnail storage and anime management
├─ features/
│  ├─ shell/app_shell.dart          # Collapsible NavigationRail shell + brand
│  ├─ home/home_page.dart           # Home placeholder with full logo
│  ├─ library/library_page.dart     # Phase 3 anime management list
│  ├─ anime_form/                   # Add/Edit anime form, data, and fields
│  └─ settings/                     # Theme selector, categories section,
│                                   # dialogs, fallback notice
└─ shared/
   └─ widgets/                      # EmptyState, AppBrandMark / AppFullLogo
```

## Documentation

- [Project specification](docs/PROJECT_SPECIFICATION.md)
- [Development roadmap](docs/DEVELOPMENT_ROADMAP.md)
- [Phase 3 plan](docs/PHASE3_PLAN.md)

## Data and privacy

All user data (SQLite database, thumbnails, and future backups) lives under the
resolved `userdata/` folder, with the AppData fallback for read-only install
locations. Anime records and their copied posters are managed entirely inside
`userdata/`; original anime folders and selected source image files are only
read, never modified, moved, renamed, or deleted. Folder scanning, video
counting, and Explorer integration remain deferred to Phase 5.

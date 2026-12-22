# Phase 5 Plan — Anime Details, Folder Scanning and Explorer Integration

> Status: **Proposed — awaiting review and approval.**
> This document is the output of Phase 5 reconnaissance and planning only. No application code,
> tests, configuration, or existing documentation were modified; no commits or pushes were made.
> Implementation must not begin until this plan is approved.

Project: `J:\AnimeLibrary`
Specification: `docs/PROJECT_SPECIFICATION.md` (§5, §6.3–§6.5, §9, §10, §13)
Roadmap: `docs/DEVELOPMENT_ROADMAP.md` (Phase 5 = "Anime details, folder scanning and Explorer
integration")

---

## 1. Current architecture findings

### 1.1 Git and repository state at planning time

| Item | Value |
|---|---|
| Current directory / repository root | `J:\AnimeLibrary` |
| Branch | `Working` |
| HEAD | `7e924dd05ea7dae0700ac77a56905499552f26af` |
| Latest commit | `7e924dd` — `feat: implement Phase 4 library interface and filtering` (AbdullahAhad40, 2026-12-21 12:14:57 +0600) |
| Remote | `origin` = `https://github.com/AbdullahAhad40/AnimeLibrary.git` |
| Tracking | `Working` tracks `origin/Working`; `origin/Working` = `7e924dd05ea7dae0700ac77a56905499552f26af` |
| Ahead / behind after `git fetch origin` | `0` ahead / `0` behind (in sync) |
| Working tree (`git status --porcelain=v1 -b`) | `## Working...origin/Working` — no staged, unstaged, or untracked files |
| `git diff --check` | No output, exit code 0 |
| `git diff --stat` / `git diff --cached --stat` | Empty (no changes) |
| Phase 4 status | **Committed** in `7e924dd` (30 files, +5115 / −236), including the manual logo replacement (`assets/branding/anime_library_icon.png`, `assets/branding/anime_library_logo.png`). No uncommitted Phase 4 changes exist. |

Commit history: `c60f6a0` (master init) → `17a9e2d` (Phase 1) → `372d981` (Phase 2) → `ab5fa09`
(Phase 3) → `7e924dd` (Phase 4). The only working-tree change produced by this planning task is
the new untracked file `docs/PHASE5_PLAN.md`.

### 1.2 Database and Drift schema

- `lib/data/db/database.dart`: Drift `AppDatabase`, `schemaVersion => 1`, empty `onUpgrade`
  placeholder, `PRAGMA foreign_keys = ON`, `ensureInitialized()`. Dates stored as UTC text.
- `lib/data/db/tables.dart` — `AnimeTable` already contains **every column Phase 5 needs**:
  - `id`, `title`, `folderPath`, `thumbnailPath` (nullable), `description`,
    `episodeCurrent`, `episodeTotal`, `watchStatus` (check: `none`/`watching`/`completed`/`dropped`),
    `isFavorite`, `videoCount` (nullable int), `lastScannedAt` (nullable DateTime),
    `createdAt`, `updatedAt`.
  - Indexes: `idx_anime_title`, `idx_anime_favorite`.
  - Related tables: `CategoryTable`, `AnimeCategoryTable` (cascade), `HomeTabTable`,
    `AnimeHomeTabTable`, `SettingTable`.
- `video_count` is nullable: `NULL` means "never scanned", `0` means "scan found no videos".
  Both states are already asserted by `test/data/db/database_schema_test.dart`.
- **Conclusion: no schema migration, no `build_runner` schema changes are required.** The schema
  version stays `1` and `drift_schema_v1.json` is untouched.

### 1.3 Repository layer

`lib/data/repositories/anime_repository.dart` — `AnimeRepository` (provider `animeRepositoryProvider`):

| Method | Notes |
|---|---|
| `insertAnime(...)` | Low-level insert (used by tests and seeding). |
| `getAnimeById(int animeId)` | Returns `AnimeRecord?`. |
| `getAllAnime()` / `watchAllAnime()` | List/stream of `AnimeRecord`. |
| `watchLibraryEntries()` | LEFT OUTER JOIN of anime + category links, returns `Stream<List<AnimeLibraryEntry>>` (`AnimeLibraryEntry { anime, categoryIds }`), wrapped by `_guardStream` so Drift errors surface as `PersistenceException`. |
| `findAnimeByFolderPath(path, {excludingAnimeId})` | Case-insensitive normalized folder lookup; used for duplicate warnings. |
| `createAnimeWithCategories(...)` | Transactional create + category links + optional `posterWriter`. Scanner fields left `NULL`. |
| `updateAnimeWithCategories(...)` | Transactional update; currently **preserves** `video_count`/`last_scanned_at`/`created_at`; handles poster replace/remove; bumps `updated_at`. |
| `updateAnime(AnimeRecord)` | Full-record update (used by tests and future tooling); bumps `updated_at`. |
| `deleteAnime(int animeId)` | Throws `AnimeNotFoundException` if 0 rows. |
| `setCategoriesForAnime(...)` / `getCategoriesForAnime(...)` | Category link management. |

- Validation helpers: `_validateTitle`, `_validateFolderPath` (`p.normalize`, absolute, non-empty),
  `_validateThumbnailPath`, `_validateWatchStatus`, `_validateEpisodeCount`.
- Error model (`lib/data/repositories/repository_exceptions.dart`): `RepositoryException`
  (`message`, optional `cause`) with subclasses `ValidationException`,
  `DuplicateCategoryNameException`, `CategoryNotFoundException`,
  `AnimeNotFoundException` ("The selected anime no longer exists."), `PersistenceException`.
  Presentation unwraps Riverpod's `ProviderException` and displays `message`.

### 1.4 Services and storage

- `lib/data/services/anime_management_service.dart` — `AnimeManagementService`:
  `createAnime`, `updateAnime`, `deleteAnime`, `findDuplicateFolder(path, {excludingAnimeId})`,
  `_prepareInput` (trims title, validates absolute folder, validates **synchronous**
  `_isExistingDirectory` wrapped so IO errors become `PersistenceException`, validates episodes,
  watch status, poster exclusivity, trims description), poster-copy-in-transaction, cleanup of the
  new poster on failure, deletion of the previous managed poster only after commit.
  Provider: `animeManagementServiceProvider`.
- `lib/data/services/thumbnail_storage_service.dart` — managed posters under
  `<appData>/thumbnails/<animeId>_<random>.<ext>`; `copyPoster` / `deletePoster`; original folders
  and source images are never touched.
- `lib/core/storage/storage_paths.dart` — `StoragePaths.thumbnailFilePath(relativePath)` resolves
  a stored relative poster path; `storagePathsProvider` supplies paths (overridden in tests).
- `lib/core/services/file_picker_service.dart` — `AnimeFilePicker` (`pickDirectory`,
  `pickImageFile`) with `WindowsAnimeFilePicker` (COM `IFileOpenDialog` inside `Isolate.run`,
  `FOS_PICKFOLDERS | FOS_FILEMUSTEXIST`), provider `animeFilePickerProvider`.

### 1.5 Folder-status checking architecture (Phase 4, to be reused)

`lib/data/services/folder_status_service.dart`:

- `enum FolderAvailability { exists, missing, unknown }` (three-state model: `missing` only for a
  definitively absent path under an accessible drive root; disconnected drives and errors map to
  `unknown`).
- `normalizeFolderStatusPath(String path)`.
- `WindowsFolderStatusProbe` — Win32 `GetFileAttributesW` via `win32`/`ffi`, verifies the drive
  root is reachable before reporting `missing`, caches root availability.
- `IsolateFolderStatusBatchRunner` — one long-lived worker isolate, probes one path at a time,
  10 s deadline with `isolate.kill(priority: Isolate.immediate)` + await exit, exit-port listener
  with 20 ms grace timer, result/done message protocol, injectable `FolderWorkerEntry`.
- `WindowsFolderStatusService` — normalizes/dedupes paths, fills unchecked entries as `unknown`.
- `FolderStatusService` interface + `folderStatusServiceProvider`.

`lib/features/library/library_providers.dart` — `FolderAvailabilityController`
(`folderAvailabilityProvider`): deferred `_updatePaths` driven by `libraryEntriesProvider`,
single-flight `refresh()` with at most one coalesced follow-up, last-snapshot retention,
`isChecking`, `hasCompletedCheck`, `unknownCount`.

### 1.6 Library UI, providers, controller

- `libraryEntriesProvider` (`StreamProvider<List<AnimeLibraryEntry>>`),
  `libraryCategoriesProvider` (`StreamProvider<List<Category>>`).
- `LibraryFilterController` / `LibrarySortController` (search, categories, match mode, watch
  statuses, favourites, no-episodes, missing-folder; sort persisted via `SettingsRepository`).
- `lib/features/library/library_page.dart`:
  - Toolbar/grid/responsive column count/no-results/empty/loading/error precedence.
  - `_openEdit(context, id)` pushes `AppRoutes.animeEdit(id)` and shows `Anime updated.` when the
    form returns `true`.
  - Poster grid builds `AnimePosterCard` with `onOpen` and `onEdit` **both** currently calling
    `_openEdit`, `onDelete: () => _confirmDelete(context, anime)`.
  - `_confirmDelete`: dialog title `Delete anime?`, content `Remove "<title>" from your library?`
    followed by `Only removes it from the library. Your files are not deleted. The library's copied
    poster is also removed, while the original anime folder and its files remain untouched.`,
    buttons `Cancel` / `Delete` (key `confirm-delete-anime-button`); on success
    `Anime removed from library.`; `RepositoryException.message` on failure; generic fallback.
  - `_posterPathFor` wraps `storagePaths.thumbnailFilePath` in try/catch → `null` (placeholder).
  - `_folderStatusFor` maps normalized path → `FolderAvailability`.
  - `_messageForError` unwraps `ProviderException`.
- `lib/shared/widgets/anime_poster_card.dart` — `AnimePosterCard(anime, posterPath,
  folderAvailability, onOpen, onEdit, onDelete)`:
  - 2:3 poster, `Image.file` wrapped in `ResizeImage(width: 400)`, toned first-letter placeholder
    (key `poster-placeholder-<id>`), favourite/watch/no-episodes/missing badges
    (`no-episodes-chip-<id>` when `videoCount == 0`, `missing-folder-chip-<id>` when
    `folderAvailability == FolderAvailability.missing`), overflow menu Edit/Delete,
    hover/focus scale, semantics.
  - Note: the card currently shows the "No episodes" badge whenever `videoCount == 0`, even when
    the folder is missing. The specification ("Do not mark it 'No episodes' in this state") is not
    yet honoured on the card — a small Phase 5 fix.
- `lib/features/library/widgets/library_filter_dialog.dart` — the no-episodes switch subtitle
  currently reads "Only anime with a completed scan can match. Scanning arrives in Phase 5." and
  should be updated to reflect that scanning now exists.

### 1.7 Registration / edit form

`lib/features/anime_form/anime_form_page.dart` (`AnimeFormPage.create` / `AnimeFormPage.edit`):

- Loads record + categories, validates the form (`AnimeFormData` → `AnimeSaveInput`), calls
  `AnimeManagementService.createAnime` / `updateAnime`, then `_leave(saved: true)` which pops with
  `true` when possible, otherwise `context.go(AppRoutes.anime)`.
- `_save()` currently discards the returned `AnimeRecord` — Phase 5 needs the saved record (id +
  folder path) to request a background scan after save.
- Handles duplicate-folder warning via `findDuplicateFolder(path, excludingAnimeId: ...)`,
  not-found state on edit, and error snackbars (unwrapped `RepositoryException.message`).

### 1.8 Navigation and shell

`lib/core/router/app_router.dart`:

- `AppRoutes`: `home = '/home'`, `anime = '/anime'`, `animeNew = '/anime/new'`,
  `settings = '/settings'`, `animeEdit(id) => '/anime/$id/edit'`.
- `routerProvider`: `StatefulShellRoute.indexedStack` with Home, Anime, Settings branches.
  Anime branch: `GoRoute('/anime')` → `LibraryPage` with children `new` and `:animeId/edit`.
- Child routes of `/anime` render inside the shell (navigation rail remains visible), same as the
  existing form routes. `AppShell` is the layout wrapper.

### 1.9 Windows platform integration

- `windows/runner/*` is the stock Flutter Windows runner; **no custom native code or method
  channels are registered** (`windows/flutter/generated_plugin_registrant.cc` is empty of
  Phase-specific plugins).
- All native integration is done from Dart: `win32` + `ffi` for `GetFileAttributesW` and COM
  `IFileOpenDialog` (`Isolate.run`), `window_manager` for the window, `path` for path handling.
- No `url_launcher`, `file_picker` plugin, `image`, or `intl` dependencies in `pubspec.yaml`.

### 1.10 Tests and helpers

- Helpers (`test/helpers/`): `pump_test_app.dart` (overrides `databaseProvider`,
  `storagePathsProvider`, `folderStatusServiceProvider` with `defaultTestFolderStatusService`,
  plus optional `overrides`), `test_database.dart` (in-memory `createTestDatabase()`),
  `test_storage.dart`, `sync_thumbnail_storage.dart` (synchronous `ThumbnailStorageService` for
  fake-async widget tests), `fake_folder_status_service.dart` (incl.
  `ControlledFolderStatusService`), `fake_file_picker.dart`.
- Important harness constraint: widget tests run in fake-async; real `dart:io` async calls
  (real isolates, real file listing futures) can stall. Existing services therefore keep sync
  filesystem checks on the UI path (`_isExistingDirectory` uses `isDirectorySync`) and use
  `SyncThumbnailStorage`. Phase 5 must inject **fake scan and explorer services** into widget tests.
- Existing suites: `test/data/db/database_schema_test.dart` (exact schema v1 assertions),
  `test/data/repositories/anime_repository_test.dart`,
  `test/data/services/anime_management_service_test.dart`,
  `test/data/services/folder_status_service_test.dart`,
  `test/features/anime_form/anime_form_page_test.dart` (asserts `videoCount`/`lastScannedAt` stay
  `NULL` after Add, and that Edit preserves scanner fields when the folder is unchanged),
  `test/features/anime_form/anime_management_flow_test.dart` (file-backed restart, schema version
  1, scanner field preservation, rollback via triggers),
  `test/features/library/*` (page, poster card, filter, sort, folder availability controller).
  Total at Phase 4 completion: 188 passing tests.

### 1.11 Gaps relative to Phase 5 requirements

- No anime detail page or `/anime/:animeId` route; tapping a poster card currently opens Edit.
- No video extension constant, no recursive video counting, no scanner isolate, no scan
  coordinator; `video_count`/`last_scanned_at` are never written by the app.
- No Windows Explorer integration service or button.
- No re-link folder workflow; a moved folder can only be fixed through the full Edit form, which
  currently keeps stale scanner fields even when `folder_path` changes.
- No repository methods for conditional scan-result updates, folder re-linking, or favourite
  toggling.
- Card shows "No episodes" even when the folder is definitively missing.
- Filter dialog still contains the Phase 4 placeholder sentence about scanning.

---

## 2. Existing components to reuse

| Component | Location | Phase 5 reuse |
|---|---|---|
| `FolderAvailability`, `normalizeFolderStatusPath` | `lib/data/services/folder_status_service.dart` | Same three-state semantics and normalization for scan outcomes. |
| `WindowsFolderStatusProbe` | `lib/data/services/folder_status_service.dart` | Worker probes the folder first to distinguish missing vs. exists vs. unknown (drive-root aware). |
| Isolate runner protocol (exit port + 20 ms grace, `kill(priority: Isolate.immediate)` + await exit, injectable worker entry) | `IsolateFolderStatusBatchRunner` in `folder_status_service.dart` | Pattern for the new single-scan isolate runner (deadline, cancellation, teardown guarantees). |
| `AnimeManagementService` validation + poster lifecycle | `lib/data/services/anime_management_service.dart` | Re-link goes through the service; poster copy/cleanup logic unchanged. |
| `AnimeRepository` transactions + exception model | `lib/data/repositories/anime_repository.dart`, `repository_exceptions.dart` | Add narrow transactional methods; keep `ProviderException` unwrapping in UI. |
| `libraryEntriesProvider`, `libraryCategoriesProvider`, `folderAvailabilityProvider` | `lib/features/library/library_providers.dart` | Live detail-page data (updates and deletions propagate automatically); availability refresh after scans. |
| `AnimePosterCard` poster/placeholder/theme badge styling | `lib/shared/widgets/anime_poster_card.dart` | Extract/reuse poster rendering and warning colors on the detail page; keep Phase 4 keys intact. |
| `AppWarningColors`, `AppTheme` | `lib/core/theme/*` | Missing-folder banner, chips, typography, semantics. |
| `EmptyState` | `lib/shared/widgets/empty_state.dart` | Not-found state on the detail page. |
| `AnimeFilePicker` / `animeFilePickerProvider` | `lib/core/services/file_picker_service.dart` | Folder picker for "Re-link folder". |
| `StoragePaths.thumbnailFilePath`, `storagePathsProvider` | `lib/core/storage/storage_paths.dart` | Poster resolution on the detail page (with try/catch like the library page). |
| Delete dialog copy & flow | `_confirmDelete` in `lib/features/library/library_page.dart` | Extract a shared dialog helper so library and detail page share exact wording and keys. |
| `watchStatusLabel`, `WatchStatusValues` | `lib/features/library/library_models.dart`, `lib/data/db/tables.dart` | Watch status display on the detail page. |
| `FakeAnimeFilePicker`, `ControlledFolderStatusService`, `SyncThumbnailStorage`, `pumpTestApp` | `test/helpers/` | Phase 5 fakes/overrides (`FakeFolderScanService`, `FakeExplorerService`) extend the same pattern. |
| Path handling conventions (`p.normalize`, absolute validation, case-insensitive Windows comparison) | repository/service | Scan application, re-link validation, duplicate checks. |

---

## 3. Proposed implementation architecture

### 3.1 Files to add (implementation phase, after approval)

| File | Purpose |
|---|---|
| `lib/core/constants/video_extensions.dart` | Single source of truth for the supported video extension set + `isSupportedVideoFileName`. |
| `lib/core/services/explorer_service.dart` | `ExplorerService` interface, `OpenFolderResult`, `WindowsExplorerService` (`Process.start('explorer.exe', [path], mode: ProcessStartMode.detached)`), `explorerServiceProvider`. |
| `lib/data/services/folder_scan_service.dart` | `FolderScanStatus`, `FolderScanResult`, `ScanCancellationToken`, `FolderScanService`, `FolderScanRunner`/`IsolateFolderScanRunner`, `WindowsFolderScanService`, worker entry, `folderScanServiceProvider`. |
| `lib/features/scanning/anime_scan_controller.dart` | `AnimeScanPhase`, `AnimeScanSnapshot`, `AnimeScanController` (Notifier) + `animeScanControllerProvider`. Shared by form, detail page, and re-link. |
| `lib/features/anime_detail/anime_detail_page.dart` | `AnimeDetailPage(animeId)` and its private section widgets (poster, metadata, folder/video section, missing banner). |
| `lib/shared/widgets/anime_poster_image.dart` (extraction) | Shared poster image + tonal placeholder used by `AnimePosterCard` and the detail page (keeps existing keys/behaviour). |
| `lib/shared/widgets/delete_anime_dialog.dart` (extraction) | Shared delete confirmation dialog (`confirm-delete-anime-button` key preserved). |
| Tests | See §8 (new: `video_extensions_test.dart`, `explorer_service_test.dart`, `folder_scan_service_test.dart`, `anime_scan_controller_test.dart`, `anime_detail_page_test.dart`, `fake_folder_scan_service.dart`, `fake_explorer_service.dart`). |

### 3.2 Files to modify

| File | Change |
|---|---|
| `lib/core/router/app_router.dart` | Add `AppRoutes.animeDetail(id) => '/anime/$id'`; register `:animeId` child route **after** `new` and `:animeId/edit`. |
| `lib/data/repositories/anime_repository.dart` | Add `updateAnimeScanResult`, `updateAnimeFolderPath`, `setAnimeFavorite`; clear scanner fields in `updateAnimeWithCategories` when the normalized folder path changes. |
| `lib/data/services/anime_management_service.dart` | Add `relinkFolder({animeId, newFolderPath})` and `setFavorite({animeId, isFavorite})`; reuse `_isExistingDirectory`. |
| `lib/features/anime_form/anime_form_page.dart` | Capture the saved record and request a background scan after successful create/update; leave flow unchanged. |
| `lib/features/library/library_page.dart` | Card `onOpen` opens `AppRoutes.animeDetail(id)` (overflow menu Edit/Delete unchanged); use shared delete dialog helper. |
| `lib/shared/widgets/anime_poster_card.dart` | Suppress the "No episodes" badge/semantics when `folderAvailability == FolderAvailability.missing`; render poster through extracted widget. |
| `lib/features/library/widgets/library_filter_dialog.dart` | Replace the "Scanning arrives in Phase 5." helper text with accurate wording. |
| `test/helpers/pump_test_app.dart` | Optional `folderScanService` and `explorerService` parameters overriding new providers with inert defaults. |
| Existing tests | Targeted updates listed in §8.7. |

No new dependencies, no schema/generated-code changes.

### 3.3 Routes and navigation

- `AppRoutes.animeDetail(int animeId) => '/anime/$animeId'`.
- Route tree under `/anime` (declaration order matters; `new` must not be captured by `:animeId`):

```text
/anime                     LibraryPage
  new                      AnimeFormPage.create()
  :animeId/edit            AnimeFormPage.edit(animeId)
  :animeId                 AnimeDetailPage(animeId: int.tryParse(...))   // null => not-found UI
```

- Detail page stays inside the Anime shell branch (rail visible, consistent with form pages).
- Back: AppBar back button and system back pop when possible; when there is no back stack
  (e.g., direct navigation) fall back to `context.go(AppRoutes.anime)`. Popping preserves the
  library's search/filter/sort state.
- Invalid or non-numeric `animeId` → `AnimeDetailPage(animeId: null)` renders the not-found state
  without querying the database.

### 3.4 Detail page data and layout

- Pure `ConsumerStatefulWidget`; reads:
  - `libraryEntriesProvider` — find `AnimeLibraryEntry` with `entry.anime.id == animeId`.
  - `libraryCategoriesProvider` — resolve `entry.categoryIds` to category names in the existing
    category order; unknown/deleted category ids are ignored gracefully.
  - `animeScanControllerProvider` — per-anime scan phase.
  - `folderAvailabilityProvider` — definitive missing detection for the normalized path.
  - `storagePathsProvider` — poster path resolution (try/catch → placeholder).
- States:
  - **Loading** (entries or categories still loading): centered progress indicator
    (key `detail-loading`).
  - **Not found** (entries loaded, id missing, or invalid id): `EmptyState`-style view —
    title `Anime not found`, message `This anime may have been removed from your library.`,
    action `Back to Anime` (key `detail-back-to-library`). Also shown when the record is deleted
    while the page is open (the entries stream simply stops containing the id).
  - **Error** (stream error): message `Couldn't load this anime.` + `Try again` button
    (key `detail-retry-button`) that calls `ref.invalidate(libraryEntriesProvider)` /
    `libraryCategoriesProvider`; unwraps `ProviderException`/`RepositoryException.message` when
    present.
- Layout (responsive, theme-consistent):
  - `Scaffold` + `AppBar`: back button, title = anime title (ellipsis), actions: favourite
    toggle, Edit, overflow menu with Delete.
  - `SingleChildScrollView` + `LayoutBuilder`:
    - **Wide** (`maxWidth >= 720`): two columns — left fixed poster column (width 260, 2:3
      aspect, rounded corners, same fallback placeholder as the card), right `Expanded` info
      column with 28 px gap.
    - **Narrow**: single column — poster centered (max width 240, 2:3), then info sections.
- Info sections (top to bottom in the info column):
  1. Title (`headlineSmall`) and a status row: watch status (`Watch status` label + value using
     `watchStatusLabel`) and favourite state (`Favourite` / `Not favourite`).
  2. Categories: label `Categories` + `Wrap` of `Chip`s; if none, muted text `No categories`.
  3. Episode progress: label `Episode progress` + value:
     - both set → `Episode 3 of 12`
     - current only → `Episode 3`
     - total only → `Total: 12 episodes`
     - neither → `Not tracked yet`
  4. Description: label `Description` + body text; if null/empty → muted `No description`.
  5. Folder section: label `Folder`; `SelectableText(anime.folderPath)` (key
     `detail-folder-path`); action row with `Open in Explorer` (key `open-in-explorer-button`)
     and `Re-scan` (key `rescan-button`); then the folder/video status block (§4.6).
  - All interactive controls have tooltips and keys; semantics labels mirror visible text.

### 3.5 Video extension constant

`lib/core/constants/video_extensions.dart`:

```dart
/// Extensions counted as video files. Keep in one place (PROJECT_SPECIFICATION §6.4).
const Set<String> kVideoExtensions = {
  'mkv', 'mp4', 'avi', 'mov', 'wmv', 'flv', 'webm', 'm4v', 'ts', 'mpg', 'mpeg', 'ogm', 'm2ts',
};

bool isSupportedVideoFileName(String fileName) {
  final ext = p.extension(fileName);            // includes leading dot, or ''
  if (ext.isEmpty) return false;
  return kVideoExtensions.contains(ext.substring(1).toLowerCase());
}
```

- Case-insensitive (`EP01.MKV` counts), only the final extension is considered, directories named
  like videos are never counted because counting inspects `File` entities only, and `Link`
  entities (file symlinks, junctions) are skipped so no link is followed or counted.

### 3.6 Folder scan service

`lib/data/services/folder_scan_service.dart` — mirrors the Phase 4 folder-status design:

```dart
enum FolderScanStatus { scanned, missing, unknown, cancelled }

class FolderScanResult {
  const FolderScanResult.scanned(int count, {bool incomplete = false});
  const FolderScanResult.missing();
  const FolderScanResult.unknown({String? reason});
  const FolderScanResult.cancelled();

  final FolderScanStatus status;
  final int? videoCount;     // only for scanned
  final bool incomplete;     // scanned, but at least one subfolder was unreadable
  final String? reason;      // diagnostic only ('timeout', 'incomplete', ...)
}

class ScanCancellationToken {
  bool get isCancelled;
  void cancel();
  void addListener(void Function() listener);
  void removeListener(void Function() listener);
}

abstract interface class FolderScanService {
  Future<FolderScanResult> scanFolder(
    String folderPath, {
    ScanCancellationToken? cancelToken,
  });
}
```

- `WindowsFolderScanService implements FolderScanService` composes a `WindowsFolderStatusProbe`
  (reused from `folder_status_service.dart`) and a `FolderScanRunner` (default
  `IsolateFolderScanRunner`, injectable for tests). Provider `folderScanServiceProvider`.
- `IsolateFolderScanRunner`:
  - One short-lived worker isolate per scan (`Isolate.spawn` with a top-level worker entry; result
    message + `onExit` port + 20 ms grace timer, same protocol/teardown style as
    `IsolateFolderStatusBatchRunner`).
  - Per-scan deadline: **30 s** default (`Duration scanDeadline`, injectable; shorter in tests).
  - Timeout: `isolate.kill(priority: Isolate.immediate)`, await exit, return
    `FolderScanResult.unknown(reason: 'timeout')`. Never returns while the worker is still alive.
  - Cancellation: `cancelToken` listener → immediate kill + await exit → `cancelled`. Immediate
    kills also prevent late messages from being processed.
  - Unexpected isolate errors / spawn failure → `unknown(reason: 'isolate-error')`.
- Worker algorithm (`folderScanWorkerMain`):
  1. Probe the folder with `WindowsFolderStatusProbe`:
     - `missing` → return `missing` (definitive only: drive root reachable, path absent).
     - `unknown` (disconnected drive, access denied on root, other Win32 error) → return `unknown`.
     - `exists` → continue.
  2. Iterative stack traversal (no recursion, no Dart `recursive: true`): push the root
     `Directory`, pop each directory, `await for (final entity in dir.list(followLinks: false))`:
     - `File` → `isSupportedVideoFileName(entity.path)` → increment count;
     - `Directory` → push onto stack;
     - `Link` (and anything else) → ignore (never followed, never counted).
  3. Per-directory error handling:
     - Root listing fails: re-probe — now `missing` → `missing`; otherwise `unknown`
       (race/disappearing/inaccessible root). Never reports 0 from a failed root listing.
     - A subdirectory listing throws `FileSystemException` (access denied, vanished folder,
       IO error): increment `inaccessible` counter and continue with the remaining directories.
  4. Result mapping:
     - `inaccessible == 0` → `scanned(count, incomplete: false)`.
     - `inaccessible > 0 && count > 0` → `scanned(count, incomplete: true)` (count is a valid
       lower bound; the "has episodes" claim is true).
     - `inaccessible > 0 && count == 0` → `unknown(reason: 'incomplete')` — a zero result is only
       ever reported when **every** directory was readable, so "No episodes" is never shown for
       partially unreadable trees (e.g., a drive root containing `System Volume Information`).
- `FolderMissing | Ok(count)` from the specification maps to `missing` and
  `scanned(count, ...)`; `unknown`/`cancelled` extend the type to cover unavailable folders and
  cooperative teardown required by the task instructions.
- Filesystem access is strictly read-only (`Directory.list` only); original files are never
  opened, written, moved, renamed, or deleted.

### 3.7 Scan coordinator

`lib/features/scanning/anime_scan_controller.dart` — feature-level Riverpod `Notifier` shared by
the form, detail page, and re-link flow (placed outside `anime_detail` because the form triggers
scans too):

```dart
enum AnimeScanPhase { scanning, scanned, missing, unknown, failed }

class AnimeScanSnapshot {
  final AnimeScanPhase phase;
  final bool incomplete;       // scanned with unreadable subfolders
  final int? videoCount;       // result of the latest scan, for UI/diagnostics
  final int errorRevision;     // increments on failed persist to trigger one snackbar
  final String? errorMessage;
}

final animeScanControllerProvider =
    NotifierProvider<AnimeScanController, Map<int, AnimeScanSnapshot>>(AnimeScanController.new);
```

- **Global single active worker**: at most one `FolderScanService.scanFolder` call runs at a
  time; remaining requests wait in a FIFO queue. Rationale: avoids disk thrashing on HDDs and
  overlapping-workers races; simpler stale-result reasoning (matches the Phase 4 single-worker
  philosophy).
- **Queue dedupe**: requests are keyed by `animeId`; the queue holds at most one entry per anime
  and the latest `folderPath` wins. A request for an already active/queued anime with the same
  normalized path coalesces (returns the existing request's `Future`); a request with a different
  path supersedes the old one (cancel token fired, old token invalidated, new request enqueued).
- **Keep-alive**: `ref.keepAlive()` while a request is active or queued; released when the queue
  drains. Navigation away from the detail page therefore does **not** cancel an in-progress scan;
  the result is still persisted and appears via the entries stream.
- **Disposal**: `ref.onDispose` cancels the active token, clears the queue, and the runner awaits
  isolate exit; any late messages are ignored by the disposed controller.
- **Request API**:
  - `Future<void> requestScan({required int animeId, required String folderPath})` — used by:
    - `AnimeFormPage._save` after a successful create/update (fire-and-forget / `unawaited`, not
      awaited before leaving the form);
    - `AnimeDetailPage` once per mount when the entry first becomes available;
    - the `Re-scan` button;
    - after a successful re-link (new path).
  - Results are applied only when the request token is still current:
    - `scanned` → persist via `AnimeRepository.updateAnimeScanResult` with
      `expectedFolderPath = folderPath` (the path that was scanned) and
      `scannedAt = DateTime.now().toUtc()` (completion time). If the conditional update returns
      `false` (record deleted, path changed, or superseded), drop silently.
      Then request a coalesced `refresh()` on `folderAvailabilityProvider` so library badges and
      filters stay consistent.
    - `missing` → no DB write; snapshot `missing`; request `folderAvailabilityProvider.refresh()`.
    - `unknown` / `cancelled` → no DB write; snapshot `unknown` (cancelled is silent: either
      superseded by a newer request which owns the snapshot, or the controller is being disposed).
    - `PersistenceException` from the conditional write → snapshot `failed` with
      `errorMessage`; the stored record is unchanged.
- **Record-change awareness**: the controller `ref.listen`s `libraryEntriesProvider` and, for
  each active/queued anime id, cancels and removes the request when the record no longer exists or
  its normalized `folder_path` differs from the request's path. This is an optimization only —
  the conditional SQL update in §6.3 is the authoritative stale-result guard.
- **Failure surfacing**: the detail page `ref.listen`s the snapshot for its anime id and shows a
  snackbar once per `errorRevision` (message from `RepositoryException.message`, fallback
  `Could not save the scan result. Please try again.`). Other screens (library/form) do not show
  scan errors.

### 3.8 Windows Explorer service

`lib/core/services/explorer_service.dart`:

```dart
enum OpenFolderResult { opened, missing, invalidPath, failed }

abstract interface class ExplorerService {
  Future<OpenFolderResult> openFolder(String folderPath);
}

class WindowsExplorerService implements ExplorerService { ... }

final explorerServiceProvider = Provider<ExplorerService>(...);
```

- Validation: trim; empty or non-absolute path (`!p.isAbsolute(path)`) → `invalidPath`; normalized
  path computed with `p.normalize`.
- Existence check first, asynchronously off the UI-blocking path:
  `await Directory(normalized).exists()` (returns `missing` on `false`, catches `FileSystemException`
  → `missing`/`failed`). Disconnected/missing drives yield `false`/error → `missing`.
- Launch: `Process.start('explorer.exe', [normalized], mode: ProcessStartMode.detached)`.
  - Argument list only — no shell string interpolation, so paths with spaces, `&`, quotes, or
    Unicode are passed safely.
  - `detached` never pipes stdout/stderr and does not wait for Explorer; the returned `Process`
    handle is ignored. **The Explorer exit code is never interpreted** (explorer.exe returns `1`
    even on success, per specification §9).
  - `ProcessException` / `OSError` / any launch error → `failed`.
- Strictly read-only: the service only starts Explorer with the folder path; it never creates,
  moves, renames, deletes, or modifies anything.
- Alternatives considered: `Process.run('explorer.exe', [path])` (matches the spec text literally
  but waits for exit and depends on ignoring exit code 1; acceptable fallback but detached is
  cleaner); native `ShellExecuteExW` via `win32`/COM (closest to shell semantics but requires more
  FFI struct/SHELLEXECUTEINFO code and error handling for no clear benefit). **Recommendation:
  `Process.start` detached.**

### 3.9 Re-link workflow, repository, and service additions

Repository (`AnimeRepository`):

1. `Future<bool> updateAnimeScanResult({required int animeId, required String expectedFolderPath, required int videoCount, required DateTime scannedAt})`
   - Validates `videoCount >= 0` (`ValidationException` otherwise) and `scannedAt`.
   - Normalizes `expectedFolderPath` the same way stored paths are normalized.
   - Single conditional `UPDATE anime SET video_count = ?, last_scanned_at = ? WHERE id = ? AND lower(folder_path) = lower(?)`
     (case-insensitive comparison, matching Windows path semantics). `updated_at` is **not**
     touched. Returns `true` when exactly one row was updated, `false` otherwise (stale/deleted).
   - Wrapped in `_guard('Could not save the scan result.', ...)`.
2. `Future<AnimeRecord> updateAnimeFolderPath({required int animeId, required String folderPath})`
   - Validates/normalizes the absolute path (`_validateFolderPath`).
   - Transaction: load existing (`AnimeNotFoundException` if absent), update only
     `folder_path = normalized`, `video_count = null`, `last_scanned_at = null`,
     `updated_at = DateTime.now().toUtc()`; return the reloaded record. All other fields
     (title, poster reference, description, episodes, watch status, favourite, category links,
     `created_at`) are preserved.
3. `Future<AnimeRecord> setAnimeFavorite({required int animeId, required bool isFavorite})`
   - Transaction: load existing (`AnimeNotFoundException` if absent), update `is_favorite` and
     `updated_at`, return reloaded record.
4. Change to existing `updateAnimeWithCategories`: compare the normalized new `folder_path` with
   `existing.folderPath` case-insensitively; when **different**, include
   `video_count = null` and `last_scanned_at = null` in the same companion update. When unchanged,
   scanner fields stay preserved exactly as today (existing Phase 3/4 tests keep passing).

Service (`AnimeManagementService`):

- `Future<AnimeRecord> relinkFolder({required int animeId, required String newFolderPath})`:
  - Trim; empty → `ValidationException('Choose a folder.'-style message consistent with
    `_prepareInput`; reuse the same wording as the form's folder validation).
  - Not absolute → `ValidationException`; not an existing directory via synchronous
    `_isExistingDirectory` (wrapped like `_prepareInput`; IO error → `PersistenceException`) →
    `ValidationException('The selected folder does not exist.')`.
  - Calls `_repository.updateAnimeFolderPath`.
- `Future<AnimeRecord> setFavorite({required int animeId, required bool isFavorite})` →
  `_repository.setAnimeFavorite`.
- Duplicate-folder confirmation stays a UI step using existing
  `findDuplicateFolder(path, excludingAnimeId: animeId)` (same warning philosophy as the form:
  duplicates are allowed after explicit confirmation).

### 3.10 Provider and dependency graph

```text
Drift AppDatabase
   │  watchLibraryEntries()                        watchCategories()
   ▼                                                    │
libraryEntriesProvider ───────▶ AnimeDetailPage ◀────── libraryCategoriesProvider
   │  (paths)                        │  ▲
   ▼                                 │  │ snapshot
folderAvailabilityProvider ◀─refresh─┤  │
                                     │  └── animeScanControllerProvider
                                     │            │  (queue, keepAlive, tokens)
AnimeFilePicker ◀── Re-link folder ──┤            ▼
                                     │      folderScanServiceProvider
AnimeManagementService ◀─────────────┤            │  isolate + WindowsFolderStatusProbe
   │ relinkFolder / setFavorite /    │            ▼
   │ deleteAnime / create / update   │      FolderScanResult
   ▼                                 │            │ conditional UPDATE (expected path)
AnimeRepository ◀────────────────────┴────────────┘
   ▲
   │ createAnime / updateAnime (clears scan fields on path change)
AnimeFormPage ──unawaited──▶ animeScanControllerProvider.requestScan(...)

AnimeDetailPage ──▶ explorerServiceProvider ──▶ Process.start('explorer.exe', [path], detached)
```

### 3.11 Schema support

The existing schema v1 already provides everything required — **no migration, no new tables, no
new columns, no codegen changes**. Phase 5 only adds write paths to existing columns through
narrow repository methods.

---

## 4. Exact user-facing behavior

### 4.1 Library interactions

- Tapping a poster card body (or its keyboard activation) now **opens the anime detail page**
  (`/anime/:id`) instead of the edit form. The card's overflow menu keeps `Edit` (opens the edit
  form, unchanged) and `Delete` (unchanged confirmation flow).
- Returning from the detail page restores the library exactly as left (search, filters, sort,
  scroll position preserved by the shell navigator).
- Card badge fix: when `folderAvailability == missing`, the card no longer shows the
  `No episodes` chip (semantics text likewise) even if the cached `video_count == 0`. The
  `No episodes only` filter keeps its existing Phase 4 semantics ("completed scan found 0" — this
  is a cached-data filter; it does not probe folders).
- Filter dialog helper text for `No episodes only` becomes:
  `Only anime with a completed scan that found no video files can match.`

### 4.2 Details page — states

| Condition | What the user sees |
|---|---|
| Entries/categories loading | Centered progress indicator (`detail-loading`). |
| Record missing after load, invalid id, or record deleted while open | `Anime not found` / `This anime may have been removed from your library.` / `Back to Anime` button. |
| Stream error | `Couldn't load this anime.` + `Try again`. |
| Record present | Full detail page (§4.3). |

### 4.3 Details page — content

- **App shell**: the navigation rail stays visible (child route of the Anime branch).
- **App bar**: back button (returns to library; fallback `/anime`), title = anime title
  (ellipsis on overflow), actions in order:
  1. Favourite toggle — `IconButton` with filled/outlined heart icon, tooltip
     `Add to favourites` / `Remove from favourites`, key `detail-favourite-toggle`.
  2. Edit — `IconButton` tooltip `Edit anime`, key `detail-edit-button`; pushes
     `AppRoutes.animeEdit(id)`; when the form pops `true`, stays on the detail page and shows
     snackbar `Anime updated.`
  3. Overflow `PopupMenuButton` with `Delete anime` (key `detail-delete-button`).
- **Body** (see §3.4 for layout): poster (managed poster or tonal first-letter placeholder),
  title, watch status, favourite state, category chips, episode progress, description, folder
  path (`SelectableText`), folder actions, and folder/video status block.
- **Edit path change**: if the user changes the folder in the edit form, the stored
  `video_count`/`last_scanned_at` are cleared transactionally, the form requests a scan of the new
  path, and the detail page shows `Scanning folder…` until it completes.
- **Favourite toggle**: tapping calls `AnimeManagementService.setFavorite` with the opposite
  value; the button is disabled while the call is in flight; the icon/state updates when the
  entries stream emits the saved record. On failure: snackbar with `RepositoryException.message`
  (fallback `Could not update favourite. Please try again.`), state unchanged. No optimistic
  flicker.
- **Delete**: same dialog as the library (extracted shared helper; title `Delete anime?`,
  content `Remove "<title>" from your library?` + the "Only removes it from the library..."
  paragraph, `Cancel` / `Delete`). On success: navigate back to the library (pop or
  `context.go(AppRoutes.anime)`) and show `Anime removed from library.`. On failure: stay on the
  detail page and show the error message. The poster file lifecycle is handled by the existing
  `AnimeManagementService.deleteAnime`; original files and folders are never touched.

### 4.4 Details page — folder actions

- **`Open in Explorer`** (`open-in-explorer-button`, icon `folder_open`):
  - Enabled when the folder is not definitively missing.
  - Disabled (wrapped in a `Tooltip` explaining `The folder can't be found. Re-link it first.`)
    when `folderAvailabilityProvider` snapshot says `missing` or the latest scan outcome for this
    anime is `missing`.
  - On tap: `ExplorerService.openFolder(anime.folderPath)`; results:
    - `opened` → nothing further (Explorer is foregrounded by Windows).
    - `missing` → snackbar `This folder can't be found. The drive may be disconnected or the folder moved.`
    - `invalidPath` → snackbar `The folder path is not valid.`
    - `failed` → snackbar `Couldn't open Windows Explorer. Please try again.`
- **`Re-scan`** (`rescan-button`, tooltip `Re-scan folder`):
  - Enabled when no scan for this anime is currently active/queued for this page.
  - Disabled with the button showing a compact progress state while `phase == scanning`.
  - On tap: `animeScanController.requestScan(animeId, folderPath)` → the video block switches to
    `Scanning folder…`; completion updates the count/timestamp or shows the missing/unknown state.
- **Automatic scan on open**: the first time the record is available on this page mount, the
  page requests one scan (coalesced with any in-flight/queued request for the same anime+path; no
  duplicate worker). Subsequent rebuilds do not re-trigger; leaving and re-opening the page
  triggers a fresh scan (coalesced if one is already pending).

### 4.5 Folder problem banner and re-link

- **Missing folder** (definitive): warning-styled banner (theme `AppWarningColors`) replacing the
  episode count area:
  - Text: `This folder can't be found. The drive may be disconnected or the folder moved.`
  - Action: `Re-link folder` button (key `relink-folder-button`).
  - The red `No episodes` state is **never** shown in this state, even if the cached
    `video_count == 0`; the cached count and `last_scanned_at` in the database are left untouched.
  - `Open in Explorer` is disabled.
- **Unknown / unavailable folder** (disconnected drive, access denied, timeout, incomplete tree
  with zero readable videos): muted/warning notice `Couldn't check this folder right now.` with a
  secondary `Re-link folder` text button (same workflow). Cached data is displayed as
  `Last scanned: N episodes` when `video_count != null`, otherwise `Not scanned yet`; never a red
  `No episodes`.
- **Re-link click flow**:
  1. `AnimeFilePicker.pickDirectory(initialDirectory: _nearestExistingAncestorOrCurrentPath)`
     (if the picker fails or throws → snackbar `Couldn't open the folder picker. Please try
     again.`, no change; if the user cancels → no change, no message).
  2. Normalize the selected path; check `AnimeManagementService.findDuplicateFolder(selected,
     excludingAnimeId: animeId)`. If another anime uses it → confirmation dialog: title
     `Folder already linked`, content `This folder is already linked to "<other title>". Link it
     anyway?`, actions `Cancel` / `Link folder` (key `confirm-relink-duplicate-button`). Cancel →
     no change.
  3. Call `AnimeManagementService.relinkFolder(animeId: animeId, newFolderPath: selected)`.
  4. Success: snackbar `Folder re-linked.`; the entries stream refreshes the record (new path,
     scan fields cleared); the page immediately shows `Scanning folder…`; the controller scans
     the new path; the library's availability check picks up the new path and refreshes badges.
     Poster, title, categories, description, episodes, watch status, favourite and category links
     are untouched.
  5. Failure (`ValidationException` e.g. selected folder no longer exists, `AnimeNotFoundException`
     if deleted meanwhile, `PersistenceException`): snackbar with `RepositoryException.message`
     (fallback `Could not re-link the folder. Please try again.`); record and banner unchanged.

### 4.6 Video / episode status block — exact display rules

Priority order (first matching row wins):

| # | Condition | Displayed |
|---|---|---|
| 1 | Availability snapshot for current path is `missing`, or latest scan phase is `missing` | Missing banner (§4.5). No count, no red `No episodes`, `Open in Explorer` disabled. |
| 2 | Latest scan phase is `scanning` | `Scanning folder…` with compact indeterminate progress (key `detail-scan-progress`). If cached `video_count != null`, muted line `Last scanned: N episodes`. |
| 3 | Latest scan phase is `unknown`, **or** (no scan ran and availability snapshot is `unknown` after a completed check while `video_count == null`) | `Couldn't check this folder right now.` + Re-link text button. If cached `video_count != null`: `Last scanned: N episodes`; else `Not scanned yet`. |
| 4 | Otherwise (`exists` / cached), `video_count == null` | `Not scanned yet` (key `detail-not-scanned`). |
| 5 | Otherwise, `video_count == 0` | `No episodes` in `colorScheme.error` (key `detail-no-episodes`) + caption `No video files were found in this folder or its subfolders.` |
| 6 | Otherwise, `video_count > 0` | `N episodes` (singular `1 episode`) key `detail-episode-count`; if snapshot `incomplete == true`, caption `Some subfolders couldn't be read.` |

- Timestamp line below the block whenever `last_scanned_at != null` and row 1 is not active:
  `Last scanned: yyyy-MM-dd HH:mm` rendered in local time from the stored UTC value
  (simple formatter, no `intl`). If row 2 is active, the timestamp shown is the stored one (the
  new scan's timestamp appears on completion).
- Phase `failed` (persist error) does not add a persistent banner: a snackbar fires once with the
  error, and rows 4–6 keep showing the last persisted values.
- `cancelled` is never shown: superseded requests hand ownership of the snapshot to their
  replacement.

### 4.7 Post-save scanning

- **Add anime**: `AnimeFormPage._save` calls `createAnime`, receives the saved record, fires
  `unawaited(controller.requestScan(animeId: saved.id, folderPath: saved.folderPath))`, then
  leaves with `Anime added.` (unchanged flow). The scan runs in the background while the library
  is visible; when it finishes the count/timestamp are written and the card updates (including
  the `No episodes` badge if the count is 0). If the app is closed before the scan completes,
  `video_count` stays `NULL` and the detail page shows `Not scanned yet` until the next scan
  (opening the detail page, pressing `Re-scan`, or editing).
- **Edit anime**: same trigger with the saved record; unchanged folder keeps the existing count
  and timestamp visible during the fresh scan; changed folder clears both fields in the same
  transaction as the edit.
- The form never waits for the scan and never shows scan errors; the scan is not awaited on
  navigation.

### 4.8 Copy strings summary

| Key / location | Text |
|---|---|
| Not found title | `Anime not found` |
| Not found message | `This anime may have been removed from your library.` |
| Not found action | `Back to Anime` |
| Load error | `Couldn't load this anime.` / `Try again` |
| Favourite toggle tooltips | `Add to favourites` / `Remove from favourites` |
| Edit tooltip | `Edit anime` |
| Delete menu item | `Delete anime` |
| Delete dialog | Shared with library: `Delete anime?` / `Remove "<title>" from your library?` + existing paragraph / `Cancel` / `Delete` |
| Post-edit snackbar | `Anime updated.` |
| Post-delete snackbar | `Anime removed from library.` |
| Favourite failure fallback | `Could not update favourite. Please try again.` |
| Scan failure fallback | `Could not save the scan result. Please try again.` |
| Folder section label | `Folder` |
| Open in Explorer | `Open in Explorer` |
| Re-scan tooltip/label | `Re-scan folder` |
| Explorer disabled tooltip | `The folder can't be found. Re-link it first.` |
| Explorer missing snackbar | `This folder can't be found. The drive may be disconnected or the folder moved.` |
| Explorer invalid path snackbar | `The folder path is not valid.` |
| Explorer failure snackbar | `Couldn't open Windows Explorer. Please try again.` |
| Missing banner | `This folder can't be found. The drive may be disconnected or the folder moved.` |
| Re-link action | `Re-link folder` |
| Duplicate folder dialog | `Folder already linked` / `This folder is already linked to "<title>". Link it anyway?` / `Cancel` / `Link folder` |
| Re-link success snackbar | `Folder re-linked.` |
| Re-link failure fallback | `Could not re-link the folder. Please try again.` |
| Picker failure snackbar | `Couldn't open the folder picker. Please try again.` |
| Scanning | `Scanning folder…` |
| Zero videos | `No episodes` + `No video files were found in this folder or its subfolders.` |
| Count | `N episodes` / `1 episode` (+ `Some subfolders couldn't be read.` when incomplete) |
| Unknown | `Couldn't check this folder right now.` |
| Not scanned | `Not scanned yet` |
| Cached count while scanning/unknown | `Last scanned: N episodes` |
| Last scanned timestamp | `Last scanned: yyyy-MM-dd HH:mm` |
| Filter dialog helper | `Only anime with a completed scan that found no video files can match.` |

---

## 5. Data flow for scanning and re-linking

### 5.1 Scan request lifecycle

1. Trigger occurs (form save / detail open / Re-scan / post-relink) with `(animeId, folderPath)`.
2. Controller normalizes `folderPath`, checks active/queued requests for `animeId`:
   - same path and active/queued → join existing request (no new scan);
   - different path → cancel token for old request, invalidate old token, enqueue new;
   - none → enqueue FIFO, `ref.keepAlive()`.
3. Snapshot for `animeId` becomes `scanning`; the detail page shows `Scanning folder…`.
4. When the queue reaches the request and no scan is active, the controller creates a
   `ScanCancellationToken` and calls `FolderScanService.scanFolder(path, cancelToken)`; the
   runner spawns the worker isolate (deadline 30 s).
5. Worker: probe → (missing | unknown | traverse) → result message → exit; runner awaits result
   or exit/timeout/cancel, enforces teardown (kill + await exit), returns `FolderScanResult`.
6. Controller checks its request token is still current and the request was not cancelled:
   - `scanned`: `updateAnimeScanResult(animeId, expectedFolderPath: path, videoCount, scannedAt: nowUtc)`;
     if `false` → discard silently. Snapshot → `scanned` (`incomplete` propagated). Request
     `folderAvailabilityProvider.refresh()`.
   - `missing`: snapshot → `missing`; request `folderAvailabilityProvider.refresh()`.
   - `unknown`: snapshot → `unknown`.
   - `cancelled`: no snapshot change for the old request (a newer request owns it) or removal.
7. On `PersistenceException`: snapshot → `failed` + `errorRevision++`; page shows snackbar once.
8. Queue continues with next entry; when both active and queue are empty, `ref.keepAlive()` is
   released and the controller may dispose (state is rebuilt from the DB on next visit).

### 5.2 Request / scan state machine

```text
queued ──▶ scanning ──▶ scanned ──(conditional UPDATE ok)──▶ persisted (streams emit)
                    ├─▶ scanned ──(UPDATE returned false)──▶ discarded (stale/deleted)
                    ├─▶ scanned ──(PersistenceException)───▶ failed (record unchanged)
                    ├─▶ missing ─────────────────────────────▶ missing (no write)
                    ├─▶ unknown ─────────────────────────────▶ unknown (no write)
                    └─▶ cancelled (superseded / timeout kill)─▶ no write
queued ──(superseded / record deleted / path changed)──▶ cancelled (removed)
```

### 5.3 Result application (database write)

```sql
-- single statement, only for complete 'scanned' outcomes
UPDATE anime
SET video_count = ?, last_scanned_at = ?
WHERE id = ? AND lower(folder_path) = lower(?);
```

- `last_scanned_at` = UTC completion timestamp of the successful scan; both columns are always
  written together so the timestamp always describes the stored count.
- 0 rows affected → the record was deleted, or its folder was edited/re-linked while the scan was
  running → result discarded without error.
- `updated_at` is deliberately left unchanged (scans are not user edits; library "Recently
  edited" sorting must not reshuffle because of background scans).
- No writes for `missing`, `unknown`, `cancelled`, timeouts, or failures; no per-entry writes;
  coalesced requests produce one scan and one write at most.

### 5.4 Re-link flow

```text
Detail page (missing banner or unknown notice) → Re-link folder
   ▶ AnimeFilePicker.pickDirectory  ── cancel/null ──▶ no-op (no DB write, no scan)
   ▶ normalize + findDuplicateFolder(excluding self)
        └ other anime found ──▶ confirmation dialog ── Cancel ──▶ no-op
   ▶ AnimeManagementService.relinkFolder(animeId, selected)
        ▶ validation (non-empty, absolute, existing directory)
        ▶ AnimeRepository.updateAnimeFolderPath (transaction):
              folder_path = selected
              video_count = NULL
              last_scanned_at = NULL
              updated_at = now
              (all other columns + category links untouched)
   ▶ entries stream refreshes → details page shows new path, "Not scanned yet" & no missing state
   ▶ availability controller sees new path → refreshes badges
   ▶ controller.requestScan(animeId, selected) → scanning → conditional UPDATE on new path
```

Opening the new explorer target or re-linking never moves, renames, or touches original files.

### 5.5 Edit-form folder change

```text
Edit form saves with a different folder path
   ▶ updateAnimeWithCategories (single transaction):
        folder_path = new normalized path
        video_count = NULL, last_scanned_at = NULL   (only when path actually changed)
        updated_at = now
        category links replaced as today; poster lifecycle unchanged
   ▶ entries stream refreshes; availability controller checks the new path
   ▶ form requests scan for (animeId, saved.folderPath)
   ▶ old in-flight scan (if any) is superseded by the new path and its token invalidated;
     even a racing write is rejected by the conditional UPDATE
```

---

## 6. Database and persistence impact

### 6.1 Schema

- **No migration.** `schemaVersion` stays `1`; `drift_schema_v1.json` unchanged; generated Drift
  code unchanged. All required columns (`folder_path`, `video_count`, `last_scanned_at`,
  `updated_at`) already exist.

### 6.2 Column write rules

| Column | Written by | Rule |
|---|---|---|
| `video_count` | `createAnimeWithCategories` (sets `NULL`) | never set directly by the form except via the column default. |
| | `updateAnimeWithCategories` | preserved when folder unchanged; set to `NULL` when folder path changes. |
| | `updateAnimeFolderPath` (re-link) | always set to `NULL`. |
| | `updateAnimeScanResult` (scanner) | set with `last_scanned_at` only for complete `scanned` outcomes and only if `folder_path` still matches. |
| | `updateAnime` (low-level/test) | unchanged full-record semantics. |
| `last_scanned_at` | same as `video_count` | stored UTC; always written with the count. |
| `folder_path` | create / edit form / re-link | normalized absolute path; re-link touches only this + scan fields + `updated_at`. |
| `updated_at` | create / edit form / favourite toggle / re-link / `updateAnime` | user-initiated changes only. **Not** written by scans, availability checks, or failed operations. |
| Poster columns/files | unchanged | Edit/re-link/scan never modify the managed poster; delete removes it as today. |

### 6.3 Repository API summary

| Method | Kind | Transaction | Notes |
|---|---|---|---|
| `updateAnimeScanResult({animeId, expectedFolderPath, videoCount, scannedAt})` | new | single conditional UPDATE | returns `bool`; validates count ≥ 0; case-insensitive path guard; no `updated_at`. |
| `updateAnimeFolderPath({animeId, folderPath})` | new | yes | clears `video_count`/`last_scanned_at`, bumps `updated_at`, preserves all else; `AnimeNotFoundException` if missing. |
| `setAnimeFavorite({animeId, isFavorite})` | new | yes | updates `is_favorite` + `updated_at`; `AnimeNotFoundException` if missing. |
| `updateAnimeWithCategories(...)` | changed | yes (existing) | additionally nulls scan fields when normalized folder path differs (case-insensitive). |

All new methods use `_guard` so unexpected Drift/SQLite errors surface as `PersistenceException`
with a user-safe message.

### 6.4 Service API summary

| Method | Notes |
|---|---|
| `AnimeManagementService.relinkFolder({animeId, newFolderPath})` | validation + `_isExistingDirectory` (sync, matching `_prepareInput`) + `updateAnimeFolderPath`. |
| `AnimeManagementService.setFavorite({animeId, isFavorite})` | thin wrapper over `setAnimeFavorite`. |
| `AnimeFormPage._save` | captures saved `AnimeRecord`, triggers `requestScan` after success. |

### 6.5 Settings and storage

- No new `app_settings` keys.
- No changes to `StoragePaths`, thumbnail naming, or poster cleanup.
- No new dependencies in `pubspec.yaml`; no `build_runner` run required.

---

## 7. Error handling and data-integrity safeguards

### 7.1 Failure matrix

| Scenario | Detection | User-visible result | Data effect |
|---|---|---|---|
| Folder exists with videos | probe `exists`, traversal completes, count > 0 | `N episodes` (+ `Last scanned` time) | `video_count`, `last_scanned_at` updated |
| Folder exists with zero videos | probe `exists`, all directories readable, count 0 | red `No episodes` + caption | updated (`0`) |
| Missing folder (drive reachable) | probe `missing` | missing banner + Re-link; Explorer disabled; no red "No episodes" | none; cached count/timestamp kept |
| Disconnected drive / inaccessible root | probe `unknown` | `Couldn't check this folder right now.` + Re-link | none |
| Unreadable subfolder(s), count > 0 | worker `inaccessible > 0`, `count > 0` | `N episodes` + `Some subfolders couldn't be read.` | updated with lower-bound count |
| Unreadable subfolder(s), count == 0 | worker `inaccessible > 0`, `count == 0` → `unknown` | unknown notice (never red `No episodes`) | none |
| Folder vanishes mid-scan (root) | root listing error + re-probe | `missing` if definitively absent, else `unknown` | none |
| Folder vanishes mid-scan (subfolder) | per-directory `FileSystemException` | falls under unreadable subfolder rules | per rules above |
| Scan exceeds deadline (30 s) | runner timer | kill isolate, await exit → `unknown` | none |
| Scan cancelled / superseded / page left | token or record change | no error; newer request shows state; leaving page lets scan finish | only the latest valid request may write |
| Record deleted during scan | conditional UPDATE returns `false` (plus entries listener cancel) | none (record no longer shown) | none |
| Folder edited/re-linked during scan | conditional UPDATE returns `false` (plus token invalidation) | new path state shown | old result discarded |
| DB write fails after scan | `PersistenceException` | snackbar once; last persisted values remain | none |
| Explorer: path invalid | `!p.isAbsolute` | snackbar `The folder path is not valid.` | none |
| Explorer: folder missing | `Directory.exists() == false` / error | snackbar missing text | none |
| Explorer: launch error | `ProcessException`/`OSError` | snackbar `Couldn't open Windows Explorer. Please try again.` | none |
| Re-link: picker cancelled | `null` result | no-op | none |
| Re-link: selected folder invalid/vanished | service validation | snackbar error | none |
| Re-link: duplicate folder | `findDuplicateFolder` (excluding self) | confirmation dialog; cancel = no-op | only after confirm |
| Re-link: DB failure | `PersistenceException` | snackbar error; banner stays | transaction rollback (none) |
| Record deleted before favourite toggle/delete | `AnimeNotFoundException` | snackbar `The selected anime no longer exists.`; page falls back to not-found via stream | none |
| Record deleted while detail page open | entries stream emits without id | not-found state with `Back to Anime` | none |
| Malformed/invalid route id | `int.tryParse == null` | not-found state | none |

### 7.2 Stale-result prevention layers

1. **Token generation in the controller**: every request carries a monotonically increasing token
   per anime id; results are ignored unless their token is still current. Superseded requests are
   cancelled (isolate killed) and invalidated before the new one is queued.
2. **Record-change listener**: entries stream changes cancel/remove queued and active requests
   whose anime disappeared or whose normalized `folder_path` changed.
3. **Conditional SQL update**: `WHERE id = ? AND lower(folder_path) = lower(?)` — the
   authoritative guard. A stale result can never overwrite a newer scan, a re-linked path, or
   resurrect data for a deleted record. It is a no-op (0 rows) without error.
4. **Single active worker**: only one scan runs at a time, so results complete in request order
   for the same anime; combined with token checks no out-of-order overwrite is possible.
5. **No writes for non-authoritative outcomes**: missing/unknown/cancelled/failed never touch
   the database, so cached truth is never erased by uncertainty.

### 7.3 Worker lifecycle safety

- Isolate kill is always followed by awaiting the exit port before the request completes; the
  runner never reports a result while the worker may still be reading the filesystem.
- The exit port has a short grace timer (20 ms convention from Phase 4) and spawn failures return
  `unknown` immediately.
- `ref.onDispose` cancels tokens and clears the queue; `keepAlive` guarantees a scan triggered
  from the form or before navigating away is not silently abandoned when the page/provider loses
  listeners.
- Cancellation checks between directories in the worker (cooperative early exit) plus the
  hard kill cover both graceful and forced teardown.

### 7.4 Read-only guarantee for original files

- Scanning uses only `Directory.list(followLinks: false)` + probes; no open/write/rename/delete
  of user files, no following of symlinks/junctions.
- Explorer service only launches `explorer.exe` with the folder path.
- Re-link and edit only change the stored `folder_path` in SQLite; original folders are never
  moved or modified.
- Poster lifecycle stays exactly as Phase 3/4 (only the library's managed copy is ever deleted).

---

## 8. Testing strategy, including edge cases

All new pure/IO tests use plain `test()`. Widget tests use fakes (`FakeFolderScanService`,
`FakeExplorerService`, `FakeAnimeFilePicker`, `SyncThumbnailStorage`, in-memory DB) to stay
inside fake-async. When a scanning/progress indicator is visible, tests use `tester.pump()` with
explicit durations rather than `pumpAndSettle` (indeterminate progress animations never settle).

### 8.1 Video extensions (`test/core/constants/video_extensions_test.dart` or under `test/core/`)

- Exact set matches the specification (13 extensions, lowercase, no dots).
- Case-insensitive matching: `.MKV`, `.Mp4`, mixed case.
- Rejects non-video: `.zip`, `.rar`, `.txt`, `.srt`, `.jpg`, `.part`, no extension, trailing dot,
  directory-like names (`Show.mkv` as a directory is not counted via the traversal test, not via
  this helper).
- Only final extension considered (`episode.mkv.backup` → not counted).

### 8.2 Folder scan service (`test/data/services/folder_scan_service_test.dart`)

Real temporary directories (plain async tests) plus injectable seams:

- Nested tree with videos at root and multiple depths → exact recursive count.
- Empty directories and empty subdirectories → count `0`, `incomplete == false`.
- Folder names ending in video extensions are not counted; non-video files ignored.
- Uppercase/mixed-case extensions counted.
- Missing folder (temp path that does not exist, drive root reachable) → `missing`.
- Disconnected/unknown drive (e.g., probe injected as `unknown`, or non-existent drive letter
  like `Z:\nonexistent`) → `unknown`, never `missing`. (Inject probe/lister to stay deterministic
  in CI.)
- Unreadable root with probe `exists` → `unknown`.
- Injected lister failing for one subdirectory: with videos elsewhere → `scanned(incomplete: true)`
  with the partial count; without videos → `unknown(reason: 'incomplete')`.
- Root listing `PathNotFoundException` + re-probe `missing` → `missing`; re-probe `exists` →
  `unknown`.
- Runner: worker returns result and exits cleanly; deadline exceeded → isolate killed, exit
  awaited, `unknown(reason: 'timeout')`; cancellation token fired → killed, exit awaited,
  `cancelled`; worker silently exiting without result → `unknown`/`cancelled` per teardown path;
  spawn failure handled.
- End-to-end isolate test on a small real temp tree verifies `IsolateFolderScanRunner` +
  `WindowsFolderScanService` count.
- Read-only assertion: directory snapshot (names, sizes, mtimes) before/after scan is identical
  (reuse `TestStorageFixture.snapshotDirectory`-style check).

### 8.3 Repository (`test/data/repositories/anime_repository_test.dart` additions)

- `updateAnimeScanResult`: updates count + timestamp for matching id/path; returns `true`;
  `updated_at` unchanged; case-insensitive path match (`C:\Anime\Show` vs `c:\anime\show`).
- Returns `false` and writes nothing for: wrong/deleted id, different folder path, negative count
  throws `ValidationException`.
- `updateAnimeFolderPath`: updates path, clears `video_count`/`last_scanned_at`, bumps
  `updated_at`, preserves title/poster/description/episodes/watch status/favourite/categories/
  `created_at`; missing id throws `AnimeNotFoundException`; invalid path throws
  `ValidationException`.
- `setAnimeFavorite`: toggles true/false, bumps `updated_at`, missing id throws.
- `updateAnimeWithCategories`: changed path nulls scan fields; same path (including case-only
  difference) preserves them; poster/category transaction behaviour unchanged.
- Schema test untouched — confirms schema v1 and generated schema remain identical.

### 8.4 Management service (`test/data/services/anime_management_service_test.dart` additions)

- `relinkFolder`: rejects empty, relative, non-existent folders (`ValidationException`);
  directory that is actually a file → error; success path + scan fields cleared; missing record →
  `AnimeNotFoundException`; does not touch poster files or folder contents (snapshot equality).
- `setFavorite`: delegates to repository and returns updated record.

### 8.5 Coordinator (`test/features/scanning/anime_scan_controller_test.dart`)

Using a controllable fake `FolderScanService` with per-call completers:

- Single active scan: two different anime requested → scan service called once until first
  completes; FIFO order preserved.
- Coalescing: duplicate request for same anime + same path while active/queued → single scan call;
  both futures complete together.
- Supersede: request for same anime with new path while active → old token cancelled, old result
  ignored, new scan runs and persists against new path.
- Persistence: `scanned` result calls `updateAnimeScanResult` with the scanned path and UTC
  timestamp; count 0 persisted; `incomplete` snapshot propagated.
- No writes for `missing`, `unknown`, `cancelled`, timeout-like `unknown`.
- Stale result: record's folder changed or record deleted before completion → conditional update
  returns `false`/is cancelled; no error; snapshot not misleading.
- Persist failure (`PersistenceException` simulated) → snapshot `failed`, `errorRevision`
  increments, record unchanged.
- Keep-alive: result after the only listener (detail page) is gone still persists and updates the
  stream.
- Disposal: cancelling provider scope cancels token and does not throw on late results.
- Availability refresh requested after `scanned`/`missing` (verify via a controllable folder
  status fake or provider spy where practical).

### 8.6 Explorer service (`test/core/services/explorer_service_test.dart`)

- Inject a process launcher seam (function returning `Future<Process>` or similar):
  - existing folder → launcher called once with `explorer.exe` and `[normalizedPath]`, returns
    `opened`; verify arguments contain spaces/Unicode paths unchanged as a single argument.
  - missing folder → `missing`, launcher not called.
  - empty/relative path → `invalidPath`, launcher not called.
  - launcher throws `ProcessException` → `failed`.
  - launcher returns a process whose (ignored) exit code would be `1` → still `opened`.
- No real `explorer.exe` launched in automated tests.

### 8.7 Detail page widget tests (`test/features/anime_detail/anime_detail_page_test.dart`)

Harness: `pumpTestApp` with `FakeFolderScanService` (default immediate `unknown` or configured
results) + `FakeExplorerService` + fake picker. Cover:

- Library card tap opens the detail page (not the edit form); card overflow Edit still opens
  `AnimeFormPage` (`Edit anime`).
- Full content rendering: title, poster image (and placeholder fallback + `errorBuilder` fallback
  when file missing/unreadable), category chips in order, watch status label, episode progress
  variants, description and `No description`, `SelectableText` folder path, `Not tracked yet`,
  favourite state text/icon.
- Scan on open: one scan requested with record's id and path; `Scanning folder…` visible while
  pending (pump, not pumpAndSettle); completing with count 5 → `5 episodes` + `Last scanned:`
  line and DB updated; completing with 0 → red `No episodes` + caption, Explorer still enabled.
- `1 episode` singular; `incomplete` caption shown.
- Missing outcome: banner text, `Re-link folder` button, `Open in Explorer` disabled with tooltip,
  no red `No episodes` even when cached count is 0, cached DB values unchanged.
- Unknown outcome with cached count → `Couldn't check this folder right now.` + `Last scanned: N
  episodes`; with no cached count → `Not scanned yet`.
- `Re-scan` button: disabled/scanning while active, triggers second scan, updates count; manual
  re-scan for missing folder shows banner again.
- Persist failure during scan → snackbar shown once, stored values unchanged.
- Favourite toggle: calls service, updates icon/label from stream; failure snackbar and unchanged.
- Edit action: pushes edit form; saving pops back and shows `Anime updated.`; folder change in
  edit clears scan fields and starts scan of new path.
- Delete: dialog copy matches library; cancel keeps record; confirm deletes, returns to library
  with `Anime removed from library.`, managed poster file removed, original folder untouched;
  failure keeps page and shows message.
- Open in Explorer: each `OpenFolderResult` produces the right snackbar; `opened` produces none;
  disabled while missing.
- Re-link: picker cancel → nothing; picker failure snackbar; duplicate folder confirmation
  (cancel = no-op, confirm proceeds); success updates path, clears scan fields, scans new path,
  keeps poster/categories/etc., shows `Folder re-linked.`; repository failure shows snackbar and
  keeps old path/banner.
- Not found: invalid id route, deleted record before open, record deleted while page open →
  `Anime not found` + `Back to Anime` returns to library.
- Stream error → `Couldn't load this anime.` + `Try again` recovers.
- Back navigation: AppBar back returns to library with search/filter/sort preserved.
- Responsive: default test size and a wide 1200×800 viewport show wide two-column layout; narrow
  600 px width shows stacked layout without overflow; both light and dark themes.
- No `Add to Home tab` control present (Phase 6 exclusion).

### 8.8 Existing tests to update

- `test/helpers/pump_test_app.dart`: add optional `folderScanService` / `explorerService`
  overrides with inert defaults (`FakeFolderScanService` returning `unknown` immediately;
  `FakeExplorerService` recording calls and returning `opened`).
- `test/helpers/`: new `fake_folder_scan_service.dart`, `fake_explorer_service.dart`.
- `test/features/library/library_page_test.dart`: card tap expectations now open
  `AnimeDetailPage` instead of `AnimeFormPage`; menu Edit still opens the form. Missing-folder
  + zero-count card assertion (no `No episodes` chip when missing).
- `test/features/library/anime_poster_card_test.dart`: add missing-folder suppression case; keep
  existing badge/placeholder/keys assertions passing.
- `test/features/library/library_filter_dialog` / page tests: updated helper text.
- `test/features/anime_form/anime_form_page_test.dart`: existing assertions that
  `videoCount`/`lastScannedAt` stay `NULL` after Add still hold because the default test scan fake
  returns `unknown` (no DB write); add a test verifying the form requests a scan after save
  (spying fake) and that editing with a changed folder clears scan fields, while unchanged folder
  preserves them.
- `test/features/anime_form/anime_management_flow_test.dart`: keep schema version 1 assertions;
  add restart flow showing persisted scan result survives restart and path change clears it.
- `test/data/db/database_schema_test.dart`: unchanged (must keep passing).

### 8.9 Commands to run after implementation

```
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build windows --debug
flutter build windows --release
```

All must pass with zero format changes, zero analyzer issues, all tests green, and both builds
producing artifacts (Debug and Release).

---

## 9. Manual verification checklist

Prerequisites: run the built Windows app with a few real anime folders (including one with nested
subfolders and mixed-case extensions, one empty folder with empty subfolders, one folder on a
removable/network drive or a drive letter that can be made unavailable).

1. **Library → Details**: tap a poster card → detail page opens inside the shell with the rail
   visible; the edit form did not open. Card overflow `Edit` still opens the form.
2. **Detail content**: title, poster, category chips, watch status, episode progress, description,
   folder path (selectable/copyable), favourite state, and video block match the stored record.
   Anime without poster shows the tonal placeholder.
3. **Scan on open**: open a folder with nested `.mkv`/`.mp4` files → `Scanning folder…` appears,
   UI stays responsive (can scroll, navigate back, switch tabs), then `N episodes` +
   `Last scanned: yyyy-MM-dd HH:mm` appears and matches a manual file count.
4. **Zero video folder**: empty folder with empty subfolders → red `No episodes` with caption;
   library card shows `No episodes` badge.
5. **Re-scan**: add a new `.mkv` file to the folder, press `Re-scan` on the detail page → count
   increases; adding non-video files does not change the count; renaming an extension to
   uppercase still counts.
6. **Add flow**: Add a new anime → returns to library with `Anime added.`, scan completes in the
   background and the card reflects the count (or `No episodes`); opening the detail page shows
   the result.
7. **Edit flow**: change title/episodes/favourite/categories → detail page updates live after
   `Anime updated.`. Change the folder path in Edit → old count clears, new folder scans
   automatically, poster and other fields preserved.
8. **Open in Explorer**: open a folder that exists → Windows Explorer opens at that exact folder
   (also test a path with spaces/non-ASCII characters). Verify no file is moved, renamed, or
   deleted.
9. **Explorer failure paths**: temporarily rename the folder → after availability refresh the
   missing banner appears and `Open in Explorer` is disabled. (If a path becomes invalid or
   Explorer launch fails, the corresponding snackbar appears and the app does not crash.)
10. **Missing folder**: rename/move a linked folder while the app is closed, then open the
    details page → missing banner text matches the specification, `Open in Explorer` is disabled,
    red `No episodes` is not shown even if the previous scan found zero videos; library card
    shows `Folder missing` and no `No episodes` chip.
11. **Re-link**: click `Re-link folder`, cancel the picker → nothing changes. Click again and pick
    a new valid folder → `Folder re-linked.`, path updates, missing banner disappears, scan runs
    automatically, count updates, poster/title/categories/description/episodes/watch status/
    favourite untouched. Try picking a folder already linked to another anime → duplicate dialog
    appears; Cancel aborts, `Link folder` proceeds. Try a source folder whose files are important
    → confirm nothing inside was modified (timestamps/names unchanged).
12. **Disconnected/unavailable drive**: unplug the drive or use a removed drive letter → details
    page shows `Couldn't check this folder right now.` with cached count shown as `Last scanned`
    (if any) or `Not scanned yet`; no red `No episodes`; database values unchanged after
    restarting reconnect/re-scan.
13. **Large folder / responsiveness**: scan a large nested folder and navigate away immediately →
    UI remains smooth; returning to the detail page shows the eventual result; pressing Re-scan
    repeatedly does not spawn duplicate scans.
14. **Deletion**:
    - Delete an anime from the detail page → confirm dialog copy mentions files are not deleted;
      after confirm, app returns to the library with `Anime removed from library.`; the library's
      managed poster file is removed from the thumbnail folder; the original anime folder and
      files are untouched.
    - Delete an anime from the library while its details page is not open, then attempt to
      navigate back to its old detail URL/history → `Anime not found` state with `Back to Anime`.
15. **Favourite toggle**: tap the favourite button on the detail page → state flips immediately
    after save, persists across restart, and the library favourites filter reflects it.
16. **Themes/window sizes**: check detail page, missing banner, and dialogs in light and dark
    themes and at narrow/wide window widths (no overflow, readable text).
17. **No regressions**: library search/filter/sort, folder availability checks, form validation,
    duplicate-folder warning, poster replace/remove, and settings intact.
18. **Schema/data**: inspect the app data folder before/after: `anime.db` schema version remains
    1; existing records are preserved; `updated_at` does not change after background scans alone.

---

## 10. Explicit scope exclusions

Not part of Phase 5 (per specification §10/§13 and roadmap):

- **Phase 6**: Home tab favourites, custom home tabs, `HomeTabRepository`, `Add to Home tab`
  button on the detail page, home layout settings.
- **Phase 7**: AniList integration/search.
- **Phase 8**: Backup/restore, orphan cleanup, export/import.
- **Phase 9**: Windows release packaging/installer, About page, app metadata polish.
- **Playback or launching video files** (never opens media files, only folders in Explorer).
- **Moving, renaming, deleting, or modifying original anime files/folders** by the app.
- **Bulk import / folder auto-discovery** of anime folders.
- **Filesystem watchers / automatic re-scan on file changes / startup verify-all-folders**. Scans
  happen on save, detail page open, manual Re-scan, and after re-link only.
- **Per-entry scan progress percentages** or incremental progress UI (indeterminate indicator
  only).
- **Database schema migration** (none needed) and changes to generated Drift code.
- **New dependencies** (`url_launcher`, `file_picker` plugin, `image`, `intl`, `watcher`, etc.).
- **Native C++/Win32 runner changes or method channels**.
- **Thumbnail downscaling/compression** changes.
- **Library view/layout changes** beyond card-tap navigation, the missing-folder badge
  suppression, and the filter dialog helper text.
- **Watch-status editing inline** on the detail page (editing remains in the Edit form;
  favourite toggle is the only inline edit, per specification wording "favourite toggle").
- **Phase 4 behaviour changes** to filtering/sorting/availability architecture beyond the small
  card/filter-text adjustments listed.

---

## 11. Risks and unresolved design decisions

### 11.1 Decision records (alternatives and recommendation)

- **D1 — Schema migration**: Not needed.
  - *Alternative*: add a scan-status column. *Rejected*: existing nullable `video_count` +
    `last_scanned_at` already encode never-scanned/zero/scanned; schema v1 stays untouched.
  - *Recommendation*: use existing columns only.

- **D2 — Partial/inaccessible subfolders**:
  - *Option A (conservative)*: any unreadable subfolder → `unknown`, never persist. Safer wording
    but a drive root containing `System Volume Information` / `$RECYCLE.BIN` could never persist
    a count.
  - *Option B (hybrid, recommended)*: unreadable subfolders + count > 0 → persist lower-bound
    count with `incomplete` flag and caption `Some subfolders couldn't be read.`; unreadable +
    count == 0 → `unknown` (never claim `No episodes`). Root unreadable → `unknown`.
  - *Option C (lower-bound always)*: persist even 0. *Rejected*: risks false red `No episodes`.

- **D3 — Scan deadline**: 30 s default (configurable constructor constant), kill + await exit on
  timeout → `unknown`.
  - *Alternative*: no deadline (a hung worker blocks the single-scan queue indefinitely);
    shorter (e.g. 10 s, may truncate legitimately slow network/HDD scans). *Recommendation*:
    30 s.

- **D4 — Concurrency model**: one global active scan + FIFO queue deduped by anime id.
  - *Alternative*: per-anime concurrent scans or a pool of 2 workers. *Rejected*: disk thrash,
    more complex cancellation/order reasoning; single worker matches the Phase 4 design.
  - *Recommendation*: single global worker; keep-alive while pending so navigation does not
    cancel; conditional SQL update as final stale-result guard.

- **D5 — Scan on detail page open**: every mount requests a scan (per specification §6.4),
  coalesced with in-flight requests.
  - *Alternative*: scan only when `video_count == null` or older than a TTL. *Trade-off*: avoids
    repeated IO on huge folders, but shows stale counts after files change. *Recommendation*:
    follow the specification (scan on open), with coalescing and 30 s deadline limiting cost.

- **D6 — "Episodes" wording**: the specification calls the recursive video count `N episodes`
  (0 → `No episodes`). The app displays literal video-file counts (a folder with 3 extra `.mkv`
  extras counts them). *Recommendation*: keep specification wording verbatim; captions mention
  "video files" for clarity.

- **D7 — Favourite toggle on the detail page**: inline toggle recommended (specification lists
  "favourite toggle" on the detail page; `is_favorite` already exists).
  - *Alternative*: display-only favourite state edited only via Edit form. *Trade-off*: no new
    repository method, but contradicts the spec wording and adds friction.
  - *Implementation*: narrow `setAnimeFavorite` repository method bumping `updated_at`; no
    optimistic flicker (button disabled while saving, stream updates UI).

- **D8 — Explorer launch method**: `Process.start('explorer.exe', [normalizedPath],
  mode: ProcessStartMode.detached)` preceded by async existence check; exit code never
  interpreted.
  - *Alternatives*: `Process.run` (waits, relies on ignoring exit code 1 — acceptable literal
    spec reading but less clean); `ShellExecuteExW` via `win32` (more native, more FFI/COM risk).
  - *Recommendation*: `Process.start` detached with argument list, wrapped behind
    `ExplorerService` so it is unit-testable.

- **D9 — Re-link UX and data reset**: explicit picker selection; duplicate-folder confirmation
  like the form; `folder_path` updated in a transaction with `video_count`/`last_scanned_at`
  cleared and `updated_at` bumped; then automatic scan. All other fields and poster untouched.
  - *Alternative*: keep cached count/timestamp until scan completes. *Trade-off*: avoids a brief
    "Not scanned yet" state, but risks showing a count belonging to the old folder.
    *Recommendation*: clear and rescan (matches "invalidate and recalculate").

- **D10 — `updated_at` semantics**: bumped only by user edits (form save, favourite toggle,
  re-link); scans, availability checks and failed operations do not touch it. Keeps library
  "Recently edited" sorting stable during background scans.
  - *Alternative*: bump on scan. *Rejected*: background scans would reshuffle the library.

- **D11 — Inline watch-status editing / progress editing on detail page**: not included; only
  the favourite toggle is inline; all other edits go through the existing Edit form.
  - *Alternative*: inline editing of progress/status. *Rejected*: scope expansion beyond the
    specification wording.

- **D12 — Card "No episodes" suppression when folder missing**: small Phase 4 adjustment
  (badge + semantics + a11y text) to satisfy specification §6.5. The `No episodes only` filter
  itself keeps Phase 4 cached-data semantics (documented, no probing in filters).

- **D13 — Detail page data source**: reuse `libraryEntriesProvider` + `libraryCategoriesProvider`
  rather than adding a new anime-by-id stream. Live updates and deletion handling come for free
  and there is one source of truth for UI state.

- **D14 — Post-save scan trigger placement**: in `AnimeFormPage._save` after the service returns,
  via fire-and-forget `requestScan`. *Alternative*: inside `AnimeManagementService` (would couple
  data layer to UI scanning state/isolation). *Recommendation*: keep triggering in the UI layer;
  service stays persistence-focused.

### 11.2 Risks

| Risk | Impact | Mitigation |
|---|---|---|
| App closed before post-save background scan finishes | `video_count` stays `NULL` until next scan | Acceptable per spec (detail page auto-scans on open); documented; no crash/data loss. |
| Very large folders exceed 30 s | Outcome `unknown`, no write | Deadline configurable; user can retry; UI explains "Couldn't check this folder right now." |
| Long paths (>260 chars) / access-denied system folders | Treat as unreadable subfolder or `unknown`; existing probe may report `unknown` | Covered by D2 rules (never false "No episodes"); long-path prefixing out of scope (risk noted for later phases). |
| Real-isolate behaviour in widget tests (fake async) | Tests hang if a real isolate/IO runs inside `testWidgets` | Inject `FakeFolderScanService` everywhere in widget tests; real isolate tests only in plain `test()`. |
| Indeterminate progress indicator breaks `pumpAndSettle` | Test timeouts while scanning state is visible | Widget tests use `pump()` with explicit durations during scanning states. |
| `libraryEntriesProvider` stream errors while controller listens | Unhandled listener exception | Controller listener handles error state defensively; never writes on error. |
| Existing tests assuming card tap opens Edit | Phase 4 library page tests fail | Update expectations intentionally (§8.8); verify menu Edit still opens the form. |
| Cross-feature imports (`anime_form` ↔ `anime_detail` ↔ `library`) | Coupling | Shared scan controller lives in `lib/features/scanning/`; detail page uses library providers like the rest of the app; route paths centralized in `AppRoutes`. |
| Explorer launch when shell not running / start failure | Snackbar error, no crash | Catch `ProcessException`/errors → `failed`; never inspect exit code. |
| Accidental scope creep into Phase 6–9 | Review noise | Explicit exclusions (§10); no `Add to Home tab`, no backup/orphan cleanup, no new dependencies. |

### 11.3 Open questions for reviewer (defaults chosen if no response)

1. Confirm **D2 hybrid** partial-scan rule (persist lower-bound count when > 0 with an
   "incomplete" caption; `unknown` when 0). The conservative alternative (any inaccessible
   subfolder → `unknown`) is simpler but can block persistence on drive roots.
2. Confirm **D5** scan-on-detail-open behavior (every mount) versus only when unscanned/stale.
3. Confirm **D7** inline favourite toggle (requires one small new repository method).
4. Confirm **D8** `Process.start(..., detached)` over `Process.run`.
5. Confirm whether the "Re-link folder" action should also appear in the `unknown` notice (not
   just the `missing` banner) — proposed yes, to cover moved folders on partially reachable
   drives.
6. Confirm the card badge suppression fix (D12) and updated filter helper text.

---

*End of Phase 5 plan. No implementation has started; awaiting approval.*

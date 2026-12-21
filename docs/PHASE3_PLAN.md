# Phase 3 Plan — Anime Registration and Management

> Status: Approved plan — decisions incorporated. Implementation has not started.
>
> Scope: Register, edit, and safely delete anime records, including folder validation, poster selection and safe thumbnail copying, category associations, favourite state, and prepared-logo integration. Phase 4–9 features are excluded unless explicitly noted as a Phase 3 dependency.

## Approved decisions

1. **No notes field** — omitted; the database schema remains version 1 and is not modified.
2. **Favourite switch** — included in the Add/Edit form and persisted through the existing `is_favorite` column.
3. **Minimal Anime management list** — approved as the temporary Phase 3 management interface until the Phase 4 library exists.
4. **No poster downscaling** — poster bytes are copied as-is; no image-processing dependency is added.
5. **Sidebar branding** — compact icon when collapsed; compact icon plus `Anime Library` text when expanded; the full logo is used only where it fits naturally.
6. **Episode counts** — `episode_current` may exceed `episode_total`; no cross-field blocking validation.
7. **Video scanning deferred** — no scanning in Phase 3; new records keep `video_count` and `last_scanned_at` as `NULL`.

## 1. Existing architecture and reusable components

### Current stack

- Flutter 3.50.3 / Dart 3.14.3, Windows desktop only.
- `material_ui` Material 3 widgets, `flutter_riverpod` 3.x, `go_router` 18.x, `window_manager` 0.7.x.
- Drift 2.36 with `sqlite3` native assets and background connection (`NativeDatabase.createInBackground`).
- `path` for path normalization; `drift_dev`/`build_runner` for code generation.
- No file-picker or image-processing dependency is installed yet.

### Database schema (Phase 2, schema version 1)

`lib/data/db/tables.dart` and `lib/data/db/database.dart` already define every table needed for Phase 3:

- `anime`: `id`, `title`, `folder_path`, nullable `thumbnail_path`, nullable `description`, nullable `episode_current`, nullable `episode_total`, `watch_status` (`none`, `watching`, `completed`, `dropped`), `is_favorite`, nullable `video_count`, nullable `last_scanned_at`, `created_at`, `updated_at`.
- `category` / `home_tab`: case-insensitive unique names and `sort_order`.
- `anime_category` / `anime_home_tab`: composite primary keys and cascading foreign keys.
- `setting`: key/value store.

Schema version 1, migration strategy, foreign-key enforcement, and schema snapshot `drift_schemas/app_database/drift_schema_v1.json` are already in place. Phase 3 does not modify the database schema.

### Repositories and exceptions

- `AnimeRepository` already supports `insertAnime`, `getAnimeById`, `getAllAnime`, `updateAnime`, `deleteAnime`, `setCategoriesForAnime`, and `getCategoriesForAnime`.
  - It validates blank titles, absolute normalized folder paths, watch-status values, and thumbnail paths via `StoragePaths.normalizeStoredThumbnailPath()`.
  - It stores UTC timestamps and preserves `video_count` as distinct `NULL` versus `0`.
  - It does **not** yet provide a reactive anime list stream, duplicate-folder lookup, folder-existence validation, or a single transaction covering anime + category links + thumbnail copy orchestration.
- `CategoryRepository` already provides deterministic category listing, create/rename/delete/reorder, anime counts, and reactive streams, including `watchCategories()`.
- `SettingsRepository` handles typed setting persistence.
- Typed domain errors live in `lib/data/repositories/repository_exceptions.dart`: `ValidationException`, `DuplicateCategoryNameException`, `CategoryNotFoundException`, `AnimeNotFoundException`, and `PersistenceException`. Presentation catches `RepositoryException` and never exposes raw Drift/SQLite errors.

### Storage and thumbnails

- `StoragePaths` resolves `userdata/`, `library.sqlite`, and `userdata/thumbnails/`, with debug working-directory handling and release AppData fallback.
- `StoragePaths.thumbnailFilePath()` and `normalizeStoredThumbnailPath()` require stored paths to be normalized forward-slash paths of the form `thumbnails/<file name>` and reject absolute paths, traversal, directory-only paths, and nested directories.
- Thumbnail directory creation is handled by storage resolution. No thumbnail copy/delete service exists yet.

### Providers, startup, navigation, and UI conventions

- `databaseProvider` owns the single shared `AppDatabase` with disposal; repositories are exposed through Riverpod `Provider`s.
- `appBootstrapProvider` initializes storage/DB/theme before the shell; startup failures render a readable error screen.
- `AppShell` hosts a collapsible `NavigationRail` with Home, Anime, and Settings via `StatefulShellRoute.indexedStack`.
- `LibraryPage` and `HomePage` are Phase 1 placeholders; `SettingsPage` contains working theme and category management.
- Existing UI patterns to reuse: `EmptyState`, `Card` sections, `AlertDialog` confirmation/name dialogs, `SegmentedButton`, `FilterChip`/chips, `SnackBar` errors, stream-backed `AsyncValue.when` states, and `ProviderException` unwrapping before displaying repository errors.
- `AppWarningColors` `ThemeExtension` is available for warnings such as duplicate folders or missing poster files.

### Existing tests and conventions

- 65 passing tests cover Phase 1/2 themes, navigation, storage resolution/fallback, schema constraints, repositories, Settings category UI, persistence across reconnects, and startup failures.
- Tests use `test/helpers/test_database.dart` (in-memory Drift database) and `test/helpers/pump_test_app.dart` (`ProviderScope` overrides for DB and storage paths) or temporary file-backed databases/directories.
- Tests never touch real user data or AppData. Widget tests set a fixed test view size and reset it in teardown; drag/gesture and `MaterialApp` assertions are already established.
- `file_picker` calls must be abstracted behind an injectable service so widget tests never trigger platform channels.

## 2. Proposed user experience and registration/editing workflows

### Entry point on the Anime page

Phase 3 needs a reachable way to edit and delete records before the Phase 4 poster grid exists. The approved approach changes the Anime page from its placeholder into a **minimal management list**:

- App bar title remains `Anime`.
- Extended `FloatingActionButton` labeled `Add anime` (matching the specification's Phase 6.1 intent).
- Empty state keeps the existing `Your library is empty` title (preserving Phase 1 tests) and adds an add action.
- Non-empty state shows a simple, scrollable list of registered anime (title, folder path, watch status, favourite indicator, and category summary if inexpensive) with `Edit` and `Delete` actions. Tapping an item opens Edit.
- Loading, error with retry, and empty states follow the existing `CategoriesSection` pattern.
- This is explicitly a Phase 3 management surface, not the Phase 4 poster grid, search, filters, badges, or sort UI.

### Add anime workflow

Route: `/anime/new` (full page with back arrow and title `Add anime`).

Fields (matching specification section 6.3):

| Field | Control | Required | Notes |
|---|---|---|---|
| Title | Text field | Yes | Trimmed; must not be blank |
| Folder path | Text field + `Browse` button | Yes | Must be an absolute path to an existing directory at save time |
| Poster / thumbnail | Image picker + 2:3 preview + `Choose image`/`Change`/`Remove` | No | JPG, JPEG, PNG, or WebP; copied only on Save |
| Categories | Multi-select `FilterChip`s | No | Existing Settings categories only; empty-state hint links to Settings |
| Watch status | `SegmentedButton` or compact selector | No | None (default), Watching, Completed, Dropped |
| Current episode | Numeric text field | No | Nullable; non-negative integer; may exceed total episodes |
| Total episodes | Numeric text field | No | Nullable; non-negative integer; may be less than current episodes |
| Description | Multiline text field | No | Blank stored as `NULL` |
| Favourite | `Switch` | No | Defaults off; saved to existing `is_favorite` on both Add and Edit |

- The `Browse` button opens a folder picker and fills the path field.
- Character fields preserve unusual characters, Japanese text, emoji, and long names.
- Optional empty text fields normalize to `NULL`.
- `Current episode` may exceed `Total episodes`; no cross-field blocking validation is applied.
- No separate notes field is shown (approved omission; the database schema is unchanged).
- Save shows a progress state and prevents duplicate submission.
- Cancel/back returns to the Anime list without creating a record or copying a poster.
- Successful save returns to the Anime list, where the stream updates and a confirmation snackbar is shown.

### Edit anime workflow

Route: `/anime/:animeId/edit` (full page with back arrow and title `Edit anime`).

- Loads the existing `AnimeRecord` and its category associations into the same form.
- Prefills every editable field, including existing poster preview (resolved through `StoragePaths.thumbnailFilePath()`).
- Preserves non-form fields: `id`, `created_at`, `video_count`, and `last_scanned_at` (video scan data is Phase 5; it must not be lost on edit).
- Poster actions:
  - No change: keep existing stored thumbnail and file untouched.
  - New image selected: preview new image; on save write a new uniquely named file, persist the database update, and only after the commit succeeds delete the old managed thumbnail.
  - Remove poster: persist `thumbnail_path = NULL`, and only after the commit succeeds delete the old managed thumbnail.
  - Existing thumbnail file missing on disk: show a tasteful placeholder/notice; do not crash; saving without a new image leaves the record unchanged; selecting a new image repairs it.
  - Failure safety: the existing poster is never deleted before the corresponding database update succeeds. If replacement fails at any point (copy, validation, or database persistence), the existing record and its existing poster remain intact and any newly copied poster file is removed.
- Missing `animeId` or deleted record shows a readable “Anime not found” state with a back action.
- Save updates the record and replaces category links atomically; Cancel/back leaves the record and poster unchanged.

### Delete workflow

- Available from the Anime management list (and optionally from the edit page only if it does not duplicate the Phase 5 detail-page actions).
- Confirmation dialog must clearly state:
  - Title/name of the anime being removed.
  - “Only removes it from the library. Your files are not deleted.”
  - That the library's copied poster is removed while the original anime folder/files remain untouched.
- Cancel does nothing. Confirm removes the DB row (cascading links) and then cleans up only the managed thumbnail file.
- Failure leaves the record intact and shows a friendly error; success removes the item from the list via the Drift stream.

### Category empty state

If no categories exist, the Categories section of the form displays “No categories yet. Add some in Settings” with a button navigating to `/settings` (existing route). No category creation is added to the anime form.

## 3. Proposed file and folder changes

### New files

| File | Purpose |
|---|---|
| `lib/core/services/file_picker_service.dart` | Injectable `AnimeFilePicker` interface + `file_picker`-backed folder/image picker implementation; works on Windows and is fakeable in tests |
| `lib/data/services/thumbnail_storage_service.dart` | Validate, copy, resolve, and delete managed poster files inside `userdata/thumbnails/` |
| `lib/data/services/anime_management_service.dart` | Phase 3 orchestration: validate submission, duplicate-folder warning lookup, transactional create/update with poster + category links, safe delete |
| `lib/features/anime_form/anime_form_page.dart` | Full-page Add/Edit form, loading/error states, local form state, save/cancel behavior |
| `lib/features/anime_form/widgets/poster_picker_field.dart` | Poster preview, choose/change/remove controls, missing-file fallback |
| `lib/features/anime_form/widgets/category_selection_field.dart` | Multi-select category chips and empty-state Settings link |
| `lib/features/anime_form/anime_form_data.dart` | Form submission/draft model and pure parsing/validation helpers shared with tests |
| `lib/shared/widgets/app_brand_mark.dart` | Reusable compact icon/full-logo widget for Phase 3 branding |
| `assets/branding/anime_library_icon.png` | Rasterized UI icon derived from `docs/anime-library-icon.svg` |
| `assets/branding/anime_library_logo.png` | Rasterized UI wordmark logo derived from `docs/anime-library-logo.svg` |
| `test/data/services/thumbnail_storage_service_test.dart` | Poster storage unit tests |
| `test/data/services/anime_management_service_test.dart` | Transactional registration/edit/delete and rollback tests |
| `test/features/library/library_page_test.dart` | Management list, delete confirmation, empty/error states |
| `test/features/anime_form/anime_form_page_test.dart` | Add/edit form validation, pickers, categories, poster state |
| `test/features/anime_form/anime_management_flow_test.dart` | End-to-end widget + file-backed DB/temp storage/restart flow |
| `test/helpers/test_storage.dart` (or extension of existing helper) | Temporary `userdata/thumbnails` fixtures with cleanup, never touching real user storage |

### Modified files

| File | Change |
|---|---|
| `lib/data/repositories/anime_repository.dart` | Add reactive list stream, duplicate-folder lookup, and transactional save operations that atomically write anime row + category links + thumbnail path using an ID-aware poster writer callback |
| `lib/features/library/library_page.dart` | Replace placeholder with minimal Phase 3 management list + Add anime FAB |
| `lib/core/router/app_router.dart` | Add `/anime/new` and `/anime/:animeId/edit` routes under the Anime branch |
| `lib/features/shell/app_shell.dart` | Show compact icon when the NavigationRail is collapsed and compact icon + `Anime Library` text when expanded; preserve collapse/expand controls and tooltips |
| `lib/features/home/home_page.dart` | Optional: show the full logo in the existing Home placeholder if it fits naturally; no new behavior or screens |
| `lib/data/repositories/repository_exceptions.dart` | Only if a focused poster/management error type is required; otherwise reuse existing domain exceptions |
| `pubspec.yaml` / `pubspec.lock` | Add `file_picker`; register `assets/branding/`; no image-processing dependency is added |
| `windows/runner/resources/app_icon.ico` | Replace default Flutter icon with multi-resolution icon derived from `docs/anime-library-icon.svg` |
| `windows/runner/main.cpp` | Change native window title from `L"anime_library"` to `L"Anime Library"` |
| `windows/runner/Runner.rc` | Update user-facing product/file description strings to `Anime Library` if in scope; retain exe filename `anime_library.exe` |
| `README.md` | Document Phase 3 features, new dependency/assets, and verification notes |

### Files explicitly not changed

- `docs/anime-library-icon.svg` and `docs/anime-library-logo.svg` remain untouched originals.
- `lib/data/db/tables.dart`, `lib/data/db/database.dart`, generated `database.g.dart`, and `drift_schemas/...` remain unchanged; schema stays version 1 (no notes field).
- No changes to existing `CategoryRepository`, `SettingsRepository`, theme architecture, or Phase 1/2 behavior beyond the minimal branding hook in `AppShell`.

## 4. Data flow from UI through repositories to SQLite

1. **Form interaction**: `AnimeFormPage` holds controllers/local selection state and reads categories through `categoryRepositoryProvider.watchCategories()`.
2. **Submission validation**:
   - Pure field validators check required text, absolute path syntax, integer non-negative episode numbers, and watch status.
   - Folder path is checked as an existing directory at save time; missing/invalid folders stop submission with a field/form error.
   - The form builds an `AnimeFormData` draft containing normalized values, category IDs, and poster intent: keep existing, copy new source file, or remove existing.
3. **Duplicate warning lookup**: `AnimeRepository.findAnimeByFolderPath()` compares normalized folder paths case-insensitively, excluding the current anime on edit. A match displays a non-blocking warning; it does not prevent saving.
4. **Management service**: `AnimeManagementService` coordinates validation, poster storage, and repository persistence:
   - Create: begin a Drift transaction; insert the anime row (with `thumbnail_path` initially null, `is_favorite` from the form switch, `video_count`/`last_scanned_at` null); validate/insert category links; if a poster source was selected, copy it as-is (no downscaling) to `thumbnails/<animeId>_<random6>.<ext>` and update the row's `thumbnail_path` before commit; fetch/return the saved record.
   - Edit: begin a Drift transaction; update the row using `copyWith` while preserving `video_count`, `last_scanned_at`, and `created_at`; persist the favourite switch, fields, and category links; if a new poster was selected, copy the new managed file as-is and update `thumbnail_path`; if poster removal was requested, set `thumbnail_path` to null; commit. Only after the commit succeeds is the old managed thumbnail deleted.
   - Failure handling: any failure throws a domain exception and rolls back the DB transaction. If a new poster was copied in this attempt, it is deleted. An existing poster is never deleted before the corresponding database update succeeds; on any replacement failure the existing record and existing poster are preserved. Original anime folders/files are never touched.
5. **UI state update**:
   - The Anime management list watches `AnimeRepository.watchAllAnime()` through a Riverpod `StreamProvider`; Drift stream notifications refresh the list automatically after create/update/delete.
   - Form save returns `true` to the list route, which shows a success snackbar; failures stay on the form with a readable message and no partial records.
6. **SQLite**:
   - All anime/category writes remain inside Drift transactions with foreign keys enabled.
   - Category IDs are deduplicated/sorted consistently with existing `setCategoriesForAnime` behavior and validated to exist; missing categories cause an atomic rollback and `CategoryNotFoundException`.
   - Original anime folders/files are never opened for writing, moved, renamed, or deleted.

### Repository API additions (proposed)

- `Stream<List<AnimeRecord>> watchAllAnime()` — ordered deterministically (e.g., id or created timestamp) for the Phase 3 management list.
- `Future<AnimeRecord?> findAnimeByFolderPath(String folderPath, {int? excludingAnimeId})` — normalized, case-insensitive duplicate detection.
- Transactional create/update operations (`createAnimeWithCategories`, `updateAnimeWithCategories` or equivalent) accepting normalized form fields, category IDs, and an ID-aware poster writer callback executed inside the transaction; existing `insertAnime`, `updateAnime`, `deleteAnime`, and association methods remain available for existing tests and future phases.
- Delete orchestration can live in `AnimeManagementService`: fetch record, delete via `AnimeRepository.deleteAnime` transaction, then delete the managed thumbnail if present.

## 5. Poster and thumbnail lifecycle

### Source validation and selection

- Picker allows a single file with extensions `jpg`, `jpeg`, `png`, and `webp` (case-insensitive).
- Folder picker uses `file_picker`'s directory selection.
- Poster bytes are copied as-is with the original extension (lowercased); there is no downscaling, resizing, or re-encoding, and no image-processing dependency is added.
- The selected source image is only read/copied; it is never moved, renamed, or deleted.
- Preview uses `Image.file(..., cacheWidth: 400)` with an `errorBuilder` fallback. Missing existing thumbnails show a placeholder rather than throwing.
- Poster changes are staged in memory until Save; Cancel/back leaves disk untouched.

### Managed file naming and containment

- Filename format: `<animeId>_<random6>.<ext>` (lowercase extension), generated with a secure/random 6-character token and collision retry.
- Stored path: `thumbnails/<filename>` via `StoragePaths.storedThumbnailPath()` / repository validation.
- Absolute path resolution only through `StoragePaths.thumbnailFilePath()`, guaranteeing files stay inside `userdata/thumbnails/`.
- Write to a temporary/unique destination inside `thumbnails/` or copy directly and remove the partial target on failure; never overwrite an existing poster file.

### Lifecycle failure matrix

| Operation | Success | Failure behavior |
|---|---|---|
| Create without poster | Insert anime/links; `thumbnail_path = NULL` | DB rollback; no files touched |
| Create with poster | Insert row, copy poster as-is, set relative path, insert links, commit | Copy or DB failure rolls back row/links; delete any newly copied target; source untouched; show error |
| Edit without poster change | Update fields/links; poster file untouched | DB rollback; existing poster untouched |
| Edit with new poster | Write new file, update path/links, commit, **then** delete old managed thumbnail | Copy/validation/DB failure rolls back; delete new target; keep existing record and existing poster; old-file deletion failure (after successful commit) leaves an orphan but keeps the valid new record/poster |
| Edit remove poster | Set path null, commit, **then** delete old managed thumbnail | DB failure keeps old record and poster intact (old poster is not deleted); missing old file is ignored |
| Delete anime | Delete DB row (cascade links), then delete managed thumbnail | DB failure keeps record/poster; missing or unremovable thumbnail does not touch original folder; orphan file may remain |

### Failure-handling invariants

- **Never delete an existing poster before the corresponding database update succeeds.** Old-poster deletion happens only after the DB transaction commits.
- **Clean up newly copied posters if database persistence fails.** Any target file written during the failed attempt is removed on rollback; if that cleanup itself fails, report the original error and leave the existing record/poster intact.
- **Preserve the existing record and poster if replacement fails.** A failed edit (copy error, validation error, missing category, DB error) leaves the pre-edit row, links, and poster unchanged.
- **Never modify original anime folders or their contents.** Phase 3 never writes to, renames, moves, scans, or deletes anything under `folder_path`; original poster source images are likewise read-only.
- Deleting old/new managed files is restricted to paths validated by `StoragePaths.thumbnailFilePath()` and only after confirming the path belongs to the `userdata/thumbnails/` directory.
- Cross-resource atomicity between SQLite and the filesystem cannot be guaranteed if the process is killed mid-operation; best-effort cleanup on handled failures plus unique filenames prevents corrupting existing records. Future orphan-cleanup action (Settings > Library) remains out of scope.

## 6. Validation rules and error states

| Area | Rule | User-facing behavior |
|---|---|---|
| Title | Required; trim; non-blank | Inline validator: “Enter an anime title.” |
| Folder path | Required; absolute; normalized; existing directory at save | Inline errors for blank, non-absolute, and missing folder; friendly SnackBar/form message if inaccessible |
| Duplicate folder | Normalized case-insensitive match excluding current record | Non-blocking warning mentioning the existing anime title; Save remains enabled |
| Poster | Optional; jpg/jpeg/png/webp; source must exist and be a readable file | Picker filters extensions; friendly error if unsupported/unreadable; preview fallback for missing/broken images |
| Current/total episodes | Optional; whole number `>= 0`; blank means `NULL`; `current > total` allowed | Inline error only for non-numeric/negative: “Enter a whole number of 0 or more.” No cross-field blocking validation |
| Watch status | One of `none`, `watching`, `completed`, `dropped` | Defaults to None; invalid values rejected by repository validation |
| Description | Optional multiline | Blank stored as `NULL` |
| Categories | Optional; only existing IDs; deduplicated | Empty hint navigates to Settings; missing category on save shows domain error and rolls back |
| Favourite | Boolean switch; defaults off | Saved to `is_favorite` on Add and Edit |
| Notes | Not implemented | Omitted per approved scope; no form field and no schema change |
| Save/update/delete DB errors | Any `RepositoryException`/unexpected failure | Form/list stays usable; show `RepositoryException.message` or generic “Could not save/update/delete…” fallback; never expose raw SQLite errors |
| Picker errors/cancellation | Cancel no-op; platform exception caught | Cancel silently closes; error shows friendly SnackBar |
| Edit load missing record | ID not found or DB read error | “Anime not found” / load error with back/retry action |
| Missing thumbnail on disk | Preview file does not exist or fails to decode | Placeholder/broken-image fallback; no crash; saving unchanged preserves record |

- Save button is disabled while an operation is in flight; double-submit is prevented.
- Loaded data is never partially mutated on failure; forms retain entered values for correction.

## 7. Category association handling

- Load categories reactively from `CategoryRepository.watchCategories()` (already sorted by `sort_order`, then `id`).
- Render selected state in a `Wrap` of `FilterChip`s; maintain a `Set<int>` of selected category IDs.
- On edit, preload via `AnimeRepository.getCategoriesForAnime(animeId)`.
- On save, category links are replaced atomically in the same transaction as the anime row insert/update:
  - Empty selection clears all links.
  - Duplicate IDs are ignored/deduplicated.
  - All IDs must exist at save time; otherwise `CategoryNotFoundException` is surfaced and the entire anime save/update rolls back.
- Deleting a category in Settings continues to delete only `anime_category` links; anime records remain, and an open form handles a stale selection with the friendly missing-category error.
- No category creation, renaming, reordering, or Home-tab association controls are added to the anime form.

## 8. Deletion safety and preservation of original files

- Delete operates on the library record only:
  1. Show confirmation with anime title and exact preservation wording.
  2. Delete the `anime` row inside a Drift transaction; foreign-key cascades remove `anime_category` and `anime_home_tab` links automatically.
  3. After successful DB deletion, remove only the record's managed thumbnail through validated `StoragePaths.thumbnailFilePath()`; ignore a missing file and never touch paths outside `userdata/thumbnails/`.
- The original anime folder (`folder_path`) and all files inside it are never scanned, opened, renamed, moved, or deleted in Phase 3. No `Directory.delete` or `Process.run('explorer.exe', ...)` call is added.
- If DB deletion fails, the thumbnail is not deleted and the record remains.
- If thumbnail cleanup fails after DB deletion, the record is gone from the library and an orphan managed file may remain; no user files are affected.

## 9. Logo integration

### Inspection results

- `docs/anime-library-icon.svg`
  - Format: SVG vector (`width="512" height="512"`, `viewBox="0 0 150 150"`).
  - Content: black rounded square (`rx="40"`) filling the canvas with the purple/white “ア” mark; opaque rounded-square background with transparency at the rounded corners.
  - Contains no embedded raster image; uses system CJK font fallback for the glyph.
  - Suitable as the source for the Windows application icon, subject to rasterization and small-size visual review.
- `docs/anime-library-logo.svg`
  - Format: SVG vector (`width="760" height="570"`, `viewBox="0 0 380 285"`).
  - Content: compact icon at upper-left/center plus “Anime Library” and Japanese subtitle in purple `#8B6CF6`.
  - Transparent canvas around the artwork/text; background is not filled.
  - Suitable for UI branding, not as a standalone square Windows icon.
- Both files contain embedded C2PA metadata blocks; no raster payload is embedded. The original SVGs in `docs/` must not be overwritten or modified.

### Required formats and sizes

- **Windows executable/window/taskbar icon**: a multi-resolution `.ico` is required because SVG cannot be used directly as a Win32 icon resource. Generate frames for 16, 20, 24, 32, 40, 48, 64, 128, and 256 px (PNG-compressed 256 px frame) from `docs/anime-library-icon.svg`, then replace `windows/runner/resources/app_icon.ico`.
- **Flutter UI assets**: rasterized PNGs are required because no runtime SVG renderer is currently installed:
  - `assets/branding/anime_library_icon.png` (derived from the icon SVG, e.g. 256×256 or 512×512).
  - `assets/branding/anime_library_logo.png` (derived from the logo SVG, e.g. 760×570 or higher-resolution 2×).
  - Register `assets/branding/` in `pubspec.yaml`.
- Conversion workflow: use an offline rasterization step (available local tooling: headless Edge/Chromium for SVG rendering and Python/Pillow for resizing and ICO assembly; alternatively a local SVG rasterizer) with a transparent background for the logo/corners. Do not add a runtime SVG dependency just for static branding. Preserve the original SVGs unchanged and inspect rendered output for font/glyph correctness before committing derived assets.
- No macOS/Linux/Android/iOS icon sizes are needed (Windows-only project).

### Application placement and window identity

- **Windows executable/taskbar/window**: replacing `windows/runner/resources/app_icon.ico` automatically updates the exe icon and the `IDI_APP_ICON` loaded by `windows/runner/win32_window.cpp` for the window class/taskbar.
- **Native window title**: change `windows/runner/main.cpp` from `L"anime_library"` to `L"Anime Library"` so the initial native window/taskbar label matches Dart `window_manager` title `Anime Library`.
- **Version resource**: update user-facing `FileDescription`/`ProductName` strings in `windows/runner/Runner.rc` to `Anime Library` if desired during implementation; keep executable filename `anime_library.exe` unchanged. Full company/legal metadata and installer branding remain Phase 9.
- **In-app branding** (approved placement): add reusable `AppBrandMark` in `lib/shared/widgets/app_brand_mark.dart`.
  - Collapsed `NavigationRail`: compact icon only.
  - Expanded `NavigationRail`: compact icon next to `Anime Library` text.
  - Full logo (`assets/branding/anime_library_logo.png`): used only where it fits naturally (for example the existing Home placeholder or an empty-library state), never forced into the sidebar. No new screens are introduced for it.
  - Preserve the existing expand/collapse button and tooltips so Phase 1 navigation tests continue to pass. Ensure legibility on both AMOLED (`#000000`) and Porcelain (`#F7F5F0`) surfaces.
- **No UI overlay/dialog/About page** is added as part of Phase 3 beyond the branding placements above.

## 10. Testing strategy

### Unit tests

- **Thumbnail storage service**:
  - Valid JPG/JPEG/PNG/WebP sources copied to `<id>_<random6>.<ext>` under a temporary `userdata/thumbnails/`.
  - Stored path uses forward slashes and passes `StoragePaths` validation; source remains untouched; copied bytes are byte-identical (no downscaling/re-encoding).
  - Rejects unsupported/missing/unreadable/directory sources; cleans partial targets on copy failure.
  - Delete removes only managed thumbnail files; missing files are tolerated; traversal/absolute paths are rejected by existing `StoragePaths` boundary validation.
- **Anime management service / repository extensions**:
  - Create with/without poster, categories, and favourite switch; row + links + thumbnail path committed atomically; new records keep `video_count`/`last_scanned_at` as `NULL`.
  - Rollback on poster copy failure, invalid/missing category, or DB failure; no anime row/links remain and any newly copied file is cleaned up.
  - Edit without poster change keeps file; edit with new poster writes new file, updates path, deletes old only after commit succeeds; failure before commit preserves the existing record and existing poster and deletes the new target; remove poster updates DB and deletes old managed file only after commit.
  - Explicit assertion that the existing poster still exists after any failed replacement attempt (copy failure, DB failure, missing category).
  - Delete removes row/links and managed thumbnail; original anime folder tree and its contents remain untouched; missing thumbnail still deletes record.
  - Duplicate folder lookup is normalized/case-insensitive and excludes the current record on edit; duplicate is only a warning.
  - Validation for title, absolute folder path, negative/non-numeric episodes, watch status, nullable description; `episode_current > episode_total` is accepted; favourite switch toggles persist; scanner-field preservation (`video_count`, `last_scanned_at`) on edit.
  - Existing `AnimeRepository` tests remain passing unchanged in behavior.

### Widget tests

- **Library management page**:
  - Empty state + Add anime FAB; stream loading/data/error and retry.
  - Existing anime list displays records and Edit/Delete actions.
  - Delete confirmation wording, Cancel preserves record/file, Confirm removes record/links/thumbnail and updates UI; failure snackbar keeps record.
- **Anime form page**:
  - Add form validation errors for blank title, blank/relative/missing folder, negative/non-numeric episodes, invalid poster extension.
  - `episode_current > episode_total` is accepted and saved without blocking; the favourite switch defaults off and persists on Add and Edit.
  - Folder picker/cancel/error via fake `AnimeFilePicker`; poster picker preview/cancel/remove/error via fake picker and tiny temporary image fixture.
  - Duplicate folder warning shown but Save still succeeds.
  - Empty categories hint + navigation button; category multi-select toggles; edit prefill of all fields/categories/poster/favourite.
  - Missing existing thumbnail shows placeholder; not-found edit ID shows readable state.
  - Save success pops with result; failure stays on form with message and no partial data; failed poster replacement leaves the prior record and poster preview intact.
- **Branding**: `AppShell` renders the compact icon when collapsed and the compact icon + `Anime Library` text when expanded, while existing navigation/tooltip tests still pass.

### Integration-style widget tests (real temp files, no real user data)

- Use a temporary directory as `userDataDirectory`, a file-backed Drift DB in that temp directory, real `AnimeManagementService`/`ThumbnailStorageService`, and a fake picker returning temp folder/image paths:
  1. Add anime with poster/categories/favourite (and `episode_current > episode_total`); assert DB row/links/relative path/favourite and copied thumbnail file (byte-identical to source); assert source image and anime folder contents unchanged; assert `video_count`/`last_scanned_at` are `NULL`.
  2. Edit fields and replace poster; assert new file exists, old file removed only after successful commit, relative path updated, scanner fields preserved.
  3. Simulate a database failure during poster replacement; assert the existing record and existing poster file still exist and the newly copied file was removed.
  4. Remove poster; assert path null and managed file removed.
  5. Delete anime; assert row/links/managed thumbnail gone and original anime directory/files still present.
  6. Reopen the database with a new app instance and confirm persistence/stream refresh; clean up temp directories in teardown.
- All tests override `databaseProvider`, `storagePathsProvider`, and picker service; never touch real `%APPDATA%`, project `userdata/`, or user anime folders.

## 11. Manual verification checklist

- [ ] `flutter pub get`, `dart format`, `flutter analyze`, `flutter test` all pass.
- [ ] Launch with `flutter run -d windows` from the project root; DB appears in the intended `userdata/` directory and not under `build/`.
- [ ] Anime page shows management list/FAB; add an anime using folder browse and poster selection; verify all fields and category selection persist.
- [ ] Verify copied poster is in `userdata/thumbnails/` with `<id>_<random6>.<ext>` naming and DB stores only `thumbnails/<filename>`; original selected image is untouched.
- [ ] Test invalid inputs: blank title, relative/nonexistent folder, negative/non-numeric episodes, unsupported poster, missing poster path; confirm friendly errors and no partial DB/file changes. Confirm `episode_current > episode_total` is allowed.
- [ ] Add a duplicate folder path: warning appears but save is allowed.
- [ ] With zero categories, verify hint and navigation to Settings; create/select categories and verify associations plus atomic behavior if a category disappears.
- [ ] Add/edit with the favourite switch on and off; verify `is_favorite` survives restart.
- [ ] Edit without changing poster, replace poster, and remove poster; verify the old poster is deleted only after the DB update succeeds, new/old file cleanup works, and `video_count`/`last_scanned_at` remain `NULL` (preserved if set).
- [ ] Delete an anime: confirm dialog wording, confirm deletion removes DB row/links and managed thumbnail; verify original anime folder and files are completely untouched; cancel preserves everything.
- [ ] Restart app: anime records, fields, categories, links, favourite state, and posters persist; Phase 1 navigation/themes and Phase 2 category/theme/fallback behavior still work.
- [ ] Verify Windows exe/window/taskbar icon changes; sidebar shows the compact icon collapsed and the compact icon + `Anime Library` expanded in AMOLED dark and Porcelain light; full logo appears only where it fits naturally; original `docs/` SVG files unchanged.
- [ ] Verify no temp/manual verification data remains and no unintended SQLite files are left under `build/`.

## 12. Risks, dependencies, and approved decisions

### Dependencies

- **Required**: `file_picker` (runtime, Windows folder/file selection). Run `flutter pub get` after adding; generated Windows plugin registrant files will change intentionally.
- **Not added**: no image-processing dependency. Posters are copied as-is without downscaling or re-encoding.
- **No schema migration**: schema version 1 is unchanged; existing Drift codegen and schema snapshot remain untouched.

### Approved decisions

1. **Notes omitted** — no separate notes field; no schema change.
2. **Favourite switch included** in Add/Edit using the existing `is_favorite` column.
3. **Minimal Anime management list** approved as the temporary Phase 3 interface until Phase 4.
4. **Posters copied as-is** — no downscaling and no `image` dependency.
5. **Sidebar branding** — compact icon collapsed; compact icon + `Anime Library` text expanded; full logo only where it fits naturally.
6. **Episode counts** — `episode_current > episode_total` is allowed with no cross-field blocking validation.
7. **Video scanning deferred** to Phase 5; new records keep `video_count` and `last_scanned_at` as `NULL`, and edits preserve any existing values.

### Remaining technical risks

- **SQLite + filesystem atomicity**: SQLite transactions cannot atomically commit filesystem changes. Mitigation: copy new posters inside the transaction before commit, delete newly copied files on rollback, delete old posters only after commit succeeds, and use unique filenames. A process kill at the exact commit boundary can leave an orphan file (future cleanup action remains out of scope).
- **Poster replacement failure paths**: failures must be tested explicitly to guarantee the existing record and poster are preserved and the new target is removed; a cleanup failure after a DB error is reported without deleting the existing poster.
- **Windows file picker/plugin**: `file_picker` adds a Windows plugin and may require regenerating plugin registrant files; tests must always fake it to avoid platform channels.
- **Windows path semantics**: case-insensitive duplicate checks, drive-letter/UNC/long paths, and `p.normalize` must be handled consistently; catch filesystem/permission errors and show friendly messages.
- **Image preview/save**: selected files may be renamed/corrupted; `Image.file` preview must have `errorBuilder`; missing stored thumbnails must not crash.
- **SVG-to-icon conversion**: glyph depends on installed CJK fonts at rasterization time; inspect 16/24/32 px frames and avoid modifying source SVGs. Windows Explorer may cache old exe icons after replacement.
- **Existing test expectations**: `app_shell_test.dart` expects `Your library is empty`, navigation labels, and tooltips; preserve those contracts while replacing the placeholder body and adding the brand mark.
- **Specification phase mismatch**: the original specification's old Phase 4 mentions running a video scan on save, while the approved mapping assigns scanning/Explorer/relinking to Phase 5. Phase 3 leaves `video_count`/`last_scanned_at` as `NULL` on create and preserves them on edit.

## 13. Explicit exclusions

The following are out of scope for Phase 3 and must not be implemented:

- Phase 4: library poster grid, card badges (no episodes/folder missing), search, filters, sorting, result count, grid density, poster placeholder library cards.
- Phase 5: anime detail page, recursive video scanning, video extension counting, `video_count`/`last_scanned_at` updates, Explorer integration, missing-folder warning/relinking, re-scan.
- Phase 6: Home page, favourites dashboard, custom Home tabs, `HomeTabRepository`, tab management, add-to-home-tab controls.
- Phase 7: AniList integration, autofill button, results dialog, cover downloading, genres matching, HTTP dependency.
- Phase 8: backup/restore, archive zip, orphan thumbnail cleanup action, import/export.
- Phase 9: final release packaging, installer, full About/version page, complete company/legal branding metadata.
- Unapproved/unrelated work: database schema migration (schema remains version 1), a separate notes field, poster downscaling/re-encoding or an `image` dependency, changes to Phase 2 storage fallback/theme/navigation behavior, video playback, moving/renaming/deleting original anime files, bulk import, non-Windows targets.
